param([ValidateSet(1,4)][int]$Parallel=4,[switch]$Audit)
$ErrorActionPreference='Stop'
$root='D:\AI-llama-cpp\PolyStrata\rd-q4'
Set-Location $root
if($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR'){throw 'wrong device'}
if((git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'wrong branch'}
if(Get-NetTCPConnection -State Listen -LocalPort 8080 -ErrorAction SilentlyContinue|Where-Object {$_.LocalAddress -in '127.0.0.1','0.0.0.0','::','::1'}){throw 'local 8080 is already owned'}
$ts=(& tailscale serve status|Out-String)
if($ts -notmatch '8080 \(tailnet only\)' -or $ts -notmatch '127\.0\.0\.1:8080'){throw 'existing private Tailscale mapping not found'}
$board=& nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits -i 0
if($LASTEXITCODE -ne 0 -or [int]$board -gt 1800){throw 'GPU busy / not ready'}
$bin=Join-Path $root ('build-msvc89\'+$(if($Parallel -eq 4){'strata-poly-r35.exe'}else{'strata-poly.exe'}))
$sha=if($Parallel -eq 4){'879b9ff7ffc580c88966c46ec60ecad4d9866111e40e081f41cada082269f38f'}else{'1d9ffde4c113e2ec30b541d41c30010774c3f49d3ddd47b3327404aec84a40a7'}
if((Get-FileHash $bin).Hash.ToLower() -ne $sha){throw 'unverified binary'}
$priv=Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
New-Item -Force -ItemType Directory $priv|Out-Null
$keyfile=Join-Path $priv 'api-key.dpapi'
if(!(Test-Path $keyfile)){
 $rng=[Security.Cryptography.RandomNumberGenerator]::Create()
 try{$b=New-Object byte[] 32;$rng.GetBytes($b);$key=[BitConverter]::ToString($b).Replace('-','').ToLower()}finally{$rng.Dispose()}
 (ConvertTo-SecureString $key -AsPlainText -Force|ConvertFrom-SecureString)|Set-Content $keyfile -Encoding ascii
}
$ss=ConvertTo-SecureString ((Get-Content $keyfile -Raw).Trim())
$ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss)
try{$env:STRATA_API_KEY=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)}finally{[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)}
$tag=Get-Date -Format 'yyyyMMdd-HHmmss'
$d=Join-Path $priv $tag
New-Item -ItemType Directory $d|Out-Null
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$tok='D:\AI-llama-cpp\PolyStrata-data\packs\qwen4-qwen4-35b-a3b-abliterated-ud-iq4_xs\tokenizer'
if(!(Test-Path "$tok/vocab.json") -or !(Test-Path $model)){throw 'local inputs missing'}
$ea=@('--model',$model,'--serve','--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context','4352','--prompt-batch','128','--threads','16','--window','4'); if($Parallel -eq 4){$ea+=@('--batch','4','--batch-mtp')}
$cfg=@{exe=$bin;args=$ea;cwd=$root;tokenizer=$tok;model_name='Qwen4-35B-A3B-Abliterated-UD-IQ4_XS';arch='qwen4exp';backend='cuda';drafting='mtp';parallel=$Parallel;log="$d/engine.log";host='127.0.0.1';env=@{STRATA_Q4_SPARSE_CHECKPOINT='1';STRATA_FREEZE_EXPERTS='1';STRATA_GPU_EXPERTS='0';STRATA_Q4_BATCH_DRAFT_FUSED='0';STRATA_Q4_BATCH_TAIL_GRAPH='0'}}
if($Audit){$cfg.env.STRATA_Q4_CHECKPOINT_AUDIT='1'}
$enc=New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText("$d/config.json",($cfg|ConvertTo-Json -Depth 8),$enc)
$python=(Get-Command python.exe).Source
$a=@('terminal/serve/server.py','--engine','strata','--config',"$d/config.json",'--host','127.0.0.1','--port','8080','--offline','--ready-file',"$d/ready.json")
$p=Start-Process -FilePath $python -ArgumentList $a -PassThru -WindowStyle Hidden -RedirectStandardOutput "$d/server.out" -RedirectStandardError "$d/server.err"
Remove-Item Env:STRATA_API_KEY -ErrorAction SilentlyContinue
$d|Set-Content "$priv/latest.txt" -Encoding ascii
$p.Id|Set-Content "$d/server.pid" -Encoding ascii
Write-Output ('R35_API_STARTING_PID='+$p.Id)
