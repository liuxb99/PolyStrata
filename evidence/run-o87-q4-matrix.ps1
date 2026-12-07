param([int[]]$Contexts=@(300,1024,4096),[int[]]$Widths=@(1,2,4),[int]$New=32,[switch]$Gate,[string]$Resume)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Set-Location $root
$exe=Join-Path $root 'build-msvc89\strata-poly.exe'
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$out=Join-Path $PSScriptRoot ('o87-q4-matrix-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
if ($Resume) {
 $out=(Resolve-Path -LiteralPath $Resume -ErrorAction Stop).Path
 if (!(Test-Path (Join-Path $out 'exe.sha256'))) { throw 'Missing binary identity in resume directory' }
} else { New-Item -ItemType Directory $out | Out-Null }
Write-Host $out
$env:STRATA_FREEZE_EXPERTS='1'
$baseline=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$exeSha=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
if ($Resume -and (Get-Content "$out\exe.sha256" -Raw).Trim() -ne $exeSha) { throw 'Resume binary SHA mismatch' }
if (!$Resume) { Set-Content "$out\exe.sha256" $exeSha }
function Run([string]$label,[string[]]$childArgs) {
 $prefix=Join-Path $out $label
 Set-Content "$prefix.args.txt" ($childArgs -join ' ') -Encoding ascii
 $start=Get-Date
 $peak=0
 $p=Start-Process -FilePath $exe -ArgumentList $childArgs -NoNewWindow -PassThru -RedirectStandardError "$prefix.stderr.txt" -RedirectStandardOutput "$prefix.stdout.txt"

 $null=$p.Handle
 while (!$p.HasExited) {
  $sample=(& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | Select-Object -First 1)
  if ($sample -match '^\s*[0-9]+\s*$'){$peak=[Math]::Max($peak,[int]$sample)}
  Start-Sleep -Milliseconds 900
  $p.Refresh()
 }
 $p.WaitForExit()
 $elapsed=((Get-Date)-$start).TotalSeconds
 $log=Get-Content "$prefix.stderr.txt" -Raw
 [pscustomobject]@{case=$label; exit=$p.ExitCode; wall_s=[Math]::Round($elapsed,2); gpu_board_peak_MiB=$peak; packed=($log -match 'host=q4_0'); exe_sha256=$exeSha} | ConvertTo-Json | Set-Content "$prefix.result.json"
 Write-Host "$label exit=$($p.ExitCode) wall=$elapsed boardMiB=$peak"
 if ($p.ExitCode -ne 0 -or $log -notmatch 'host=q4_0'){throw ('Packed run failed: '+$prefix)}
 return $log
}
if ($Gate) {
 $common=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','512','--prompt-batch','128','--threads','16','--no-gpu-experts','--max-new','1','--tokens',($baseline -join ','),'--window','4','--batch','2','--batch-mtp','--check-packed-spec')
 $log=Run 'r28-forced-boundary' $common
 if($log -notmatch 'packed-spec PASS'){throw 'Forced boundary evidence missing'}
}
$failed=0
$draftReceipt=',\s*[0-9]+\s+of\s+[1-9][0-9]*\s+guesses right'
foreach($n in $Contexts){
 $tokens=(0..($n-1) | ForEach-Object {$baseline[$_ % $baseline.Count]}) -join ','
 foreach($b in $Widths){
  # Nonstaggered by design: every prompt starts beyond the 256-token hot budget.
  # Four-way comparison still uses distinct prompt suffixes by check-batch design.
  $case="prompt-$n-batch-$b"
  if ($Resume -and (Test-Path "$out\$case.result.json")) {
   $receipt=Get-Content "$out\$case.result.json" -Raw | ConvertFrom-Json
   $old=Get-Content "$out\$case.stderr.txt" -Raw
   if ($receipt.exit -eq 0 -and $receipt.packed -and $receipt.exe_sha256 -eq $exeSha -and $old -match $draftReceipt) {
    Write-Host "$case reuses verified packed run (same binary)"
    continue
   }
   throw "Existing failed or incomplete $case; keep its evidence and diagnose separately"
  }
  try {
  $log=Run "prompt-$n-batch-$b" @('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context',($n+$New+32),'--prompt-batch','128','--threads','16','--no-gpu-experts','--max-new',$New,'--tokens',$tokens,'--window','4','--batch',$b,'--batch-mtp','--check-batch',$b)
   if ($log -notmatch $draftReceipt) { throw "No actual MTP drafts in $case" }
  } catch {
   $failed++
   $_.Exception.Message | Set-Content "$out\$case.failed.txt"
   Write-Warning $_.Exception.Message
  }
 }
}
if ($failed -gt 0) { exit 1 }
