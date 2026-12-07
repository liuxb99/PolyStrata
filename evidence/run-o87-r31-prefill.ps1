$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Set-Location $root
$exe=Join-Path $root 'build-msvc89\strata-poly.exe'
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$out=Join-Path $PSScriptRoot ('o87-r31-prefill-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $out | Out-Null
Write-Host $out
$env:STRATA_FREEZE_EXPERTS='1'
$env:STRATA_Q4_BATCH_DRAFT_FUSED='0'
$env:STRATA_Q4_DRAFT_AUDIT='0'
$seed=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$sha=(Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
$rows=@();$motion=$true
foreach($n in @(1103,4096)){
  $rng=[Random]::new(20261207)
  if($n -eq 1103){$ids=(1..$n | ForEach-Object {$seed[$rng.Next($seed.Count)]}) -join ','}
  else {$ids=(0..($n-1) | ForEach-Object {$seed[$_ % $seed.Count]}) -join ','}
  $argv=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context',($n+64),'--prompt-batch','128','--threads','16','--no-gpu-experts','--max-new','32','--tokens',$ids,'--window','1','--top-probs','5')
  Set-Content "$out\$n.args.txt" ($argv -join ' ') -Encoding ascii
  $result=@{}
  foreach($stage in @(4096,1024)){
   $env:STRATA_BASIN_Q4_PREFILL_STAGE="$stage"
   $label="$n-$stage"; $start=Get-Date
   $p=Start-Process -FilePath $exe -ArgumentList $argv -NoNewWindow -PassThru -RedirectStandardError "$out\$label.stderr.txt" -RedirectStandardOutput "$out\$label.stdout.txt"
   $null=$p.Handle;$p.WaitForExit()
   $log=Get-Content "$out\$label.stderr.txt" -Raw
   $m=[regex]::Match($log,'Qwen4 Q4 prefill stage: rows=(\d+) byte_pair=(\d+) default_rows=(\d+) default_byte_pair=(\d+)')
   $result[$stage]=@{exit=$p.ExitCode; packed=($log -match 'host=q4_0'); rows=if($m.Success){[int]$m.Groups[1].Value}else{0}; kv_pair_bytes=if($m.Success){[int]$m.Groups[2].Value}else{0}; sec=[Math]::Round(((Get-Date)-$start).TotalSeconds,3); sha=(Get-FileHash "$out\$label.stdout.txt" -Algorithm SHA256).Hash.ToLower()}
  }
  $a=$result[4096];$b=$result[1024]
  $lines=(Get-Content "$out\$n-4096.stdout.txt" -Raw).Trim()
  $pass=$a.exit -eq 0 -and $b.exit -eq 0 -and $a.packed -and $b.packed -and $b.rows -eq 1024 -and $a.rows -gt $b.rows -and $a.kv_pair_bytes -gt $b.kv_pair_bytes -and $a.sha -eq $b.sha -and $lines.Split(',').Count -eq 32
  $rows+=@{context=$n; passed=$pass; executable_sha256=$sha; exact_tokens_sha256=($a.sha -eq $b.sha); baseline=$a; packed_bounded=$b}
  if(!$pass){$motion=$false}
}
$rows | ConvertTo-Json -Depth 5 | Set-Content "$out\summary.json"
Get-Content "$out\summary.json"
if(!$motion){exit 1}
