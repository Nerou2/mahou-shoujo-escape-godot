#Requires -Version 7.2
# Start the imported project twice with throw-away user data, on loopback only.
param(
    [string]$Godot = 'godot',
    [string]$MainPack,
    [switch]$ViaRelay
)
$ErrorActionPreference = 'Stop'
$engine = (Get-Command -CommandType Application $Godot | Select-Object -First 1).Source
$project = Split-Path -Parent $PSScriptRoot
$work = Join-Path ([IO.Path]::GetTempPath()) ("mahou-loopback-" + [guid]::NewGuid().ToString('N'))
$script = Join-Path $PSScriptRoot 'verify_multiplayer.gd'
if ($MainPack) { $MainPack = (Resolve-Path -LiteralPath $MainPack).Path }
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
try {
    $listener.Start()
    $port = $listener.LocalEndpoint.Port
} finally {
    $listener.Stop()
}

function Start-RoomProcess([string]$Role) {
    $profileDir = Join-Path $work $Role
    $log = Join-Path $work "$Role.log"
    [IO.Directory]::CreateDirectory($profileDir) | Out-Null
    $settings = [Diagnostics.ProcessStartInfo]::new($engine)
    $settings.UseShellExecute = $false
    $settings.CreateNoWindow = $true
    $settings.WorkingDirectory = $project
    foreach ($key in 'APPDATA','LOCALAPPDATA','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME','HOME') {
        $settings.Environment[$key] = $profileDir
    }
    $settings.Environment['ROOM_LOOPBACK_PAIRING'] = ''
    if ($ViaRelay -and $Role -eq 'host') {
        $settings.Environment['ROOM_LOOPBACK_PAIRING'] = [IO.File]::ReadAllText($pairing)
    }
    $arguments = @('--headless','--max-fps','60','--quit-after','2700','--log-file',$log)
    if ($MainPack) {
        $arguments += @('--main-pack',$MainPack)
    } else {
        $arguments += @('--path',$project)
    }
    $arguments += @('--script',$script,'--',$Role,"$port")
    foreach ($arg in $arguments) { $settings.ArgumentList.Add($arg) }
    [Diagnostics.Process]::Start($settings)
}

$instances = @{}
$pairing = Join-Path $work 'relay.tmp'
try {
    if ($ViaRelay) {
        [IO.Directory]::CreateDirectory($work) | Out-Null
        $exe = Join-Path $project 'build/房间中转.exe'
        $instances.relay = Start-Process -WindowStyle Hidden -FilePath $exe -PassThru `
            -ArgumentList ('--local-test {0} "{1}"' -f $port, $pairing)
        $until = [DateTime]::UtcNow.AddSeconds(6)
        while (!(Test-Path -LiteralPath $pairing) -or (Get-Item -LiteralPath $pairing).Length -ne 12) {
            if ($instances.relay.HasExited -or [DateTime]::UtcNow -gt $until) {
                throw 'Relay failed to start'
            }
            Start-Sleep -Milliseconds 100
        }
    }
    $instances.host = Start-RoomProcess 'host'
    $until = [DateTime]::UtcNow.AddSeconds(20)
    $hostLog = Join-Path $work 'host.log'
    while (!(Test-Path -LiteralPath $hostLog) -or
           !(Select-String -LiteralPath $hostLog -SimpleMatch 'LOOPBACK_READY' -Quiet)) {
        if ($instances.host.HasExited -or [DateTime]::UtcNow -gt $until) {
            throw 'Host failed to start'
        }
        Start-Sleep -Milliseconds 100
    }
    $instances.guest = Start-RoomProcess 'guest'
    foreach ($role in 'guest','host') {
        $instance = $instances[$role]
        if (!$instance.WaitForExit(45000)) { throw "$role took too long" }
        $log = Get-Content -LiteralPath (Join-Path $work "$role.log") -Raw
        if ($instance.ExitCode -ne 0 -or $log -match '(?m)^(SCRIPT ERROR|ERROR):' -or
            $log -notmatch "PASS multiplayer $role") {
            throw "$role verification failed"
        }
        Write-Output "OK multiplayer $role"
    }
} catch {
    Write-Warning "Logs in $work"
    Get-ChildItem -LiteralPath $work -File -Filter '*.log' | ForEach-Object {
        Get-Content -LiteralPath $_.FullName -Head 16 | Out-Host
    }
    throw
} finally {
    if ($instances.ContainsKey('relay') -and (Test-Path -LiteralPath $pairing)) {
        Remove-Item -LiteralPath $pairing
        $null = $instances.relay.WaitForExit(3000)
    }
    foreach ($instance in $instances.Values) {
        if (!$instance.HasExited) { $instance.Kill(); $instance.WaitForExit() }
        $instance.Dispose()
    }
}
# Remove only this run's generated, isolated profiles on success.
if ((Resolve-Path -LiteralPath $work).Path -eq $work -and
    (Split-Path $work -Parent) -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
    (Split-Path $work -Leaf) -match '^mahou-loopback-[0-9a-f]{32}$') {
    Remove-Item -LiteralPath $work -Recurse -Force
}
