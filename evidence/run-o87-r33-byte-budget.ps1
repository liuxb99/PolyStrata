$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
if((git branch --show-current) -ne 'rd/o87-qwen4-native-q4'){throw 'wrong branch'}
$base=git rev-parse HEAD
if($base -ne '9f4d196780916344326089f30180a984a2e0b7eb'){throw 'wrong R32 base'}
$build=(Get-Item evidence/r33-bytebuild.log)
$binary=(Resolve-Path 'build-msvc89/strata-poly.exe').Path
$old=(Get-Content evidence/r32-results/summary.json -Raw|ConvertFrom-Json)[0].executable_sha256
$hash=(Get-FileHash $binary -Algorithm SHA256).Hash.ToLower()
if($hash -eq $old -or (Get-Item $binary).LastWriteTime -lt $build.CreationTime){throw 'new binary not built'}
$out=Join-Path $PSScriptRoot ('o87-r33-byte-budget-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory $out|Out-Null
$board=(Get-Command nvidia-smi.exe -ErrorAction Stop).Source
$seed=@(791,4062,14198,374,279,4325,369,832,13,198,785,2710,3418,311,264,2716)
$model='D:\GGUF\Qwen4-35B-A3B-UD-IQ4_XS\Qwen4-35B-A3B-abliterated-UD-IQ4_XS-00001-of-00002.gguf'
$env:STRATA_Q4_BATCH_DRAFT_FUSED='0'
$env:STRATA_Q4_BATCH_TAIL_GRAPH='0'
$env:STRATA_Q4_DRAFT_AUDIT='1'
$env:STRATA_FREEZE_EXPERTS='1'
function Mem {try{[int]((& $board --query-gpu=memory.used --format=csv,noheader,nounits -i 0|Select-Object -First 1).Trim())}catch{-1}}
$all=@()
function Trial($tag,$promptN,$budget,$exact,$negative) {
  Remove-Item Env:STRATA_GPU_EXPERT_BUDGET_MIB,Env:STRATA_GPU_EXPERTS -ErrorAction SilentlyContinue
  if($null -ne $budget){$env:STRATA_GPU_EXPERT_BUDGET_MIB=[string]$budget}
  if($null -ne $exact){$env:STRATA_GPU_EXPERTS=[string]$exact}
  $tok=(0..($promptN-1)|ForEach-Object {$seed[$_ % $seed.Count]}) -join ','
  $ctx=512;if($promptN -gt 512){$ctx=4352}
  # PowerShell passes these arrays directly. Use a short deterministic prompt under the Windows process limit.
  $arg=@('--model',$model,'--basinkv','--basinkv-resident','256','--basinkv-kv-quant','q4_0','--max-context',[string]$ctx,'--prompt-batch','128','--threads','16','--max-new','32','--tokens',$tok,'--window','4','--batch','4','--batch-mtp','--check-batch','4')
  Set-Content "$out\$tag.args" ($arg -join ' ') -Encoding ascii
  $before=Mem
  if($before -lt 0 -or $before -gt 2500){throw 'O87 GPU unavailable or another large job is resident'}
  $peak=$before;$started=Get-Date
  $p=Start-Process -FilePath $binary -ArgumentList $arg -NoNewWindow -PassThru -RedirectStandardOutput "$out\$tag.out" -RedirectStandardError "$out\$tag.err"
  $null=$p.Handle
  do {
    $m=Mem;if($m -gt $peak){$peak=$m}
    if(((Get-Date)-$started).TotalSeconds -gt 290){$p.Kill();$p.WaitForExit();break}
  }while(!$p.WaitForExit(550))
  $log=Get-Content "$out\$tag.err" -Raw
  $d=([regex]::Matches($log,'(?m)^q4-draft-audit[^\r\n]*') | ForEach-Object Value) -join "\n"
  $split=[regex]::Match($log,'cache set (\d+) experts fnv ([0-9a-f]+)')
  $cap=[regex]::Match($log,'expert budget (\d+) MiB: (\d+) slot bytes, (\d+) experts')
  $rate=[regex]::Match($log,'\(([\d.]+) tok/s together\)')
  $greedy=[regex]::Matches($log,'check-batch: sequence \d+: the first 32 of 32 tokens as on its own').Count
  if($negative) {
    $pass=$p.ExitCode -ne 0 -and $log -match $negative
  } else {
    $pass=$p.ExitCode -eq 0 -and $log -match 'host=q4_0' -and $greedy -eq 4 -and $d.Length -gt 0
    if($null -ne $budget){$pass=$pass -and $cap.Success -and [long]$cap.Groups[2].Value -le ([long]$budget*1048576)}
  }
  $rec=[pscustomobject]@{case=$tag;prompt=$promptN;requested_mib=$budget;requested_experts=$exact;exit=$p.ExitCode;passed=$pass;native_packed=($log -match 'host=q4_0');greedy_checks=$greedy;ordered_drafts_sha=if($d){[BitConverter]::ToString(([Security.Cryptography.SHA256]::Create()).ComputeHash([Text.Encoding]::UTF8.GetBytes($d))).Replace('-','').ToLower()}else{''};cache_count=if($cap.Success){[int]$cap.Groups[3].Value}elseif($split.Success){[int]$split.Groups[1].Value}else{0};cache_hash=$split.Groups[2].Value;slot_bytes=if($cap.Success){[long]$cap.Groups[2].Value}else{$null};board_peak_mib=$peak;board_before_mib=$before;elapsed_s=[Math]::Round(((Get-Date)-$started).TotalSeconds,2);tps=if($rate.Success){[double]$rate.Groups[1].Value}else{0};exe_sha=$hash;parent_commit=$base}
  $script:all+= $rec
  $script:all | ConvertTo-Json -Depth 5 | Set-Content "$out/summary.json" -Encoding ascii
  if(!$pass){throw ("failed "+$tag)}
  return $rec
}
$null=Trial mixed 96 128 64 'mutually exclusive'
$null=Trial malformed 96 '12.5' $null 'must be an integer'
$zero=Trial budget0 300 0 $null $null
$zeroExact=Trial exact0 300 $null 0 $null
if($zero.cache_count -ne 0 -or $zeroExact.ordered_drafts_sha -ne $zero.ordered_drafts_sha){throw 'zero mismatch'}
$a=Trial budget110 300 110 $null $null
$b=Trial exact110-match 300 $null $a.cache_count $null
if($a.cache_count -lt 1 -or !$a.cache_hash -or $a.cache_hash -ne $b.cache_hash -or $a.ordered_drafts_sha -ne $b.ordered_drafts_sha){throw '110 MiB paired exact mismatch'}
$c=Trial budget220 300 220 $null $null
$d=Trial exact220-match 300 $null $c.cache_count $null
if($c.cache_count -le $a.cache_count -or !$c.cache_hash -or $c.cache_hash -ne $d.cache_hash -or $c.ordered_drafts_sha -ne $d.ordered_drafts_sha){throw '220 MiB paired exact mismatch'}
$long=Trial budget110-long 4096 110 $null $null
$longExact=Trial exact110-long-match 4096 $null $long.cache_count $null
if($long.cache_hash -ne $longExact.cache_hash -or $long.ordered_drafts_sha -ne $longExact.ordered_drafts_sha){throw 'long cache pairing mismatch'}
$def=Trial default 300 $null $null $null
'PASS' | Set-Content "$out/gate.txt" -Encoding ascii
Get-Content "$out/summary.json"
