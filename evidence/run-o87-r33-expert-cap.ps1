$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if ((git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'unexpected branch'}
$prior=Get-Process -Id 5748 -ErrorAction SilentlyContinue
if($prior){if(!$prior.WaitForExit(550000)){throw 'R32 finalizer still active'}}
$head=git rev-parse HEAD
$upstream=git ls-remote fork refs/heads/rd/o87-qwen4-native-q4
if(!(git log -1 --format=%s).StartsWith('R32: validate packed Q4 split-batch residual graphs') -or !$upstream.StartsWith($head)){throw 'wait for verified R32 before using GPU'}
$exe=(Resolve-Path 'build-msvc89\strata-poly.exe').Path
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$out=Join-Path $PSScriptRoot ('o87-r33-expert-cap-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $out | Out-Null
$seed=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$tok=(0..299 | ForEach-Object {$seed[$_ % $seed.Count]}) -join ','
$argv=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','512','--prompt-batch','128','--threads','16','--max-new','32','--tokens',$tok,'--window','4','--batch','4','--batch-mtp','--check-batch','4')
Set-Content "$out\argv.txt" ($argv -join ' ') -Encoding ascii
$env:STRATA_Q4_BATCH_DRAFT_FUSED='0'
$env:STRATA_Q4_BATCH_TAIL_GRAPH='0'
$env:STRATA_Q4_DRAFT_AUDIT='1'
$env:STRATA_POLY_STEP_RECORD_FAIL='0'
$sha=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
$expected=(Get-Content evidence/r32-results/summary.json -Raw | ConvertFrom-Json)[0].executable_sha256
if($sha -ne $expected){throw 'binary changed after R32'}
$board=(Get-Command nvidia-smi.exe -ErrorAction Stop).Source
function BoardMem { try{[int]((& $board --query-gpu=memory.used --format=csv,noheader,nounits -i 0 | Select-Object -First 1).Trim())}catch{-1} }
$trials=@(); $base=$null
foreach($cfg in @(@(1,0),@(1,64),@(1,128),@(2,128),@(2,64),@(2,0))){
  $repeat=$cfg[0];$cap=$cfg[1];$env:STRATA_GPU_EXPERTS=[string]$cap
  $tag="r$repeat-cap$cap";$before=BoardMem
  if($before -lt 0 -or $before -gt 2500){throw 'O87 GPU unavailable or another large job is resident'}
  $peak=$before; $started=Get-Date
  $c=Start-Process -FilePath $exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardOutput "$out\$tag.out" -RedirectStandardError "$out\$tag.err"
  $null=$c.Handle
  $stopwatch=[Diagnostics.Stopwatch]::StartNew()
  do{
    $m=BoardMem; if($m -gt $peak){$peak=$m}
    if($stopwatch.Elapsed.TotalSeconds -gt 210){$c.Kill(); $c.WaitForExit();break}
  }while(!$c.WaitForExit(750))
  $err=Get-Content "$out\$tag.err" -Raw
  $drafts=([regex]::Matches($err,'(?m)^q4-draft-audit[^\r\n]*') | ForEach-Object {$_.Value}) -join "`n"
  if($null -eq $base){$base=$drafts}
  $greedy=[regex]::Matches($err,'check-batch: sequence \d+: the first 32 of 32 tokens as on its own').Count
  $rate=[regex]::Match($err,'\(([\d.]+) tok/s together\)')
  $rec=@{repeat=$repeat;cap=$cap;exit=$c.ExitCode;runtime_s=[Math]::Round(((Get-Date)-$started).TotalSeconds,2);board_before_MiB=$before;board_peak_MiB=$peak;all_greedy_exact=($greedy -eq 4);packed=($err -match 'host=q4_0');ordered_draft_match=($drafts.Length -gt 0 -and $drafts -ceq $base);tps=if($rate.Success){[double]$rate.Groups[1].Value}else{0};exe_sha=$sha;baseline_commit=$head}
  $trials+=$rec
  $trials | ConvertTo-Json -Depth 4 | Set-Content "$out\summary.json"
  if($c.ExitCode -ne 0 -or !$rec.packed -or !$rec.all_greedy_exact) {throw "sweep stopped on $tag correctness or runtime failure"}
}
Get-Content "$out\summary.json"
