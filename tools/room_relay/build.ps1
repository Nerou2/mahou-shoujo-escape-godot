$ErrorActionPreference='Stop'
$output = Join-Path $PSScriptRoot "../../build"
[IO.Directory]::CreateDirectory($output) | Out-Null
$compiler="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if(!(Test-Path -LiteralPath $compiler)){$compiler="$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"}
& $compiler /nologo /target:winexe /optimize+ /platform:anycpu /codepage:65001 /r:System.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:System.Core.dll "/out:$output\房间中转.exe" "$PSScriptRoot\RoomRelay.cs" "$PSScriptRoot\RoomForm.cs"
if($LASTEXITCODE){throw "Room relay compilation failed"}
