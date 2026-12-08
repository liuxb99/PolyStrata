param([ValidateSet(1,3)][int]$Repeats=3,[switch]$KeepProduction,[string]$PromptIdsFile,[switch]$PauseProduction,[ValidatePattern('^[0-9a-f]{64}$')][string]$HistoricalR28Sha256)
$ErrorActionPreference='Stop'
if($KeepProduction -and $PauseProduction){throw 'Conflicting service options'}
$KeepProduction = !$PauseProduction
$ProgressPreference='SilentlyContinue'
$root=Split-Path $PSScriptRoot
Set-Location -LiteralPath $root
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR' -or (git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'Wrong device or branch'}
$head=(git rev-parse HEAD)
git merge-base --is-ancestor 1fede169a7e455b20e2f72d5e614397e99701a1d $head
if($LASTEXITCODE -ne 0){throw 'Unexpected R35 baseline'}
$out=Join-Path $root ('.local-r36-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $out | Out-Null
Write-Output ('R36_WORK='+$out)
$build=Join-Path $root 'build-msvc89'
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
if(!(Test-Path $model)){throw 'Existing model not found'}
$expected=@{r35='879b9ff7ffc580c88966c46ec60ecad4d9866111e40e081f41cada082269f38f';r34='1d9ffde4c113e2ec30b541d41c30010774c3f49d3ddd47b3327404aec84a40a7'}
$bins=@{}
$control='r34'
if($HistoricalR28Sha256){
 $oldRoot=Join-Path (Split-Path $root) '.dot-r36-r28'
 if((git -C $oldRoot rev-parse HEAD) -ne '61b529a114b88c62bf7bba45f9ac6b0b51555a04' -or (git -C $oldRoot branch --show-current) -or (git -C $oldRoot status --porcelain --untracked-files=no)){throw 'Invalid detached historical source checkout'}
 $expected.r28=$HistoricalR28Sha256.ToLower()
 $control='r28'
}
foreach($arm in 'r35',$control){
 $existing=switch($arm){
  'r35' {Join-Path $build 'strata-poly-r35.exe'}
  'r34' {Join-Path $build 'strata-poly.exe'}
  'r28' {Join-Path $oldRoot 'build-dot-r36-r28-msvc/strata-poly.exe'}
 }
 if((Get-FileHash $existing).Hash.ToLower() -ne $expected[$arm]){throw ('Wrong historical binary hash: '+$arm)}
 $copy=Join-Path $build ('strata-poly-r36-measure-'+$arm+'.exe')
 if(!(Test-Path $copy)){Copy-Item -LiteralPath $existing -Destination $copy -ErrorAction Stop}
 if((Get-FileHash $copy).Hash.ToLower() -ne $expected[$arm]){throw 'Independent benchmark executable mismatch'}
 $bins[$arm]=$copy
}
$base=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$ids=(0..1023 | ForEach-Object {$base[$_%$base.Count]}) -join ','
if($PromptIdsFile){
 $ids=(Get-Content -LiteralPath $PromptIdsFile -Raw).Trim()
 if($ids -notmatch '^[0-9]+(,[0-9]+){1023}$' -or @($ids.Split(',') | Where-Object {[int64]$_ -ge 248320}).Count){throw 'Prompt must be exactly 1024 valid Qwen4 token IDs'}
}
$prompt=Join-Path $out 'prompt-1024.ids'
[IO.File]::WriteAllText($prompt,$ids,[Text.Encoding]::ASCII)
$arg=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','4352','--prompt-batch','128','--threads','16','--no-gpu-experts','--ram-experts-mib','4096','--max-new','256','--tokens',('@'+$prompt),'--window','4','--temperature','0','--seed','20261208','--eos-ids','2147483647')
[IO.File]::WriteAllText((Join-Path $out 'command-args.txt'),($arg -join ' '),[Text.Encoding]::ASCII)
$env:STRATA_Q4_SPARSE_CHECKPOINT='1'
$env:STRATA_FREEZE_EXPERTS='1'
$env:STRATA_GPU_EXPERTS='0'
Remove-Item Env:STRATA_Q4_CHECKPOINT_AUDIT,Env:STRATA_Q4_BATCH_DRAFT_FUSED,Env:STRATA_Q4_BATCH_TAIL_GRAPH -ErrorAction SilentlyContinue
$priv=Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
$d=(Get-Content "$priv\latest.txt" -Raw).Trim()
$owner=[int](Get-Content "$d\server.pid" -Raw).Trim()
$cfg=Get-Content "$d\config.json" -Raw|ConvertFrom-Json
if($cfg.parallel -ne 4 -or (Get-FileHash $cfg.exe).Hash.ToLower() -ne $expected.r35){throw 'Production is not the known original R35 batch4'}
$healthUrl='http://127.0.0.1:8080/health'
$healthBefore=Invoke-RestMethod -Uri $healthUrl -DisableKeepAlive -TimeoutSec 3
if(!$healthBefore.loaded -or !$healthBefore.api_key -or $healthBefore.max_context -ne 4352){throw 'Production health identity is unexpected'}
$sv=Get-CimInstance Win32_Process -Filter "ProcessId=$owner"
$child=@(Get-CimInstance Win32_Process -Filter "ParentProcessId=$owner"|Where-Object Name -eq 'strata-poly-r35.exe')
$listener=@(Get-NetTCPConnection -State Listen -LocalPort 8080 | Where-Object LocalAddress -eq '127.0.0.1')
if($sv.Name -ne 'python.exe' -or $child.Count -ne 1 -or $listener.Count -ne 1 -or $listener[0].OwningProcess -ne $owner){throw 'Production process ownership could not be verified'}
if(!(Test-Path "$priv\api-key.dpapi")){throw 'No existing auth material to restore the service'}
function HasLocalListener { return @(Get-NetTCPConnection -State Listen -LocalPort 8080 -ErrorAction SilentlyContinue|Where-Object LocalAddress -eq '127.0.0.1').Count -gt 0 }
$prodLog=Get-Item -LiteralPath (Join-Path $d 'engine.log')
$prodStamp=$prodLog.LastWriteTimeUtc
$prodLength=$prodLog.Length
function Test-QuietProduction {
 if(!$KeepProduction){return}
 $prodLog.Refresh()
 if(!$prodLog.Exists -or $prodLog.LastWriteTimeUtc -ne $prodStamp -or $prodLog.Length -ne $prodLength){throw 'Concurrent production engine activity invalidates this comparison'}
 $active=@(Get-NetTCPConnection -State Established -LocalPort 8080 -ErrorAction SilentlyContinue | Where-Object {$_.OwningProcess -eq $owner -and $_.LocalAddress -eq '127.0.0.1'})
 if($active.Count){throw 'Concurrent production API connection invalidates this comparison'}
}
$closed=$false
try{
 if(!$KeepProduction){
 $localProbe=@($PID)
 $logStamp=(Get-Item (Join-Path $d 'engine.log')).LastWriteTimeUtc
 for($i=0;$i -lt 15;$i++){
   $busy=@(Get-NetTCPConnection -State Established -LocalPort 8080 -ErrorAction SilentlyContinue | Where-Object {$_.OwningProcess -eq $owner -and $_.LocalAddress -eq '127.0.0.1'})
   $busy=@($busy|Where-Object {
      $remote=$_.RemotePort
      !$remote -or !(@(Get-NetTCPConnection -State Established -LocalPort $remote -ErrorAction SilentlyContinue|Where-Object {$_.RemotePort -eq 8080 -and $_.OwningProcess -in $localProbe}).Count)
   })
   if($busy.Count -eq 0){break}; Start-Sleep -Seconds 1
 }
 if($busy.Count -gt 0){throw 'Skip interruption while a localhost/API connection is active'}
 if((Get-Item (Join-Path $d 'engine.log')).LastWriteTimeUtc -ne $logStamp){throw 'Engine has ongoing activity; no interruption'}
 Write-Output "STOPPING_VERIFIED_R35_PID=$owner"
 Stop-Process -Id $owner -ErrorAction Stop
 $closed=$true
 Write-Output "O87_LOCAL_SERVICE_STOPPED"
 $left=Get-CimInstance Win32_Process -Filter "ProcessId=$($child[0].ProcessId)" -ErrorAction SilentlyContinue
 if($left -and $left.ParentProcessId -eq $owner -and $left.Name -eq 'strata-poly-r35.exe' -and $left.CreationDate -eq $child[0].CreationDate){Stop-Process -Id $left.ProcessId -ErrorAction Stop}
 for($i=0;$i -lt 10;$i++){
   $v=& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -i 0
   if($LASTEXITCODE -eq 0 -and [int]$v -le 1800 -and !(HasLocalListener)){break}
   Start-Sleep -Seconds 1
 }
 if([int]$v -gt 1800 -or (HasLocalListener)){throw 'Board or local port did not release safely'}
 }
 for($i=1;$i -le $Repeats;$i++){
  $order=if($i%2){@('r35',$control)}else{@($control,'r35')}
  foreach($arm in $order){
   $prefix=Join-Path $out "$arm-$i"
   Test-QuietProduction
   $start=Get-Date
   $proc=Start-Process -FilePath $bins[$arm] -ArgumentList $arg -WorkingDirectory $root -PassThru -NoNewWindow -RedirectStandardOutput "$prefix.stdout.txt" -RedirectStandardError "$prefix.stderr.txt"
   $null=$proc.Handle
   $peak=0; $samples=0
   while(!$proc.HasExited){
     $row=(& nvidia-smi --query-gpu=memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits -i 0).Split(',') | ForEach-Object {[int]$_.Trim()}
     if($row.Count -eq 3){
       $peak=[Math]::Max($peak,$row[0])
       if($row[1]-$row[0] -lt 850 -or $row[2] -ge 88){Stop-Process -Id $proc.Id; throw 'Benchmark GPU margin / temperature guard triggered'}
     }
     if((++$samples % 3) -eq 0 -and (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 4194304){Stop-Process -Id $proc.Id; throw 'Host free memory below 4 GiB'}
     if(((Get-Date)-$start).TotalSeconds -gt 145){Stop-Process -Id $proc.Id; throw 'Benchmark timed out'}
     Start-Sleep -Milliseconds 900; $proc.Refresh()
   }
   $proc.WaitForExit()
   Test-QuietProduction
   $log=Get-Content "$prefix.stderr.txt" -Raw
   $emit=(Get-Content "$prefix.stdout.txt" | Where-Object {$_ -match '^\d+(,\d+)+$'} | Select-Object -Last 1)
   $m=[regex]::Match($log,'prompt (\d+) tokens ([0-9.]+) tok/s, generated (\d+) tokens ([0-9.]+) tok/s \(([^)]+)\).*?(\d+) of (\d+) guessed tokens right')
   if($proc.ExitCode -ne 0 -or !$m.Success -or $m.Groups[1].Value -ne '1024' -or $m.Groups[3].Value -ne '256' -or ($emit -split ',').Count -ne 256 -or $log -notmatch 'host=q4_0'){
      throw ('Native Q4 or exact token count gate failed for '+$arm+' pass '+$i)
   }
   [pscustomobject]@{arm=$arm; repeat=$i; abi='Native Packed Q4_0';resident=256;context=4352;prompt=1024;generated=256; finish=$m.Groups[5].Value;prefill_tps=[double]$m.Groups[2].Value;decode_tps=[double]$m.Groups[4].Value;draft_accept=[int]$m.Groups[6].Value;draft_attempt=[int]$m.Groups[7].Value;BoardSamplePeakMiB=$peak;wall_s=[Math]::Round(((Get-Date)-$start).TotalSeconds,3);binary_sha256=$expected[$arm];stdout_sha256=(Get-FileHash "$prefix.stdout.txt").Hash.ToLower()}|ConvertTo-Json|Set-Content "$prefix.json" -Encoding ascii
   Write-Output "$arm pass=$i prefill=$($m.Groups[2].Value) decode=$($m.Groups[4].Value) decoded=256"
  }
 }
} finally {
 if($closed){
  Write-Output "BEGIN_RESTORE_ORIGINAL_R35"
  if(!(HasLocalListener)){
   for($j=0;$j -lt 12;$j++){ $v=& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -i 0; if($LASTEXITCODE -eq 0 -and [int]$v -le 1800){break}; Start-Sleep -Seconds 1 }
   & "$PSScriptRoot\start-o87-r35.ps1" -Parallel 4
  }
  $restored=$false
  for($j=0;$j -lt 60;$j++){
    try{$h=Invoke-RestMethod -Uri $healthUrl -DisableKeepAlive -TimeoutSec 2
      if($h.status -eq 'ok' -and $h.loaded -and $h.api_key -and $h.max_context -eq 4352){$restored=$true;break}
    }catch{}
    Start-Sleep -Seconds 2
  }
  [pscustomobject]@{originalServiceRestored=$restored; port=8080; productionConfigurationChanged=$false}|ConvertTo-Json|Set-Content "$out\restore.json" -Encoding ascii
  if(!$restored){throw 'Production restore requires immediate verification'}
 }
}
