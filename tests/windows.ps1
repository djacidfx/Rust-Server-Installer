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
$c = @{BackupBeforeStart=$false; Identity='rustserver'; Hostname='São Paulo!'; GamePort=28015; QueryPort=28017;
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

# Simulate Windows process and socket APIs without launching a game.
& {
    . "$PSScriptRoot/../windows/Lifecycle.ps1"
    $exe = 'example.exe'
    $gameDir = 'example'
    $logFile = 'server.log'
    $fake = [pscustomobject]@{Id=42; HasExited=$false; ExitCode=0; Clean=$true}
    $fake | Add-Member ScriptMethod WaitForExit { param($timeout) return $this.Clean }
    function Get-CimInstance { param($Filter) }
    function Start-Sleep { param($Seconds) }
    function Start-Process {
        param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru)
        Require ($ArgumentList -notmatch 'password') 'Secret on command line.'
        return $fake
    }
    function Get-NetTCPConnection {
        param($State)
        [pscustomobject]@{LocalAddress=$address; LocalPort=28016; OwningProcess=42}
    }
    function Get-NetUDPEndpoint {
        foreach ($port in @(28015,28017)) {
            [pscustomobject]@{LocalPort=$port; OwningProcess=42}
        }
    }
    $address = '127.0.0.1'
    Start-Game
    $InstallRoot = 'mock'
    $identityDir = 'mock'
    function New-IdentityBackup { param($Root,$Source) throw 'Storage full' }
    $c.BackupBeforeStart = $true
    Reject { Start-Game }
    $c.BackupBeforeStart = $false
    $address = '0.0.0.0'
    Reject { Start-Game }
    $fake.HasExited = $true
    Reject { Start-Game }
    function Get-ServerProcess { return $fake }
    Stop-Game
    $fake.Clean = $false
    Reject { Stop-Game }
    $fake.Clean = $true
    $fake.ExitCode = 2
    Reject { Stop-Game }
    Reject { Start-Game }
}
Write-Host 'Simulated Windows lifecycle checks passed.'

& {
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing file.' }
    function Get-ServerProcess {}
    function Read-Host { param($Prompt) return $answer }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    $live = Join-Path $tmp 'server'
    $name = '20200101-000000-000'
    try {
        New-Item -Type Directory -Path "$live/cfg" | Out-Null
        $value = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
        Set-Content -LiteralPath "$live/cfg/server.cfg" -Value ('rcon.password "' + $value + '"') -Encoding ASCII
        Set-Content -LiteralPath "$live/map.sav" -Value 'old'
        Save-Snapshot $live "$tmp/$name"
        Set-Content -LiteralPath "$live/map.sav" -Value 'new'
        $answer = 'yes'
        Reject { Restore-Snapshot $live $tmp $name 'server' }
        Require ((Get-Content "$live/map.sav") -eq 'new') 'Cancelled restore changed data.'
        $answer = 'RESTORE server'
        Restore-Snapshot $live $tmp $name 'server'
        Require ((Get-Content "$live/map.sav") -eq 'old') 'Restore failed.'
        Set-Content -LiteralPath "$tmp/$name/data/map.sav" -Value 'corrupt'
        Reject { Restore-Snapshot $live $tmp $name 'server' }
        Reject { Restore-Snapshot $live $tmp '..' 'server' }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
}
Write-Host 'Local snapshot recovery tests passed with mocked Windows ACL and process checks.'

& {
    . "$PSScriptRoot/../windows/Update.ps1"
    function Get-ServerProcess {}
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing private file.' }
    function Read-Host { param($Prompt) return $answer }
    function Install-Game($Root,$Stage,$Config) {
        if ($offline) { throw 'Offline' }
        Set-Content -LiteralPath "$Stage/RustDedicated.exe" -Value 'new'
    }
    $root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    $live = Join-Path $root 'game'
    $save = "$live/server/rustserver/world.sav"
    try {
        New-Item -Type Directory -Path "$live/server/rustserver" | Out-Null
        Set-Content -LiteralPath $save -Value 'before'
        Set-Content -LiteralPath "$live/RustDedicated.exe" -Value 'old'
        $answer = 'yes'
        $offline = $false
        Reject { Switch-Game $root $c UPDATE }
        $answer = 'UPDATE rustserver'
        $offline = $true
        Reject { Switch-Game $root $c UPDATE }
        Require ((Get-Content "$live/RustDedicated.exe") -eq 'old') 'Failed download changed live version.'
        $offline = $false
        Switch-Game $root $c UPDATE
        Require ((Get-Content "$live/RustDedicated.exe") -eq 'new') 'Version unchanged.'
        Require ((Get-Content $save) -eq 'before') 'Lost save.'
        Set-Content -LiteralPath $save -Value 'after'
        $answer = 'ROLLBACK rustserver'
        Switch-Game $root $c ROLLBACK
        Require ((Get-Content "$live/RustDedicated.exe") -eq 'old') 'Wrong rollback version.'
        Require ((Get-Content $save) -eq 'before') 'Wrong rollback save.'
        Set-Content -LiteralPath "$root/previous/game/RustDedicated.exe" -Value 'damaged'
        Reject { Switch-Game $root $c ROLLBACK }
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Simulated Windows update and rollback checks passed.'

& {
    . "$PSScriptRoot/../windows/Prerequisites.ps1"
    function Test-Runtime { return $installed }
    function AskYes { param($Message) return $false }
    $installed = $true
    Install-Runtime
    $installed = $false
    Reject { Install-Runtime }
    Reject { Assert-RuntimeInstaller "$PSScriptRoot/windows.ps1" }
}
Write-Host 'Simulated runtime detection, refusal and corrupt package checks passed.'

& {
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing file.' }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    try {
        New-Item -Type Directory -Path "$tmp/cfg" | Out-Null
        Add-ServerAdmin "$tmp/cfg" 'ownerid' '76561198000000001'
        Add-ServerAdmin "$tmp/cfg" 'moderatorid' '76561198000000002'
        Add-ServerAdmin "$tmp/cfg" 'moderatorid' '76561198000000002'
        Reject { Add-ServerAdmin "$tmp/cfg" 'ownerid' '76561198000000002' }
        Reject { Add-ServerAdmin "$tmp/cfg" 'ownerid' 'invalid' }
        Require (@(Get-Content "$tmp/cfg/users.cfg").Count -eq 2) 'Admin records lost or duplicated.'
        New-IdentityBackup $tmp "$tmp/cfg"
        Require (@(Get-ChildItem "$tmp/backups").Count -eq 1) 'Automatic snapshot missing.'
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
}
Write-Host 'Admin and backup checks passed.'
