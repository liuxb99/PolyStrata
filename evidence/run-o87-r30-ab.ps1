param([switch]$OnlyShort)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Set-Location $root
$exe=Join-Path $root 'build-msvc89\strata-poly.exe'
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$out=Join-Path $PSScriptRoot ('o87-r30-ab-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $out | Out-Null
Write-Host $out
$env:STRATA_FREEZE_EXPERTS='1'
$env:STRATA_Q4_DRAFT_AUDIT='1'
$from=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$lengths=if($OnlyShort){@(96)}else{@(96,300)}
$sha=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
$report=@()
$failed=$false
foreach($ln in $lengths) {
 $tokens=(0..($ln-1) | ForEach-Object {$from[$_ % $from.Count]}) -join ','
 $argv=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','512','--prompt-batch','128','--threads','16','--no-gpu-experts','--max-new','32','--tokens',$tokens,'--window','4','--batch','4','--batch-mtp','--check-batch','4')
 if($ln -eq 96){$argv+=@('--check-stagger')}
 Set-Content "$out\$ln.args.txt" ($argv -join ' ') -Encoding ascii
 $runs=@{}
 foreach($mode in @('serial','fused')){
   $env:STRATA_Q4_BATCH_DRAFT_FUSED=if($mode -eq 'fused'){'1'}else{'0'}
   $t=Get-Date
   $child=Start-Process -FilePath $exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardOutput "$out\$ln-$mode.stdout.txt" -RedirectStandardError "$out\$ln-$mode.stderr.txt"
   $null=$child.Handle; $child.WaitForExit()
   $log=Get-Content "$out\$ln-$mode.stderr.txt" -Raw
   $match=[regex]::Matches($log,'(?m)^q4-draft-audit[^\r\n]*')
   $audit=($match | ForEach-Object {$_.Value}) -join "\n"
   $simple=[regex]::Match($log,'(?m)^check-batch: --batch-mtp: (\d+) steps, (\d+) of (\d+) guesses right')
   $runs[$mode]=@{exit=$child.ExitCode; seconds=[Math]::Round(((Get-Date)-$t).TotalSeconds,3);
    audit=$audit; audit_rows=$match.Count; native=($log -match 'host=q4_0');
    fused_calls=[regex]::Matches($log,'q4-fused-draft actual_rows=[2-9][0-9]*').Count;
    steps=if($simple.Success){[int]$simple.Groups[1].Value}else{0};
    accepted=if($simple.Success){[int]$simple.Groups[2].Value}else{0};
    attempted=if($simple.Success){[int]$simple.Groups[3].Value}else{0}}
 }
 $a=$runs['serial']; $b=$runs['fused']
 $matches=($a.audit -ceq $b.audit)
 $passed=($a.exit -eq 0 -and $b.exit -eq 0 -and $a.native -and $b.native -and $a.audit_rows -gt 0 -and $matches -and $b.fused_calls -gt 0 -and $a.fused_calls -eq 0 -and $a.attempted -gt 0)
 $report+=@{prompt=$ln; passed=$passed; exact_ordered_drafts=$matches; serial_wall_s=$a.seconds; fused_wall_s=$b.seconds; serial_exit=$a.exit; fused_exit=$b.exit; serial_accepted=$a.accepted; fused_accepted=$b.accepted;
 serial_attempted=$a.attempted; fused_attempted=$b.attempted; trace_windows=$a.audit_rows; fused_calls=$b.fused_calls; executable_sha256=$sha}
 if(!$passed){$failed=$true}
}
$report | ConvertTo-Json -Depth 4 | Set-Content "$out\summary.json"
Get-Content "$out\summary.json"
if($failed){exit 1}
