param(
    [Parameter(Mandatory)][string]$TestersFile,
    [int]$Port = 8787
)
$ErrorActionPreference = 'Stop'
$env:TRUECALLER_ANDROID_CLIENT_ID = 'nauc76ghljvkg3izp1kv6jry8p5m1h6laiyyac71u0a'
$env:DAILY_ATTENDANCE_TESTERS_FILE = (Resolve-Path -LiteralPath $TestersFile).Path
$env:DAILY_ATTENDANCE_PILOT_PORT = "$Port"
& node (Join-Path $PSScriptRoot 'server.mjs')
exit $LASTEXITCODE
