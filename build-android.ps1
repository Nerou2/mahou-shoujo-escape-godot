#requires -Version 7.0
param([string]$Godot = $env:GODOT_EXE, [string]$Sdk = $env:ANDROID_HOME, [string]$Jdk = $env:JAVA_HOME, [switch]$ProgressBridge)
$ErrorActionPreference = 'Stop'
if (!$Godot) { $Godot = "$HOME\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe" }
$Godot = (Resolve-Path -LiteralPath $Godot).Path
function Read-AndroidSetting([string]$Name) {
    $match = Select-String -LiteralPath "$env:APPDATA\Godot\editor_settings-4.7.tres" -Pattern "^export/android/$Name = .(.+).$"
    return $match.Matches[0].Groups[1].Value
}
if (!$Sdk) { $Sdk = Read-AndroidSetting 'android_sdk_path' }
if (!$Jdk) { $Jdk = Read-AndroidSetting 'java_sdk_path' }
$tools = (Get-ChildItem -Directory -LiteralPath "$Sdk\build-tools" | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1).FullName
$keys = Join-Path $env:LOCALAPPDATA 'MahouEscape\AndroidSigning'
$store = Join-Path $keys 'factory.p12'
$passFile = Join-Path $keys 'factory.dpapi'
$dest = Join-Path $PSScriptRoot 'build\手机版'
$temp = Join-Path $dest ('.apk-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $keys,$temp -Force | Out-Null
function Invoke-AndroidStep([string]$Label,[string]$Command,[string[]]$Arguments) {
    $log = Join-Path $temp "$Label.log"
    & $Command @Arguments *> $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern '^(SCRIPT ERROR|ERROR|FATAL):' -Quiet)) {
        throw "Failed $Label. See $log"
    }
    Write-Host "OK $Label"
}
try {
    Invoke-AndroidStep 'import' $Godot @('--headless','--path',$PSScriptRoot,'--import')
    Invoke-AndroidStep 'export' $Godot @('--headless','--path',$PSScriptRoot,'--export-release','Android',"$temp\unsigned.apk")
    $exported = "$temp\unsigned.apk"
    if ($ProgressBridge) {
        $helper = Join-Path $PSScriptRoot 'tools\android_progress\package_progress.py'
        $python = (Get-Command python.exe -CommandType Application | Select-Object -First 1).Source
        Invoke-AndroidStep 'progress' $python @('-I',$helper,'--sdk',$Sdk,'--jdk',$Jdk,'--tools',$tools,'--source',$exported,'--output',"$temp\progress.apk")
        $exported = "$temp\progress.apk"
    }
    Invoke-AndroidStep 'align' "$tools\zipalign.exe" @('-P','16','4',$exported,"$temp\aligned.apk")
    # Keep the signing identity outside the project, protected by the current Windows account.
    if (!(Test-Path -LiteralPath $passFile) -and !(Test-Path -LiteralPath $store)) {
        $secret = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
        ConvertTo-SecureString $secret -AsPlainText -Force | ConvertFrom-SecureString | Out-File -LiteralPath $passFile -NoClobber
        $env:MAHOU_SIGNING_PASS = $secret
        Invoke-AndroidStep 'key' "$Jdk\bin\keytool.exe" @('-genkeypair','-keystore',$store,'-storetype','PKCS12','-alias','factory','-storepass:env','MAHOU_SIGNING_PASS','-keyalg','RSA','-keysize','3072','-validity','12000','-dname','CN=Mahou Escape')
    } else {
        $protected = Get-Content -LiteralPath $passFile | ConvertTo-SecureString
        $env:MAHOU_SIGNING_PASS = [Net.NetworkCredential]::new('', $protected).Password
    }
    $signer = "$tools\lib\apksigner.jar"
    Invoke-AndroidStep 'sign' "$Jdk\bin\java.exe" @('-jar',$signer,'sign','--ks',$store,'--ks-key-alias','factory','--ks-pass','env:MAHOU_SIGNING_PASS','--out',"$temp\signed.apk","$temp\aligned.apk")
    Invoke-AndroidStep 'verify' "$Jdk\bin\java.exe" @('-jar',$signer,'verify','--verbose',"$temp\signed.apk")
    Invoke-AndroidStep 'check-alignment' "$tools\zipalign.exe" @('-c','-P','16','4',"$temp\signed.apk")
    $fileName = if ($ProgressBridge) { '逃出地下工厂-进度联动.apk' } else { '逃出地下工厂.apk' }
    $apk = Join-Path $dest $fileName
    [IO.File]::Move("$temp\signed.apk",$apk,$true)
    Get-FileHash -LiteralPath $apk | Format-List
    Get-ChildItem -LiteralPath $temp -File | Remove-Item
    [IO.Directory]::Delete($temp)
} finally {
    Remove-Item Env:MAHOU_SIGNING_PASS -ErrorAction SilentlyContinue
}
