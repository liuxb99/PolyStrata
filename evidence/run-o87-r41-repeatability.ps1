param(
 [switch]$WaitForTransfer,
 [ValidateSet('natural-off-1','natural-on-1','natural-on-2','natural-off-2','fixed-off-1','fixed-on-1','fixed-on-2','fixed-off-2')]
 [string[]]$Cases=@('natural-off-1','natural-on-1','natural-on-2','natural-off-2','fixed-off-1','fixed-on-1','fixed-on-2','fixed-off-2'),
 [ValidateRange(145,300)][int]$MaxRunSeconds=145
)
$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR' -or (git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'Incorrect device or branch'}
$handoff=Join-Path $env:LOCALAPPDATA 'dot-mac-poly-model-transfer-v1'
if($WaitForTransfer){
 $deadline=(Get-Date).AddMinutes(100)
 while(!(Test-Path (Join-Path $handoff 'ENDED'))){
   if((Get-Date)-gt$deadline){throw 'No safe post-transfer GPU slot'}
   Start-Sleep -Seconds 10
 }
}
if(Test-Path (Join-Path $handoff 'ACTIVE')){throw 'Mac transfer owns the source I/O slot'}
$prior='.local-r37-nvtx-profile/out.txt'
if((Get-Content $prior -Raw) -notmatch 'R37_NATIVE_Q4_TRACE_OK'){throw 'Complete independent Nsight trace before this non-profiled test'}
$exe=(Resolve-Path build-msvc89/strata-poly-r36-measure-r35.exe).Path
if((Get-FileHash $exe).Hash.ToLower() -ne '879b9ff7ffc580c88966c46ec60ecad4d9866111e40e081f41cada082269f38f'){throw 'Wrong diagnostic executable'}
$dir=Join-Path (Get-Location) ('.local-r41-'+(Get-Date -Format yyyyMMdd-HHmmss))
New-Item -ItemType Directory $dir | Out-Null
"R41_WORK=$dir"
$prompt=(Resolve-Path .local-r36-fixtures/english.ids).Path
if((Get-FileHash $prompt).Hash.ToLower() -ne '3ae2c3391839e9792a30bb88c5f7b1c4e2132c67ee20730aaebd1987cdb01bec'){throw 'Unexpected fixture'}
$ref=(Get-Content .local-r36-20261208-162855/r35-1.stdout.txt | Where-Object {$_ -match '^\d+(,\d+){255}$'} | Select-Object -Last 1)
if(($ref -split ',').Count -ne 256){throw 'R35 real trajectory unavailable'}
$refFile=Join-Path $dir 'forced.ids'
[IO.File]::WriteAllText($refFile,$ref,[Text.Encoding]::ASCII)
$testExe=Join-Path $dir 'strata-r41-test.exe'
Copy-Item $exe $testExe
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$base=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','4352','--prompt-batch','128','--threads','16','--no-gpu-experts','--ram-experts-mib','4096','--max-new','256','--tokens',('@'+$prompt),'--temperature','0','--seed','20261208','--eos-ids','2147483647')
$env:STRATA_Q4_SPARSE_CHECKPOINT='1'; $env:STRATA_FREEZE_EXPERTS='1'; $env:STRATA_GPU_EXPERTS='0'
Remove-Item Env:STRATA_GPU_EXPERT_BUDGET_MIB,Env:STRATA_Q4_CHECKPOINT_AUDIT,Env:STRATA_Q4_BATCH_DRAFT_FUSED,Env:STRATA_Q4_BATCH_TAIL_GRAPH -ErrorAction SilentlyContinue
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
foreach($run in $Cases){
 Quiet
 if((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 8000000){throw 'Insufficient starting RAM'}
 $mode=if($run -match '-on-'){@('--window','4')}else{@('--window','1','--no-draft')}
 $arg=$base+$mode
 $fixed=$run.StartsWith('fixed')
 if($fixed){$arg+=@('--follow',('@'+$refFile))}
 $o=Join-Path $dir "$run.out"
 $e=Join-Path $dir "$run.err"
 $p=Start-Process $testExe -ArgumentList $arg -NoNewWindow -RedirectStandardOutput $o -RedirectStandardError $e -PassThru
 $null=$p.Handle
 $start=Get-Date; $samples=0
 try {
  while(!$p.HasExited){
   $v=(& nvidia-smi --query-gpu=memory.free,temperature.gpu --format=csv,noheader,nounits -i 0).Split(',') | ForEach-Object {[int]$_.Trim()}
   if($v.Count -ne 2 -or $v[0] -lt 850 -or $v[1] -ge 88){throw 'Device headroom guard'}
   if((++$samples % 3) -eq 0 -and (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 4194304){throw 'Host memory guard'}
   if(($samples%3) -eq 0){Quiet}; if(((Get-Date)-$start).TotalSeconds -gt $MaxRunSeconds){throw 'Timed run exceeded cap'}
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
 $row=[pscustomobject]@{case=$run;fixed=$fixed;fixed_ids_match=if($fixed){$emit1 -ceq $ref}else{$null};decode_tps=[double]$m.Groups[2].Value;prefill_tps=[double]$m.Groups[1].Value;draft_accept=[int]$m.Groups[4].Value;draft_attempt=[int]$m.Groups[5].Value;generated_hash=$hash;elapsed_s=$elapsed}
 $rows+=$row
 $rows|ConvertTo-Json -Depth 4|Set-Content (Join-Path $dir 'partial-summary.json') -Encoding ascii
 Write-Output ("R41 "+$run+" "+$row.decode_tps)
}
"R41_ACTUAL_CASES_COMPLETED=$($rows.Count)"
