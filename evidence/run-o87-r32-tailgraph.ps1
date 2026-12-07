$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
$exe=(Resolve-Path 'build-msvc89\strata-poly.exe').Path
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$out=Join-Path $PSScriptRoot ('o87-r32-tailgraph-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $out | Out-Null
Write-Host $out
$env:STRATA_FREEZE_EXPERTS='1'
$env:STRATA_Q4_BATCH_DRAFT_FUSED='0'
$env:STRATA_Q4_DRAFT_AUDIT='1'
$env:STRATA_Q4_BATCH_TAIL_GRAPH_AUDIT='1'
$from=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$sha=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
$report=@();$failed=$false
foreach($ln in @(96,300)) {
 $tokens=(0..($ln-1) | ForEach-Object {$from[$_ % $from.Count]}) -join ','
 $argv=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','512','--prompt-batch','128','--threads','16','--no-gpu-experts','--max-new','32','--tokens',$tokens,'--window','4','--batch','4','--batch-mtp','--check-batch','4')
 if($ln -eq 96){$argv+=@('--check-stagger')}
 Set-Content "$out\$ln.args.txt" ($argv -join ' ') -Encoding ascii
 $runs=@{}
 $modes=@('eager','graphs','forced-resource')
 foreach($mode in $modes){
   $env:STRATA_Q4_BATCH_TAIL_GRAPH=if($mode -eq 'eager'){'0'}else{'1'}
   $env:STRATA_POLY_STEP_RECORD_FAIL=if($mode -eq 'forced-resource'){'1'}else{'0'}
   $t=Get-Date
   $child=Start-Process -FilePath $exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardOutput "$out\$ln-$mode.stdout.txt" -RedirectStandardError "$out\$ln-$mode.stderr.txt"
   $null=$child.Handle; $child.WaitForExit()
   $log=Get-Content "$out\$ln-$mode.stderr.txt" -Raw
   $audit=([regex]::Matches($log,'(?m)^q4-draft-audit[^\r\n]*') | ForEach-Object {$_.Value}) -join "\n"
   $ev=@(0,0,0,0)
   foreach($m in [regex]::Matches($log,'packed-q4-tail-graph rows=\d+ captured=(\d+) reused=(\d+) eager=(\d+) split_reused=(\d+)')){
       foreach($i in 0..3){$ev[$i]+=[int]$m.Groups[$i+1].Value}
   }
   $actual=[regex]::Matches($log,'check-batch: sequence (\d+): the first (\d+) of (\d+) tokens as on its own')
   $greedy=$actual.Count -eq 4
   foreach($m in $actual){ $greedy=$greedy -and $m.Groups[2].Value -eq $m.Groups[3].Value }
   $last=[regex]::Match($log,'check-batch:.*steps.* in (\d+) ms')
   $runs[$mode]=@{exit=$child.ExitCode; seconds=[Math]::Round(((Get-Date)-$t).TotalSeconds,3);
    audit=$audit; native=($log -match 'host=q4_0'); greedy=$greedy;
    captured=$ev[0];reused=$ev[1];eager_fallback=$ev[2]; split_reused=$ev[3];
    continuation_ms=if($last.Success){[int]$last.Groups[1].Value}else{0}}
 }
 $a=$runs['eager']; $b=$runs['graphs']
 $matches=($a.audit -ceq $b.audit -and $a.audit.Length -gt 0)
 $ok=($a.exit -eq 0 -and $b.exit -eq 0 -and $a.native -and $b.native -and $a.greedy -and $b.greedy -and $matches -and $b.captured -gt 0 -and $b.reused -gt 0 -and $a.captured -eq 0)
 $omit=@{prompt=$ln; exact_ordered_drafts=$matches; executable_sha256=$sha}
 if($true){
    $c=$runs['forced-resource']
    $forced=($c.exit -eq 0 -and $c.native -and $c.greedy -and $a.audit -ceq $c.audit -and $c.eager_fallback -gt 0 -and $c.captured -eq 0 -and $c.reused -eq 0)
    $ok=$ok -and $forced -and ($ln -lt 300 -or $b.split_reused -gt 0)
    $omit['forced_failure_fallback_pass']=$forced
 }
 foreach($k in $runs.Keys){$runs[$k].Remove('audit')}
 $omit['runs']=$runs;$omit['passed']=$ok;$report+=$omit
 if(!$ok){$failed=$true}
}
$report | ConvertTo-Json -Depth 6 | Set-Content "$out\summary.json"
Get-Content "$out\summary.json"
if($failed){exit 1}
