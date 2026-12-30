param([string]$Executable = "$PSScriptRoot\PrivacyWatch.exe")
$ErrorActionPreference = 'Stop'
$file = Get-Item -LiteralPath $Executable
if ($file.VersionInfo.FileVersion -ne '1.5.0.150') { throw 'Unexpected build number' }
$process = Start-Process -FilePath $file.FullName -ArgumentList '--smoke-test' -PassThru
if (-not $process.WaitForExit(60000)) { throw 'UI smoke test timed out' }
if ($process.ExitCode -ne 0) { throw "UI test failed ($($process.ExitCode))" }
Write-Output 'PASS: Windows dashboard layout and navigation smoke test'
