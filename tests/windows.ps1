$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../windows/Common.ps1"
foreach ($name in @('Install-RustServer.ps1','Manage-RustServer.ps1')) {
    $null = [scriptblock]::Create((Get-Content -LiteralPath "$PSScriptRoot/../$name" -Raw))
}
function Reject([scriptblock]$Check) {
    try { & $Check } catch { return }
    throw 'Expected rejection.'
}
$c = @{Identity='rustserver'; Hostname='São Paulo!'; GamePort=28015; QueryPort=28017;
    RconPort=28016; Seed=1337; WorldSize=3500; MaxPlayers=50; Branch='stable'}
$line = Get-LaunchLine $c 'C:\Test Path\log.txt'
Require ($line.Contains('"São Paulo!"') -and $line.Contains('"C:\Test Path\log.txt"') -and
    $line.Contains('"127.0.0.1"') -and -not $line.Contains('rcon.password')) 'Launch arguments'
foreach ($port in @('028015','+28015','65536',' 1024','0')) { Require (-not (ValidPort $port)) 'Invalid port allowed' }
foreach ($bad in @(@{QueryPort=28015},@{Identity='CON'},@{Identity='..'},@{Seed=2147483648},
    @{Hostname='A&B'},@{Hostname='A|B'},@{Hostname='A>B'},@{Hostname='A%B'},@{Hostname='A" B'})) {
    $copy = $c.Clone()
    foreach ($key in $bad.Keys) { $copy[$key] = $bad[$key] }
    Reject { Assert-Settings $copy }
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
New-Item -Type Directory -Path $tmp | Out-Null
try {
    $src = Join-Path $tmp 'identity'
    $dest = Join-Path $tmp 'backup'
    New-Item -Type Directory -Path "$src/cfg" | Out-Null
    Set-Content -LiteralPath "$src/cfg/users.cfg" -Value 'test'
    Reject { Expand-Steam "$src/cfg/users.cfg" "$tmp/steamcmd.exe" }
    Save-Snapshot $src $dest
    Require (Test-Path -LiteralPath "$dest/data/cfg/users.cfg") 'Missing data.'
    Reject { Save-Snapshot $src $dest }
    Set-Content -LiteralPath "$dest/data/cfg/users.cfg" -Value 'different'
    Require ((Get-SnapshotManifest "$dest/data").cfg.'users.cfg' -ne (Get-SnapshotManifest $src).cfg.'users.cfg') 'Hash mismatch missed'
} finally { Remove-Item -LiteralPath $tmp -Force -Recurse }
Write-Host 'Windows portable regression checks passed.'
