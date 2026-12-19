param([int]$Port=39890,[switch]$BurstOnly)
$ErrorActionPreference='Stop'
$path=Join-Path ([IO.Path]::GetTempPath()) (([Guid]::NewGuid().ToString('N'))+'.tmp')
$proc=Start-Process -FilePath "$PSScriptRoot\..\..\build\房间中转.exe" -WindowStyle Hidden -PassThru -ArgumentList "--local-test $port $([char]34)$path$([char]34)"
try {
 for($i=0;$i -lt 50 -and !(Test-Path -LiteralPath $path) -and !$proc.HasExited;$i++){Start-Sleep -Milliseconds 100}
 if(!(Test-Path -LiteralPath $path)){throw 'Bridge did not start'}
 $listener=Get-NetTCPConnection -LocalPort $port -State Listen -OwningProcess $proc.Id
 if($listener.LocalAddress -ne '127.0.0.1'){throw 'Unexpected non-loopback binding'}
 Write-Output 'PASS only loopback bound'
 $extra=if ($BurstOnly){"--burst"}else{"--all"}
 py -3 -X utf8 -u "$PSScriptRoot\relay-test.py" $Port $path $extra
 if($LASTEXITCODE){throw 'Bridge test failure'}
} finally {
 if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path}
 if(!$proc.WaitForExit(2700)){throw 'Test shutdown timeout'}
}
