param([Parameter(Mandatory=$true)][string]$BuildReceipt)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
Set-Location -LiteralPath $root
$expect=@{
 english='3ae2c3391839e9792a30bb88c5f7b1c4e2132c67ee20730aaebd1987cdb01bec'
 chinese='5e172c4c358cd9e0177d9320ee40575cdbc85972cf3455dab9a6369fcc30fd35'
 code='4762de1f0e4f3283106e79894283c5f1fa7f47e280fa13b75b554536ce73949a'
}
$deadline=(Get-Date).AddMinutes(24)
do{
  $raw=[string](Get-Content -LiteralPath $BuildReceipt -Raw)
  $m=[regex]::Match($raw,'"binary_sha256"\s*:\s*"([a-f0-9]{64})"')
  if($m.Success){break}
  if((Get-Date) -gt $deadline){throw 'MSVC R28 build did not produce binary receipt'}
  Start-Sleep -Seconds 8
}while($true)
$sha=$m.Groups[1].Value
Start-Sleep -Seconds 3
if((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory -lt 8000000){throw 'Insufficient RAM before historical matrix'}
foreach($lang in 'english','chinese','code'){
 $file=Join-Path $root ".local-r36-fixtures/$lang.ids"
 if((Get-FileHash -LiteralPath $file).Hash.ToLower() -ne $expect[$lang]){throw "Wrong $lang fixture"}
 Write-Output "FIXTURE=$lang"
 & (Join-Path $root 'evidence/run-o87-r36.ps1') -KeepProduction -Repeats 3 -HistoricalR28Sha256 $sha -PromptIdsFile $file
 Write-Output "FIXTURE_DONE=$lang"
}
