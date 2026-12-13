# Run the embedded PowerShell guards without executing the batch installer.
$ErrorActionPreference = 'Stop'
$batch = Get-Content -LiteralPath "$PSScriptRoot/../Setup.bat" -Raw
if ($batch -match 'ChangeThisPlease|\+rcon\.password|dropbox\.com|Oxide\.Ext\.RustEdit|>users\.cfg') {
    throw 'Unsafe legacy default reintroduced.'
}
if ([regex]::Matches($batch,'\+rcon\.ip 127\.0\.0\.1').Count -ne 2) { throw 'Missing local binding.' }
if ([regex]::Matches($batch,'(?m)^\s*echo goto start\s*$').Count) { throw 'Unbounded restart.' }
$guards = [regex]::Matches($batch,'(?m)^powershell.exe -NoProfile -NonInteractive -Command "([^"]+)"')
if ($guards.Count -ne 2) { throw 'Expected two input guards.' }
function Check-Guard([int]$Index,[int]$Expected) {
    $program = (Get-Process -Id $PID).Path
    & $program -NoProfile -NonInteractive -Command $guards[$Index].Groups[1].Value
    if ($LASTEXITCODE -ne $Expected) { throw "Unexpected result from guard $Index" }
}
foreach ($url in @('','http://maps.example/world.map','https://example.org/world.map?token=x',
                   'https://example.org/../world.map','https://example.org/a&b.map')) {
    $env:levelurl = $url
    Check-Guard 0 1
}
$env:levelurl = 'https://maps.example.org/world-1.map'
Check-Guard 0 0
$env:forceinstall = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$env:identity = 'rustserver'
try {
    $dir = Join-Path $env:forceinstall 'server/rustserver/cfg'
    New-Item -Type Directory -Path $dir | Out-Null
    $env:steamid = 'invalid'
    Check-Guard 1 1
    $env:steamid = '76561198000000001'
    Check-Guard 1 0
    $env:steamid = '76561198000000002'
    Check-Guard 1 0
    if ((Get-Content -LiteralPath "$dir/users.cfg" -Raw).Trim() -ne 'ownerid 76561198000000001') {
        throw 'Existing owner changed.'
    }
} finally { Remove-Item -LiteralPath $env:forceinstall -Recurse -Force }
Write-Host 'Legacy static and embedded PowerShell tests passed.'
