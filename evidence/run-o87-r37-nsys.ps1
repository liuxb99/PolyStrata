param([Parameter(Mandatory=$true)][string]$BuildReceipt)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Set-Location -LiteralPath $root
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR' -or (git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'Wrong benchmark host or branch'}
$cutoff=(Get-Date).AddMinutes(40)
do{
 $raw=[string](Get-Content -LiteralPath $BuildReceipt -Raw)
 $match=[regex]::Match($raw,'"binary_sha256"\s*:\s*"([a-f0-9]{64})"')
 if($match.Success){break}
 if((Get-Date)-gt$cutoff){throw 'No verified NVTX executable receipt'}
 Start-Sleep -Seconds 10
}while($true)
if((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 8500000){throw 'Insufficient host RAM before Nsight'}
if((Get-PSDrive D).Free -lt 4GB){throw 'Insufficient trace disk space'}
$exe=Join-Path (Split-Path $root) '.dot-r37-nvtx/build-dot-r37-nvtx-msvc/strata-poly.exe'
if((Get-FileHash -LiteralPath $exe).Hash.ToLower() -ne $match.Groups[1].Value){throw 'Unexpected NVTX diagnostic binary'}
$out=Join-Path $root ('.local-r37-nsys '+(Get-Date -Format 'yyyyMMdd-HHmmss')).Replace(' ','-')
New-Item -ItemType Directory $out | Out-Null
$unique=Join-Path $out 'strata-poly-r37-profile.exe'
Copy-Item -LiteralPath $exe -Destination $unique
$ns='C:\Program Files\NVIDIA Corporation\Nsight Systems 2026.1.3\target-windows-x64\nsys.exe'
$prompt=Join-Path $root '.local-r36-fixtures/english.ids'
if((Get-FileHash -LiteralPath $prompt).Hash.ToLower() -ne '3ae2c3391839e9792a30bb88c5f7b1c4e2132c67ee20730aaebd1987cdb01bec'){throw 'Wrong English workload'}
$base='http://127.0.0.1:8080/health'
$initial=Invoke-RestMethod -Uri $base -DisableKeepAlive -TimeoutSec 2
if(!$initial.api_key -or !$initial.loaded -or $initial.max_context -ne 4352){throw 'Original service not verified'}
$priv=Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
$prod=(Get-Content -LiteralPath (Join-Path $priv 'latest.txt') -Raw).Trim()
$prodLog=Get-Item -LiteralPath (Join-Path $prod 'engine.log')
$stamp=$prodLog.LastWriteTimeUtc
$length=$prodLog.Length
$pid8080=[int](Get-Content -LiteralPath (Join-Path $prod 'server.pid') -Raw).Trim()
if(@(Get-NetTCPConnection -State Established -LocalPort 8080 -ErrorAction SilentlyContinue | Where-Object OwningProcess -eq $pid8080).Count){throw 'Production request in progress'}
$freemib=[int]((& nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits -i 0|Select-Object -First 1).Trim())
if($freemib -lt 4100){throw 'Insufficient production-safe VRAM for trace'}
$env:STRATA_Q4_SPARSE_CHECKPOINT='1'
$env:STRATA_FREEZE_EXPERTS='1'
$env:STRATA_GPU_EXPERTS='0'
Remove-Item Env:STRATA_GPU_EXPERT_BUDGET_MIB,Env:STRATA_Q4_CHECKPOINT_AUDIT,Env:STRATA_Q4_BATCH_DRAFT_FUSED,Env:STRATA_Q4_BATCH_TAIL_GRAPH -ErrorAction SilentlyContinue
$trace=Join-Path $out 'trace'
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$arg=@('profile','--trace=cuda,nvtx','--sample=none','--cpuctxsw=none','--stats=false','--force-overwrite=false',('--output='+$trace),$unique,'--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','4352','--prompt-batch','128','--threads','16','--no-gpu-experts','--ram-experts-mib','4096','--max-new','256','--tokens',('@'+$prompt),'--window','4','--temperature','0','--seed','20261208','--eos-ids','2147483647')
Write-Output "R37_ARTIFACT=$out"
$proc=Start-Process -FilePath $ns -ArgumentList $arg -PassThru -NoNewWindow -RedirectStandardOutput "$out/profile.stdout.txt" -RedirectStandardError "$out/profile.stderr.txt"
$null=$proc.Handle
$started=Get-Date
try{
 $samples=0
 while(!$proc.HasExited){
   $row=(& nvidia-smi --query-gpu=memory.free,temperature.gpu --format=csv,noheader,nounits -i 0).Split(',')|ForEach-Object {[int]$_.Trim()}
   if($row.Count -ne 2 -or $row[0] -lt 850 -or $row[1] -ge 88){throw 'GPU headroom or temperature guard'}
   $prodLog.Refresh()
   if($prodLog.LastWriteTimeUtc -ne $stamp -or $prodLog.Length -ne $length){throw 'Production activity: stop only the trace'}
   if((++$samples%3) -eq 0){
     if((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 4194304){throw '4 GiB host RAM guard'}
     $health=Invoke-RestMethod -Uri $base -DisableKeepAlive -TimeoutSec 2
     if(!$health.loaded){throw 'Original service is not healthy'}
   }
   if(((Get-Date)-$started).TotalSeconds -gt 145){throw 'Trace exceeded bounded duration'}
   Start-Sleep -Milliseconds 950
   $proc.Refresh()
 }
 $proc.WaitForExit()
 if($proc.ExitCode){throw 'Nsight process failed'}
} catch {
 $name='strata-poly-r37-profile.exe'
 Get-CimInstance Win32_Process -Filter "Name='$name'" -ErrorAction SilentlyContinue | Where-Object ExecutablePath -eq $unique | ForEach-Object {Stop-Process -Id $_.ProcessId -ErrorAction SilentlyContinue}
 if(!$proc.HasExited){$proc.Kill()}
 throw
}
& $ns export --type sqlite ('--output='+$trace+'.sqlite') ($trace+'.nsys-rep')
if($LASTEXITCODE){throw 'Nsight export failed'}
$workload=python evidence/validate-o87-r37-streams.py ($trace+'.sqlite')
if($LASTEXITCODE){throw 'Trace workload validation failed'}
[IO.File]::WriteAllText((Join-Path $out 'workload.json'),($workload -join [char]10)+[char]10)
$summary=python evidence/summarize-o87-r37-nsys.py ($trace+'.sqlite')
if($LASTEXITCODE){throw 'Decode attribution failed validation'}
[IO.File]::WriteAllText((Join-Path $out 'decode-summary.json'),($summary -join [char]10)+[char]10)
Write-Output 'R37_NATIVE_Q4_TRACE_OK'
