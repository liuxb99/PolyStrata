function Get-O87QuietProductionSnapshot {
    [CmdletBinding()] param()
    if ($env:COMPUTERNAME -ne 'DESKTOP-O87PJNR') { throw 'Wrong benchmark host' }
    $dir = Join-Path $env:LOCALAPPDATA 'PolyStrata-O87-private'
    $p = Join-Path $dir 'tailnet-no-key-effective.json'
    $transfer = Join-Path $env:LOCALAPPDATA 'dot-mac-poly-model-transfer-v1\ACTIVE'
    if (Test-Path -LiteralPath $transfer) { throw 'Model transfer owns host I/O' }
    $r = Get-Content -LiteralPath $p -Raw -ErrorAction Stop | ConvertFrom-Json
    if ($r.localhost_backend_port -ne 8081 -or $r.endpoint_port -ne 8080 -or [int]$r.pid -lt 1) {
        throw 'Unexpected active O87 route; never fall back to keyed rollback port'
    }
    $owner = @(Get-NetTCPConnection -State Listen -LocalPort 8081 -LocalAddress '127.0.0.1' -ErrorAction Stop)
    if ($owner.Count -ne 1 -or $owner[0].OwningProcess -ne [int]$r.pid) { throw 'Active listener does not match receipt' }
    $process = Get-Process -Id $r.pid -ErrorAction Stop
    $h = Invoke-RestMethod 'http://127.0.0.1:8081/health' -DisableKeepAlive -TimeoutSec 2
    if ($h.status -ne 'ok' -or $h.loaded -ne $true -or $h.api_key -ne $false -or $h.max_context -ne 4352 -or $h.model -ne 'Qwen4-35B-A3B-Abliterated-UD-IQ4_XS') {
        throw 'Expected loaded keyless Qwen4 production was not verified'
    }
    $local = [IO.Path]::GetFullPath([string]$r.local_path)
    $homeDir = [IO.Path]::GetFullPath($dir).TrimEnd('\') + '\'
    if (!$local.StartsWith($homeDir,[StringComparison]::OrdinalIgnoreCase)) { throw 'Unexpected log location in receipt' }
    $log = Get-Item -LiteralPath (Join-Path $local 'engine.log') -ErrorAction Stop
    if (($log.Attributes -band [IO.FileAttributes]::ReparsePoint) -or ((Get-Item -LiteralPath $local).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Untrusted production log path'
    }
    [pscustomobject]@{ PID=[int]$r.pid; Started=$process.StartTime.ToUniversalTime().Ticks; Receipt=(Get-FileHash $p).Hash; Modified=$log.LastWriteTimeUtc.Ticks; Bytes=$log.Length }
}
function Assert-O87QuietProduction {
    [CmdletBinding()] param([Parameter(Mandatory)]$Before)
    $after = Get-O87QuietProductionSnapshot
    foreach ($name in 'PID','Started','Receipt','Modified','Bytes') {
        if ($Before.$name -ne $after.$name) { throw "Production changed during benchmark: $name" }
    }
}
