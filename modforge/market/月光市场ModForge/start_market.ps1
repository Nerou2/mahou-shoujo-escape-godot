param([switch]$LocalOnly)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Set-Location $root

function Find-Node {
    $list = New-Object System.Collections.Generic.List[string]
    $list.Add((Join-Path $root 'runtime\node.exe'))
    $list.Add((Join-Path $root 'node.exe'))
    $cmd = Get-Command node.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source) { $list.Add($cmd.Source) }

    $known = @(
        (Join-Path $env:ProgramFiles 'nodejs\node.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'nodejs\node.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\nodejs\node.exe'),
        (Join-Path $env:LOCALAPPDATA 'nodejs\node.exe'),
        (Join-Path $env:ProgramData 'chocolatey\bin\node.exe'),
        (Join-Path $env:USERPROFILE 'scoop\apps\nodejs\current\node.exe'),
        'C:\nodejs\node.exe',
        'D:\nodejs\node.exe',
        'D:\Program Files\nodejs\node.exe'
    )
    foreach ($p in $known) {
        if ($p -and (Test-Path $p)) { $list.Add($p) }
    }
    foreach ($key in @('HKLM:\SOFTWARE\Node.js','HKCU:\SOFTWARE\Node.js')) {
        try {
            $v = (Get-ItemProperty -Path $key -ErrorAction Stop).InstallPath
            if ($v) {
                $p = Join-Path $v 'node.exe'
                if (Test-Path $p) { $list.Add($p) }
            }
        } catch {}
    }
    foreach ($p in $list) {
        if ($p -and (Test-Path $p)) {
            try {
                $ver = & $p --version 2>$null
                if ($LASTEXITCODE -eq 0 -and $ver) { return $p }
            } catch {}
        }
    }
    return $null
}

try {
    $node = Find-Node
    if (-not $node) {
        Add-Type -AssemblyName PresentationFramework
        [System.Windows.MessageBox]::Show(
            "没有找到 Node.js。" + [Environment]::NewLine + [Environment]::NewLine +
            "本包自带 runtime\node.exe；如果被删了，请安装 Node.js LTS，或把 node.exe 放回 runtime 目录。" + [Environment]::NewLine +
            "即将打开 Node.js 下载页。",
            "月光市场 ModForge",
            'OK', 'Warning') | Out-Null
        Start-Process 'https://nodejs.org/zh-cn/download'
        exit 1
    }
    Write-Host ('使用 Node: ' + $node)
    Write-Host '同步插件目录...'
    & $node (Join-Path $root 'sync_market.mjs')
    if ($LASTEXITCODE -ne 0) { throw 'sync_market.mjs 失败' }

    $listening = $false
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $tcp.Connect('127.0.0.1', 8899)
        $listening = $true
        $tcp.Close()
    } catch {}
    if (-not $listening) {
        if ($LocalOnly) { $env:HOST = '127.0.0.1' }
        Write-Host '启动本地市场服务器...'
        Start-Process -FilePath $node -ArgumentList @('server.mjs') -WorkingDirectory (Join-Path $root 'server')
        Start-Sleep -Seconds 2
    } else {
        Write-Host '市场已经在运行，直接打开网页。'
    }
    Start-Process 'http://127.0.0.1:8899'
    Write-Host '完成。关闭这个窗口不会停止市场服务器。'
    Start-Sleep -Seconds 2
} catch {
    Add-Type -AssemblyName PresentationFramework
    [System.Windows.MessageBox]::Show(('启动失败：' + $_.Exception.Message), '月光市场 ModForge', 'OK', 'Error') | Out-Null
    exit 1
}
