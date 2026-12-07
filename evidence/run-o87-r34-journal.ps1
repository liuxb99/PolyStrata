$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if((git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'wrong branch'}
$d=Join-Path $PSScriptRoot ('o87-r34-journal-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $d|Out-Null
$d | Set-Content r34-latest-dir.txt -Encoding ascii
$exe=(Resolve-Path 'build-msvc89/strata-poly.exe').Path
$test=(Resolve-Path 'build-msvc89/poly_basinkv_test.exe').Path
$hash=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
$seed=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$env:STRATA_Q4_CHECKPOINT_AUDIT='1'
$env:STRATA_Q4_DRAFT_AUDIT='1'
$env:STRATA_FREEZE_EXPERTS='1'
$env:STRATA_GPU_EXPERTS='0'
Remove-Item Env:STRATA_GPU_EXPERT_BUDGET_MIB -ErrorAction SilentlyContinue
$env:STRATA_Q4_BATCH_DRAFT_FUSED='0'
$env:STRATA_Q4_BATCH_TAIL_GRAPH='0'
$all=@()
foreach($mode in 0,1) {
 $env:STRATA_Q4_SPARSE_CHECKPOINT=[string]$mode
 $p=Start-Process -FilePath $test -PassThru -NoNewWindow -RedirectStandardOutput "$d/unit-$mode.out" -RedirectStandardError "$d/unit-$mode.err"
 $null=$p.Handle
 if(!$p.WaitForExit(180000)){$p.Kill();throw 'unit timeout'}
 if($p.ExitCode -ne 0 -or !(Select-String -Path "$d/unit-$mode.out" -Pattern 'ALL PASSED' -Quiet)){throw "unit $mode failed"}
}
foreach($item in @(@(4096,4352,4),@(4096,16384,1))) {
 $pn=$item[0];$ctx=$item[1];$batch=$item[2];$pair=@()
 foreach($mode in 0,1) {
  $env:STRATA_Q4_SPARSE_CHECKPOINT=[string]$mode
  $tag="c$ctx-b$batch-m$mode"
  $tok=(0..($pn-1)|ForEach-Object {$seed[$_ % $seed.Count]}) -join ','
  $arg=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context',[string]$ctx,'--prompt-batch','128','--threads','16','--max-new','32','--tokens',$tok,'--window','4','--batch',[string]$batch,'--batch-mtp','--check-batch',[string]$batch)
  Set-Content "$d/$tag.args" ($arg -join ' ') -Encoding ascii
  $m=[int](& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -i 0)
  if($LASTEXITCODE -ne 0 -or $m -gt 2500){throw 'GPU busy'}
  $peak=$m
  $t=[Diagnostics.Stopwatch]::StartNew()
  $p=Start-Process -FilePath $exe -ArgumentList $arg -PassThru -NoNewWindow -RedirectStandardOutput "$d/$tag.out" -RedirectStandardError "$d/$tag.err"
  $null=$p.Handle
  $rss=0
  do {
   $m=[int](& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -i 0)
   $peak=[Math]::Max($peak,$m)
   try{$p.Refresh();$rss=[Math]::Max($rss,$p.PeakWorkingSet64)}catch{}
   if($t.Elapsed.TotalSeconds -gt 340){$p.Kill();throw "$tag timeout"}
  }while(!$p.WaitForExit(650))
  $log=Get-Content "$d/$tag.err" -Raw
  $dr=([regex]::Matches($log,'(?m)^q4-draft-audit[^\r\n]*') | ForEach-Object Value) -join "\n"
  $mt=[regex]::Matches($log,'q4-transaction sparse=(\d+) layer=(\d+) bytes=(\d+) journal_blocks=(\d+)')
  $bytes=($mt|ForEach-Object {[long]$_.Groups[3].Value}|Measure-Object -Sum).Sum
  $blocks=($mt|ForEach-Object {[int]$_.Groups[4].Value}|Measure-Object -Sum).Sum
  $bad=@($mt|Where-Object {$_.Groups[1].Value -ne [string]$mode}).Count
  $greedy=[regex]::Matches($log,'check-batch: sequence \d+: the first 32 of 32 tokens as on its own').Count
  $pass=$p.ExitCode -eq 0 -and $log -match 'host=q4_0' -and $greedy -eq $batch -and $dr -and $mt.Count -gt 0 -and !$bad
  $rec=[pscustomobject]@{mode=$mode;ctx=$ctx;batch=$batch;prompt=$pn;exit=$p.ExitCode;greedy=$greedy;snapshots=$mt.Count;bytes=$bytes;journal_blocks=$blocks;peak_board_mib=$peak;peak_process_rss=$rss;elapsed_s=[Math]::Round($t.Elapsed.TotalSeconds,2);drafts_sha=[BitConverter]::ToString(([Security.Cryptography.SHA256]::Create()).ComputeHash([Text.Encoding]::UTF8.GetBytes($dr))).Replace('-','').ToLower();binary_sha256=$hash;passed=[bool]$pass}
  $pair+=$rec;$all+=$rec
  $all|ConvertTo-Json -Depth 4 | Set-Content "$d/summary.json" -Encoding ascii
  if(!$pass){throw "gate $tag failed"}
 }
 if($pair[0].drafts_sha -ne $pair[1].drafts_sha -or $pair[0].snapshots -ne $pair[1].snapshots -or $pair[1].bytes -ge .25*$pair[0].bytes -or $pair[1].journal_blocks -le 0){throw "pair c$ctx-b$batch failed"}
}
'PASS'|Set-Content "$d/gate.txt" -Encoding ascii
