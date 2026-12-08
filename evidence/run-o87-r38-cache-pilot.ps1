param(
 [ValidateSet("pilot","large","bounded","forcedtop","forcedzero","forcedone","forcedbatch64","forcedstage","forcedbatchone","forcedbatch8","forcedbatch2")][string]$Series="pilot"
)
$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR' -or (git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'Incorrect device or branch'}
$handoff=Join-Path $env:LOCALAPPDATA 'dot-mac-poly-model-transfer-v1'
if(Test-Path (Join-Path $handoff 'ACTIVE')){throw 'Mac transfer owns the source I/O slot'}
$prior='.local-r37-nvtx-profile/out.txt'
if((Get-Content $prior -Raw) -notmatch 'R37_NATIVE_Q4_TRACE_OK'){throw 'Complete independent Nsight trace before this non-profiled test'}
$exe=(Resolve-Path build-msvc89/strata-poly-r36-measure-r35.exe).Path
if((Get-FileHash $exe).Hash.ToLower() -ne '879b9ff7ffc580c88966c46ec60ecad4d9866111e40e081f41cada082269f38f'){throw 'Wrong diagnostic executable'}
$dir=Join-Path (Get-Location) ('.local-r38-cache-'+$Series)
New-Item -ItemType Directory $dir | Out-Null
"R38_WORK=$dir"
$prompt=(Resolve-Path .local-r36-fixtures/english.ids).Path
if((Get-FileHash $prompt).Hash.ToLower() -ne '3ae2c3391839e9792a30bb88c5f7b1c4e2132c67ee20730aaebd1987cdb01bec'){throw 'Unexpected fixture'}
$testExe=Join-Path $dir 'strata-r38-test.exe'
Copy-Item $exe $testExe
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$threads=if($Series -eq "forcedone"){"1"}else{"16"}
$promptBatch=if($Series -eq "forcedbatch2"){"2"}elseif($Series -eq "forcedbatch8"){"8"}elseif($Series -eq "forcedbatchone"){"1"}elseif($Series -eq "forcedbatch64"){"64"}else{"128"}
$base=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','4352','--prompt-batch',$promptBatch,'--threads',$threads,'--ram-experts-mib','4096','--max-new','256','--tokens',('@'+$prompt),'--temperature','0','--seed','20261208','--eos-ids','2147483647')
$env:STRATA_Q4_SPARSE_CHECKPOINT='1'; $env:STRATA_FREEZE_EXPERTS='1'
Remove-Item Env:STRATA_GPU_EXPERTS,Env:STRATA_GPU_EXPERT_BUDGET_MIB,Env:STRATA_Q4_CHECKPOINT_AUDIT,Env:STRATA_Q4_BATCH_DRAFT_FUSED,Env:STRATA_Q4_BATCH_TAIL_GRAPH -ErrorAction SilentlyContinue
$health='http://127.0.0.1:8080/health'
$prod=Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
$pd=(Get-Content (Join-Path $prod 'latest.txt') -Raw).Trim()
$log0=Get-Item -LiteralPath (Join-Path $pd 'engine.log')
$t0=$log0.LastWriteTimeUtc; $n0=$log0.Length
function Quiet {
 if(Test-Path (Join-Path $handoff 'ACTIVE')){throw 'Mac transfer started'}
 $log0.Refresh()
 if($log0.LastWriteTimeUtc -ne $t0 -or $log0.Length -ne $n0){throw 'Concurrent production activity'}
 $h=Invoke-RestMethod -Uri $health -DisableKeepAlive -TimeoutSec 2
 if(!$h.loaded -or $h.max_context -ne 4352){throw 'Original production service not verified'}
}
$rows=@()
$budgets=if($Series -eq 'pilot'){@(0,512,512,0)}elseif($Series -eq 'large'){@(512,1024,1280,1280,1024,512)}elseif($Series -eq "forcedtop"){@(1024,1024)}elseif($Series -in @("forcedzero","forcedone","forcedbatch64","forcedstage","forcedbatchone","forcedbatch8","forcedbatch2")){@(0,0)}else{@(512,768,1024,1024,768,512)}
foreach($budget in $budgets){
 $run="budget-$budget-$($rows.Count+1)"
 Quiet
 if((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 8000000){throw 'Insufficient starting RAM'}
 $env:STRATA_GPU_EXPERT_BUDGET_MIB=[string]$budget
 $arg=$base+@('--window','1','--no-draft','--lookup','0')
 if($Series -eq "forcedstage"){$arg+=@("--dump-layers")}
 if($Series -in @('forcedtop','forcedzero','forcedone','forcedbatch64','forcedstage','forcedbatchone','forcedbatch8','forcedbatch2')){
  $ref=(Get-Content .local-r38-cache-bounded/budget-1024-3.out | Where-Object {$_ -match '^\d+(,\d+){255}$'} | Select-Object -Last 1)
  if(!$ref){throw 'Missing actual 256-token native trajectory'}
  $sha=[Security.Cryptography.SHA256]::Create()
  $hf=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($ref))).Replace('-','').ToLower()
  if($hf -ne '6cea72b679cbc75ae6ded35c23521132a60d98e7cd036ff2cb52994c302ee409'){throw 'Unexpected trajectory'}
  $refFile=Join-Path $dir 'forced.ids'
  [IO.File]::WriteAllText($refFile,$ref,[Text.Encoding]::ASCII)
  $arg+=@('--follow',('@'+$refFile),'--top-probs','8')
 }
 $before=[int]((& nvidia-smi -i 0 --query-gpu=memory.used --format=csv,noheader,nounits).Trim())
 if($before -lt 0 -or $before -gt 3650){throw 'Unexpected existing board load'}
 $peak=$before
 $o=Join-Path $dir "$run.out"
 $e=Join-Path $dir "$run.err"
 $p=Start-Process $testExe -ArgumentList $arg -NoNewWindow -RedirectStandardOutput $o -RedirectStandardError $e -PassThru
 $null=$p.Handle
 $start=Get-Date; $samples=0
 try {
  while(!$p.HasExited){
   $v=(& nvidia-smi --query-gpu=memory.free,temperature.gpu,memory.used --format=csv,noheader,nounits -i 0).Split(',') | ForEach-Object {[int]$_.Trim()}
   [string]::Join(',', @([DateTime]::UtcNow.ToString('o'),$run,$v[0],$v[1],$v[2])) | Add-Content (Join-Path $dir 'board-samples.csv') -Encoding ASCII
   if($v.Count -ne 3 -or $v[0] -lt 1000 -or $v[1] -ge 88){throw 'Device headroom guard'}
   $peak=[Math]::Max($peak,$v[2])
   if((++$samples % 3) -eq 0 -and (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 4194304){throw 'Host memory guard'}
   if(($samples%3) -eq 0){Quiet}; if(((Get-Date)-$start).TotalSeconds -gt 300){throw 'Timed run exceeded cap'}
   Start-Sleep -Milliseconds 850
   $p.Refresh()
  }
 } finally {
  if(!$p.HasExited){$p.Kill();$p.WaitForExit()}
 }
 $elapsed=[Math]::Round(((Get-Date)-$start).TotalSeconds,3)
 Quiet
 $log=[string](Get-Content $e -Raw)
 $m=[regex]::Match($log,'prompt 1024 tokens ([\d.]+) tok/s, generated 256 tokens ([\d.]+) tok/s \(([^)]+)\).*?(\d+) of (\d+) guessed tokens right')
 $emit1=(Get-Content $o | Where-Object {$_ -match '^\d+(,\d+){255}$'} | Select-Object -Last 1)
 if($p.ExitCode -ne 0 -or $log -notmatch 'host=q4_0' -or !$m.Success -or !$emit1){throw "Incomplete $run"}
 $ss=[Security.Cryptography.SHA256]::Create()
 $hash=[BitConverter]::ToString($ss.ComputeHash([Text.Encoding]::ASCII.GetBytes($emit1))).Replace('-','').ToLower()
 $cap=[regex]::Match($log,'expert budget (\d+) MiB: (\d+) slot bytes, (\d+) experts')
 if(!$cap.Success -or [int]$cap.Groups[1].Value -ne $budget -or [long]$cap.Groups[2].Value -gt (1048576L*$budget) -or ($budget -gt 0 -and [int]$cap.Groups[3].Value -eq 0) -or [int]$m.Groups[5].Value -ne 0){throw 'Cache receipt or no-draft gate failed'}
 $row=[pscustomobject]@{case=$run;budget_mib=$budget;cached_experts=[int]$cap.Groups[3].Value;cache_slot_bytes=[long]$cap.Groups[2].Value;board_before_mib=$before;board_peak_mib=$peak;decode_tps=[double]$m.Groups[2].Value;prefill_tps=[double]$m.Groups[1].Value;draft_accept=[int]$m.Groups[4].Value;draft_attempt=[int]$m.Groups[5].Value;generated_hash=$hash;elapsed_s=$elapsed}
 $rows+=$row
 ConvertTo-Json -InputObject $rows -Depth 4|Set-Content (Join-Path $dir 'partial-summary.json') -Encoding ascii
 Write-Output ("R38 "+$run+" "+$row.decode_tps)
}
"R38_ACTUAL_CASES_COMPLETED=$($rows.Count)"
