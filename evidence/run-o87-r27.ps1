param([int]$Prompt=96,[int]$Batch=4,[int]$New=32,[int]$Context=512)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path $PSScriptRoot
Set-Location $root
$exe = Join-Path $root 'build-msvc89\strata-poly.exe'
$model = 'D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$ids=(0..($Prompt-1) | ForEach-Object { @(791, 4062, 14198, 374, 279, 4325, 369, 832, 13, 198, 785, 2710, 3418, 311, 264, 2716)[($_ % 16)] }) -join ','
$logs=Join-Path $PSScriptRoot 'r27-results'
New-Item -Force -ItemType Directory $logs | Out-Null
$common=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context',$Context,'--prompt-batch','128','--threads','16','--max-new',$New,'--tokens',$ids,'--no-gpu-experts')
$env:STRATA_FREEZE_EXPERTS='1'
function Run($exe,$argv,$log) {
 $flags=@{}; if($argv.Count){$flags.ArgumentList=$argv}; $p=Start-Process -FilePath $exe @flags -NoNewWindow -Wait -PassThru -RedirectStandardError "$logs\$log.stderr.txt" -RedirectStandardOutput "$logs\$log.stdout.txt"
 Set-Content -LiteralPath "$logs\$log.exit.txt" -Value $p.ExitCode
 if($p.ExitCode -ne 0){ throw ($log+' exit '+$p.ExitCode) }
}
Run (Join-Path $root 'build-msvc89\poly_basinkv_test.exe') @() 'basinkv'
Run $exe ($common+@('--batch',$Batch,'--batch-mtp','--check-batch',$Batch,'--check-stagger')) "mtp-$Prompt-$Batch"
Run $exe ($common+@('--window','1')) "single-control-$Prompt"
Run $exe ($common+@('--window','4','--lookup','2')) "single-window-$Prompt"
