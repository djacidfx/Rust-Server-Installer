# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../windows/Common.ps1"
. "$PSScriptRoot/../windows/Frameworks.ps1"
. "$PSScriptRoot/../windows/Plugins.ps1"
foreach ($name in @('Install-RustServer.ps1','Manage-RustServer.ps1')) {
    $null = [scriptblock]::Create((Get-Content -LiteralPath "$PSScriptRoot/../$name" -Raw))
}
function Reject([scriptblock]$Check) {
    try { & $Check } catch { return }
    throw 'Expected rejection.'
}
$c = @{Bind='127.0.0.1'; Description='Welcome'; BackupBeforeStart=$false; Identity='rustserver'; Hostname=('S' + [char]0xe3 + 'o Paulo!'); GamePort=28015; QueryPort=28017;
    RconPort=28016; Seed=1337; WorldSize=3500; MaxPlayers=50; Branch='stable'}
$line = Get-LaunchLine $c 'C:\Test Path\log.txt'
Require ($line.Contains('"' + $c.Hostname + '"') -and $line.Contains('"C:\Test Path\log.txt"') -and
    $line.Contains('"127.0.0.1"') -and -not $line.Contains('rcon.password')) 'Launch arguments'
foreach ($keep in @(1,2,-1,1000,'all')) { $copy = $c.Clone(); $copy.BackupKeep = $keep; Reject { Assert-Settings $copy } }
foreach ($keep in @(0,3,999)) { $copy = $c.Clone(); $copy.BackupKeep = $keep; Assert-Settings $copy }
foreach ($port in @('028015','+28015','65536',' 1024','0')) { Require (-not (ValidPort $port)) 'Invalid port allowed' }
foreach ($bad in @(@{QueryPort=28015},@{Identity='CON'},@{Identity='..'},@{Seed=2147483648},
    @{Hostname='A&B'},@{Hostname='A|B'},@{Hostname='A>B'},@{Hostname='A%B'},@{Hostname='A" B'})) {
    $copy = $c.Clone()
    foreach ($key in $bad.Keys) { $copy[$key] = $bad[$key] }
    Reject { Assert-Settings $copy }
}
$tmp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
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
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing file.' }
    $root = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    $InstallRoot = $root
    $identityDir = Join-Path $root 'identity'
    $exe = 'example.exe'
    $gameDir = 'example'
    $logFile = Join-Path $root 'server.log'
    $world = Join-Path $identityDir 'proceduralmap.3500.1337.291.sav'
    $marker = Get-SessionMarker $root
    $fake = [pscustomobject]@{Id=42; Handle=1; HasExited=$false; ExitCode=0; Clean=$true; OnExit={}; ExitTime=[datetime]::Now.AddSeconds(2)}
    $fake | Add-Member ScriptMethod WaitForExit { param($timeout) & $this.OnExit; return $this.Clean }
    function Write-World([string]$Path,[int]$Offset=1) {
        Set-Content -LiteralPath $Path -Value 'world'
        (Get-Item -LiteralPath $Path).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds($Offset)
    }
    $goodSave = { Add-Content -LiteralPath $logFile -Value 'Saving complete'; Write-World $world }
    function Get-CimInstance { param($Filter) }
    function Start-Sleep { param($Seconds) }
    function Read-Host { param($Prompt) return $answer }
    function Start-ServerWindow { param($Line) Require ($Line -notmatch 'password') 'Secret on command line.' }
    function Wait-ServerProcess { return $fake }
    function Get-NetTCPConnection {
        param($State)
        [pscustomobject]@{LocalAddress=$address; LocalPort=28016; OwningProcess=42}
    }
    function Get-NetUDPEndpoint {
        foreach ($port in @(28015,28017)) {
            [pscustomobject]@{LocalPort=$port; OwningProcess=42}
        }
    }
    try {
        New-Item -ItemType Directory -Path $identityDir | Out-Null
        Set-Content -LiteralPath $logFile -Value 'Saving complete'
        $answer = ''
        $address = '127.0.0.1'
        Start-Game
        Require (Test-Path -LiteralPath $marker) 'Start did not record the session.'
        Reject { Start-Game }
        $answer = 'START rustserver'
        Start-Game
        $identityDir2 = $identityDir
        & {
            function New-IdentityBackup { param($Root,$Source) throw 'Storage full' }
            $c.BackupBeforeStart = $true
            Reject { Start-Game }
            $c.BackupBeforeStart = $false
        }
        $address = '0.0.0.0'
        Reject { Start-Game }
        $fake.HasExited = $true
        Reject { Start-Game }
        $fake.HasExited = $false

        # A cancelled start after an unverified run leaves every backup alone.
        & {
            $made = [Collections.Generic.List[string]]::new()
            function New-IdentityBackup { param($Root,$Source) $made.Add('backup') }
            $c.BackupBeforeStart = $true
            $answer = 'no'
            Reject { Start-Game 3>$null }
            Require ($made.Count -eq 0) 'Backed up before the start was approved.'
            $c.BackupBeforeStart = $false
        }

        function Get-ServerProcess { return $fake }
        # A clean exit code alone proves nothing, and neither do records from before the request.
        Write-World $world -3600
        Reject { Stop-Game }
        $fake.OnExit = { Write-World $world }
        Reject { Stop-Game }
        $fake.OnExit = { Add-Content -LiteralPath $logFile -Value 'Saving complete' }
        Write-World $world -3600
        Reject { Stop-Game }
        $fake.OnExit = { Add-Content -LiteralPath $logFile -Value 'Saving complete'
            Write-World (Join-Path $identityDir 'proceduralmap.3500.9999.291.sav') }
        Write-World $world -3600
        Reject { Stop-Game }
        $fake.OnExit = { Set-Content -LiteralPath $logFile -Value '' ; Write-World $world }
        Reject { Stop-Game }
        # A save long before the exit, for example an early autosave, is not enough.
        $fake.OnExit = $goodSave
        $fake.ExitTime = [datetime]::Now.AddSeconds(120)
        Reject { Stop-Game }
        $fake.ExitTime = [datetime]::Now.AddSeconds(2)
        $fake.Clean = $false
        Reject { Stop-Game }
        $fake.Clean = $true
        $fake.ExitCode = 2
        Reject { Stop-Game }
        # Rust's quit reports -1. That is accepted only with a proven save.
        $fake.ExitCode = -1
        $fake.OnExit = {}
        Write-World $world -3600
        Reject { Stop-Game }
        $fake.OnExit = $goodSave
        Stop-Game
        Require (-not (Test-Path -LiteralPath $marker)) 'Verified quit kept the marker.'
        Set-Content -LiteralPath $marker -Value 'running'
        $fake.ExitCode = 0
        Require (Test-Path -LiteralPath $marker) 'Failed stops must keep the marker.'
        Reject { Assert-CleanStop $root }
        Stop-Game
        Require (-not (Test-Path -LiteralPath $marker)) 'Verified stop kept the marker.'
        Stop-Game
        Assert-CleanStop $root

        # Console path: quit is sent only after the save is proven.
        $sent = [Collections.Generic.List[string]]::new()
        $respond = $false
        function Send-ServerCommand($Process,$Command) {
            $sent.Add($Command)
            if ($respond -and $Command -eq 'server.save') { & $goodSave }
        }
        $fake.OnExit = {}
        Write-World $world -3600
        Reject { Stop-Game -UseConsole }
        Require (($sent -join ',') -ceq 'server.save') 'Quit sent without a confirmed save.'
        $sent.Clear()
        $respond = $true
        Stop-Game -UseConsole
        Require (($sent -join ',') -ceq 'server.save,quit') 'Wrong console sequence.'
        Require (-not (Test-Path -LiteralPath $marker)) 'Console stop kept the marker.'

        # Stopped after an unverified run: destructive work waits for the operator.
        Set-Content -LiteralPath $marker -Value 'crash'
        function Get-ServerProcess {}
        $answer = 'yes'
        Reject { Confirm-Save $root 'rustserver' }
        Require (Test-Path -LiteralPath $marker) 'Cancelled confirmation cleared the marker.'
        $answer = 'CONFIRM SAVE rustserver'
        Confirm-Save $root 'rustserver'
        Require (-not (Test-Path -LiteralPath $marker)) 'Confirmation ignored.'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Simulated Windows lifecycle checks passed.'

& {
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing file.' }
    function Get-ServerProcess {}
    function Read-Host { param($Prompt) return $answer }
    $tmp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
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
    $root = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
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
        Set-Content -LiteralPath (Get-SessionMarker $root) -Value 'crash'
        Reject { Switch-Game $root $c UPDATE }
        Require ((Get-Content "$live/RustDedicated.exe") -eq 'old') 'Updated after an unverified stop.'
        Remove-Item -LiteralPath (Get-SessionMarker $root)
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
    $tmp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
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

& {
    . "$PSScriptRoot/../windows/Update.ps1"
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing file.' }
    function Invoke-Steam([string]$Program,[string[]]$Arguments,[string]$Log) {
        Require ($Arguments[1] -eq $target -and $Arguments[5] -eq '258550') 'Invalid Steam arguments.'
        Require (($Arguments -contains '-beta') -eq ($c.Branch -eq 'staging')) 'Branch mismatch.'
        Set-Content -LiteralPath $Log -Value $message
        Set-Content -LiteralPath "$target/RustDedicated.exe" -Value $header -Encoding ASCII
        return $result
    }
    $tmp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    $target = Join-Path $tmp 'test path'
    try {
        New-Item -Type Directory -Path "$tmp/steamcmd",$target | Out-Null
        New-Item -Type File -Path "$tmp/steamcmd/steamcmd.exe" | Out-Null
        $result = 1
        $message = 'Failed'
        $header = 'invalid'
        Reject { Install-Game $tmp $target $c }
        $result = 0
        Reject { Install-Game $tmp $target $c }
        $message = "Success! App '258550' fully installed."
        Reject { Install-Game $tmp $target $c }
        $header = 'MZ'
        Install-Game $tmp $target $c
        # One retry after exit code 7, never more.
        $script:codes = @()
        function Invoke-Steam([string]$Program,[string[]]$Arguments,[string]$Log) {
            Require ($Arguments[1] -eq $target -and $Arguments[5] -eq '258550') 'Invalid Steam arguments.'
            Require (($Arguments -contains '-beta') -eq ($c.Branch -eq 'staging')) 'Branch mismatch.'
            Set-Content -LiteralPath $Log -Value $message
            $script:calls++
            return $script:codes[$script:calls - 1]
        }
        $script:calls = 0; $script:codes = @(7,0)
        Install-Game $tmp $target $c
        Require ($script:calls -eq 2) 'First-run retry missing.'
        $script:calls = 0; $script:codes = @(7,7)
        Reject { Install-Game $tmp $target $c }
        Require ($script:calls -eq 2) 'Retried more than once.'
        $script:calls = 0; $script:codes = @(5)
        Reject { Install-Game $tmp $target $c }
        Require ($script:calls -eq 1) 'Retried an unrelated failure.'
        $script:calls = 0; $script:codes = @(0,0)
        $c.Branch = 'staging'
        Install-Game $tmp $target $c
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
}
Write-Host 'Simulated SteamCMD stable, staging, failure and executable checks passed.'

& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    $calls = [Collections.Generic.List[string]]::new()
    function Test-UiHold { $false }
    function Read-Host { param($Prompt) $responses.Dequeue() }
    function Open-StudioPage { param([switch]$Website) $calls.Add($(if ($Website) { $StudioSite } else { $SupportSite })) }
    $responses = [Collections.Queue]::new()
    $support = 1 + @(Get-MenuItems | ForEach-Object Name).IndexOf('Support WildCat Studio')
    foreach ($entry in @('','3','1','2',"$support",'')) { $responses.Enqueue($entry) }
    Show-Support $false $true
    Show-Support $true $false
    Require ($responses.Count -eq 6) 'Prompt shown without successful interactive setup.'
    Show-Support $true $true
    Show-Support $true $true
    Require ($calls.Count -eq 0) 'Default skip opened a page.'
    Show-Support $true $true
    Show-Support $true $true
    Show-Management 'Example' 'unused'
    Require (($calls -join ',') -ceq 'https://wildcatstudio.us/support/,https://wildcatstudio.us/,https://wildcatstudio.us/support/') 'Wrong destination.'
    # At the end of redirected input Read-Host returns nothing at all; the menu must just leave.
    function Read-Host { param($Prompt) }
    Show-Management 'Example' 'unused'
    # One cast of an empty result is still null, so prompts that call a method must quote it.
    $repo = Split-Path $PSScriptRoot
    $unsafe = @(Get-ChildItem -Path "$repo/*.ps1","$repo/windows/*.ps1" | Select-String -Pattern '(?<!\$)\(Read-Host\b.*\)\.(Trim|To[A-Z])')
    Require (-not $unsafe.Count) "A prompt fails when input ends: $($unsafe -join '; ')"
    Require ("$(Read-Host 'x')".Trim() -ceq '') 'Ended input is not an empty answer.'
}
& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    function Start-Process { param($FilePath,$ErrorAction) throw 'Browser unavailable' }
    $fallback = Open-StudioPage 6>&1 | Out-String
    Require ($fallback.Contains('https://wildcatstudio.us/support/')) 'Browser fallback missing.'
}
& {
    . "$PSScriptRoot/../windows/Maintenance.ps1"
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing path.' }
    function Get-ServerProcess {}
    function Read-Host { param($Prompt) return $answer }
    $root = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    $live = Join-Path $root 'game/server/rustserver'
    try {
        New-Item -ItemType Directory -Path "$live/cfg" | Out-Null
        $map = "$live/proceduralmap.3500.1337.291.sav"
        $bp = "$live/player.blueprints.20.db"
        $other = "$live/player.states.291.db"
        foreach ($path in @($map,$bp,$other)) { Set-Content -LiteralPath $path -Value 'keep' }
        $answer = 'yes'
        Reject { Reset-World $c $live $root 'map' }
        Require (Test-Path -LiteralPath $map) 'Cancelled wipe changed saves.'
        $answer = 'WIPE map rustserver'
        Set-Content -LiteralPath (Get-SessionMarker $root) -Value 'crash'
        Reject { Reset-World $c $live $root 'map' }
        Require (Test-Path -LiteralPath $map) 'Wiped after an unverified stop.'
        Remove-Item -LiteralPath (Get-SessionMarker $root)
        $answer = 'WIPE map rustserver'
        Reset-World $c $live $root 'map'
        Require (-not (Test-Path -LiteralPath $map)) 'Map remained.'
        Require (Test-Path -LiteralPath $bp) 'Blueprints lost.'
        $answer = 'WIPE blueprints rustserver'
        Reset-World $c $live $root 'blueprints'
        Require (-not (Test-Path -LiteralPath $bp)) 'Blueprint wipe failed.'
        Require (Test-Path -LiteralPath $other) 'Unrelated data lost.'
    } finally { Remove-Item -LiteralPath $root -Force -Recurse }
}
Write-Host 'Support, menu and targeted wipe tests passed.'

& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    . "$PSScriptRoot/../windows/Common.ps1"
    $source = Get-Content -Raw -LiteralPath "$PSScriptRoot/../Manage-RustServer.ps1"
    $actions = [regex]::Match($source,"ValidateSet\(([^)]*)\)").Groups[1].Value -split ',' | ForEach-Object { $_.Trim("'") }
    $names = @(Get-MenuItems | ForEach-Object Name)
    Require (@($names | Sort-Object -Unique).Count -eq $names.Count) 'Duplicate menu entry.'
    foreach ($name in $names) {
        if ($name -notin @('Help','Open Administrator Handbook','Support WildCat Studio')) { Require ($name -cin $actions) "Menu entry without an action: $name" }
    }
    # Every manager action is reachable except the ones the scheduler and the menu itself use.
    foreach ($action in $actions) { if ($action -notin @('menu','due','dashboard','watch','observe','diagnose','edit','maps','seeds')) { Require ($action -cin $names) "Action missing from menu: $action" } }

    # Plain mode has no art, rules, colour codes or flavour text, and keeps the text tags.
    $env:WILDCAT_PLAIN = '1'
    try {
        $text = & { Show-Banner; Show-Screen 'WORLD WIPE' -Danger; Show-Quip; Write-Danger 'careful'; Write-Good 'done' } 6>&1 | Out-String
    } finally { $env:WILDCAT_PLAIN = '' }
    Require (($text -replace "`r",'').Trim() -ceq "== WORLD WIPE ==`n[DANGER] careful`n[ OK ] done") 'Unexpected plain output.'
    foreach ($file in @('windows/Theme.ps1','windows/Interface.ps1','windows/Instances.ps1','windows/Plugins.ps1','windows/Doctor.ps1','windows/Lifecycle.ps1','Install-RustServer.ps1','Manage-RustServer.ps1')) {
        Require (-not ([IO.File]::ReadAllText("$PSScriptRoot/../$file") -cmatch '[^\x00-\x7F]')) "$file must stay ASCII for Windows PowerShell 5.1."
    }

    . "$PSScriptRoot/../windows/Update.ps1"
    $folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    try {
        New-Item -ItemType Directory -Path $folder | Out-Null
        Require ((Get-WaitStatus ([timespan]::FromSeconds(65))) -cmatch '\A1 min 05 s elapsed\.') 'Wrong wait status.'
        Set-Content -LiteralPath "$folder/steam.ps1" -Value "'first line'; 'last line'; exit 7"
        $code = Invoke-Steam "$folder/steam.ps1" @() "$folder/install.log"
        Require ($code -eq 7) 'Exit code lost.'
        # The stub's exit 7 was expected. Clear it so it is not taken for the exit status of this script.
        $global:LASTEXITCODE = 0
        $log = @(Get-Content -LiteralPath "$folder/install.log")
        Require ($log.Count -eq 2 -and $log[1] -ceq 'last line') 'Download log changed.'
    } finally { Remove-Item -LiteralPath $folder -Recurse -Force }

    # Every dashboard value comes from the installation; missing ones say unknown.
    function Get-ServerProcess {}
    function Get-InstalledFramework { param($Game) throw 'not installed' }
    $root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    try {
        New-Item -ItemType Directory -Path "$root/backups/20260102-030405-006","$root/game/steamapps" | Out-Null
        New-Item -ItemType Directory -Path "$root/backups/not-a-backup" | Out-Null
        Set-Content -LiteralPath "$root/game/steamapps/appmanifest_258550.acf" -Value '"buildid"   "123456"'
        $config = [pscustomobject]@{Hostname='Test';Identity='rustserver';Seed=1;WorldSize=3000;MapUrl='';Branch='stable';GamePort=28015;QueryPort=28017;Bind='127.0.0.1'}
        $shown = Show-Dashboard $config $root 6>&1 | Out-String
        foreach ($expected in 'stopped','123456 (stable)','2026-01-02 03:04','procedural, seed 1, size 3000','unknown','off') {
            Require ($shown.Contains($expected)) "Dashboard lacks $expected"
        }
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Terminal interface tests passed.'
& {
    . "$PSScriptRoot/../windows/Common.ps1"
    . "$PSScriptRoot/../windows/Interface.ps1"
    . "$PSScriptRoot/../windows/Maintenance.ps1"
    . "$PSScriptRoot/../windows/Update.ps1"
    . "$PSScriptRoot/../windows/Lifecycle.ps1"
    $root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    $previousData = $env:LOCALAPPDATA
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        $env:LOCALAPPDATA = $root

        # Preferences: defaults, round trip, damaged file, unknown values.
        Require ((Get-UiPreference).mode -ceq 'auto' -and (Get-UiPreference).view -ceq 'beginner') 'Wrong defaults.'
        $preference = Get-UiPreference
        $preference.mode = 'classic'; $preference.arrows = 'on'
        Save-UiPreference $preference
        Require ((Get-UiPreference).mode -ceq 'classic' -and (Get-UiPreference).arrows -ceq 'on') 'Preference not kept.'
        Set-Content -LiteralPath (Get-UiPreferencePath) -Value '{"mode":"neon","view":"wide"}'
        Require ((Get-UiPreference).mode -ceq 'auto' -and (Get-UiPreference).view -ceq 'beginner') 'Invalid value accepted.'
        Set-Content -LiteralPath (Get-UiPreferencePath) -Value 'not json'
        Require ((Get-UiPreference).mode -ceq 'auto') 'Damaged file broke preferences.'

        # Modes: a redirected or plain request always wins; colour follows NO_COLOR.
        $previousTerm = $env:TERM
        $previousColour = $env:NO_COLOR
        $env:TERM = $null
        $env:NO_COLOR = $null
        & {
            function Test-UiRedirected { $false }
            function Test-UiCapable { $true }
            Require ((Get-UiMode) -ceq 'enhanced') 'Capable terminal not enhanced.'
            function Test-UiCapable { $false }
            Require ((Get-UiMode) -ceq 'classic') 'Incapable terminal not classic.'
            & {
                function Get-UiPreference { @{mode='enhanced'} }
                Require ((Get-UiMode) -ceq 'classic') 'Saved enhanced choice used on an incapable terminal.'
                function Test-UiCapable { $true }
                Require ((Get-UiMode) -ceq 'enhanced') 'Saved enhanced choice ignored.'
            }
            function Test-UiCapable { $true }
            # Capture what would reach the console; PowerShell 7 strips escapes from redirected streams.
            & {
                function Write-Host { param($Object,$ForegroundColor) "$Object|$ForegroundColor" }
                $env:NO_COLOR = '1'
                try { $text = Write-Ui 'word' 'danger' } finally { $env:NO_COLOR = $null }
                Require ($text -ceq 'word|') 'Colour despite NO_COLOR.'
                Require ((Write-Ui 'word' 'danger') -ceq "$([char]27)[38;2;224;82;82mword$([char]27)[0m|") 'Palette colour missing.'
                function Test-UiCapable { $false }
                Require ((Write-Ui 'word' 'danger') -ceq 'word|Red') 'Classic colour missing.'
            }
            $env:WILDCAT_PLAIN = '1'
            try { Require ((Get-UiMode) -ceq 'plain') 'Plain request ignored.' } finally { $env:WILDCAT_PLAIN = $null }
            function Get-UiWidth { 40 }
            Require (-not (& { Show-Banner; Show-Art 'cache' } 6>&1 | Out-String).Trim()) 'Art on a narrow window.'
        }
        $env:TERM = $previousTerm
        $env:NO_COLOR = $previousColour
        foreach ($name in 'cache','tower','bench','warning') {
            $art = @(Get-UiArt $name)
            Require ($art.Count -ge 1 -and $art.Count -le 6 -and -not @($art | Where-Object Length -GT 62).Count) "Art $name does not fit."
        }

        # Menu: numbers never move, the beginner view hides, search looks everywhere.
        $items = @(Get-MenuItems)
        $basic = @(Get-MenuSelection $items 'beginner' '')
        Require ($basic.Count -lt $items.Count -and @(Get-MenuSelection $items 'all' '').Count -eq $items.Count) 'Views are wrong.'
        Require ($items[@(Get-MenuSelection $items 'beginner' 'rollback')[0]].Name -ceq 'rollback') 'Search missed an advanced entry.'
        $shown = Show-Menu $items 80 $basic 6>&1 | Out-String
        Require ($shown -notmatch 'rollback' -and $shown -match '\[ 1\] start') 'Beginner view shows the wrong entries.'
        Require (-not @($shown -split "`n" | Where-Object { $_.TrimEnd().Length -gt 80 }).Count) 'Menu wider than 80 columns.'
        $visible = [int[]]@(0,4,9)
        Require ((Step-MenuKey $visible 0 '' 'UpArrow' 0).Position -eq 2) 'Up did not wrap.'
        Require ((Step-MenuKey $visible -1 '' 'UpArrow' 0).Position -eq 2 -and (Step-MenuKey $visible -1 '' 'DownArrow' 0).Position -eq 0) 'First arrow press is wrong.'
        Require ((Step-MenuKey $visible -1 '' 'Enter' 0).Choice -ceq '') 'Enter ran an entry nobody chose.'
        Require ((Step-MenuKey $visible 1 '' 'Enter' 0).Choice -ceq '5') 'Enter chose the wrong entry.'
        $typed = (Step-MenuKey $visible 0 '1' 'D2' '2').Typed
        Require ((Step-MenuKey $visible 0 $typed 'Enter' 0).Choice -ceq '12') 'Typed number lost.'
        Require ((Step-MenuKey $visible 0 '' 'Escape' 0).Choice -ceq '') 'Escape did not leave.'

        # Player counts come from the server reply, including Rust's large values.
        $reply = [Collections.Generic.List[byte]]::new()
        $reply.AddRange([byte[]](255,255,255,255,0x49,17))
        foreach ($text in 'Name','Map','rust','Rust') { $reply.AddRange([Text.Encoding]::ASCII.GetBytes($text)); $reply.Add(0) }
        $reply.AddRange([byte[]](0,0,7,50,0,100,119,0,1))
        $reply.AddRange([Text.Encoding]::ASCII.GetBytes('1'))
        $reply.Add(0)
        Require ((ConvertFrom-ServerInfo ([byte[]]$reply)) -ceq '7/50') 'Basic reply misread.'
        $reply.Add(0x20)
        $reply.AddRange([Text.Encoding]::ASCII.GetBytes('mp500,cp312,oxide'))
        $reply.Add(0)
        Require ((ConvertFrom-ServerInfo ([byte[]]$reply)) -ceq '312/500') 'Keyword counts ignored.'
        Require ($null -eq (ConvertFrom-ServerInfo ([byte[]](1,2,3)))) 'Nonsense accepted.'

        # Old copies: only set-aside folders, only after the exact phrase.
        $keep = 'previous','backups','game',([guid]::NewGuid().ToString()),'retained-notes'
        $copy = 'retained-' + [guid]::NewGuid().ToString()
        foreach ($name in @($keep) + $copy) {
            New-Item -ItemType Directory -Path "$root/$name" | Out-Null
            Set-Content -LiteralPath "$root/$name/file" -Value 'x'
        }
        function Get-ServerProcess {}
        function Assert-Private($Path) {}
        & { function Read-Host { param($Prompt) 'yes' }; Reject { Remove-OldVersionCopies $root 'rustserver' } }
        Require (Test-Path -LiteralPath "$root/$copy") 'Deleted without the phrase.'
        New-Item -ItemType Directory -Path "$root/$copy/emptied" | Out-Null
        Remove-Item -LiteralPath "$root/$copy/file"
        Rename-Item -LiteralPath "$root/previous" -NewName 'moved'
        & { function Read-Host { param($Prompt) 'DELETE COPIES rustserver' }; Reject { Remove-OldVersionCopies $root 'rustserver' 6>$null } }
        Require (Test-Path -LiteralPath "$root/$copy") 'Deleted without a rollback copy.'
        Rename-Item -LiteralPath "$root/moved" -NewName 'previous'
        & { function Read-Host { param($Prompt) 'DELETE COPIES rustserver' }; Remove-OldVersionCopies $root 'rustserver' 6>$null }
        Require (-not (Test-Path -LiteralPath "$root/$copy")) 'Copy not deleted.'
        foreach ($name in $keep) { Require (Test-Path -LiteralPath "$root/$name/file") "Cleanup removed $name." }

        # What a stopped update, a wipe and a restore leave behind is listed and removed too.
        $left = [ordered]@{}
        foreach ($pair in @(@('update','','candidate'),@('wipe','','previous'),@('restore','backups/','previous'))) {
            $left[$pair[0]] = "$root/$($pair[1])$([guid]::NewGuid())"
            New-Item -ItemType Directory -Path "$($left[$pair[0]])/$($pair[2])" -Force | Out-Null
        }
        Set-Content -LiteralPath "$root/restore-pending.json" -Value '{}'
        & { function Read-Host { param($Prompt) 'DELETE COPIES rustserver' }; Reject { Remove-OldVersionCopies $root 'rustserver' 6>$null } }
        foreach ($folder in $left.get_Values()) { Require (Test-Path -LiteralPath $folder) 'Deleted during an unfinished restore.' }
        Remove-Item -LiteralPath "$root/restore-pending.json"
        $said = & { function Read-Host { param($Prompt) 'DELETE COPIES rustserver' }; Remove-OldVersionCopies $root 'rustserver' 6>&1 3>&1 | Out-String -Width 4096 }
        foreach ($words in 'unfinished update','world from before a wipe','files from before a restore') { Require ($said.Contains($words)) "Cleanup did not name: $words" }
        foreach ($folder in $left.get_Values()) { Require (-not (Test-Path -LiteralPath $folder)) "Left behind: $folder" }
        foreach ($name in $keep) { Require (Test-Path -LiteralPath "$root/$name/file") "Cleanup removed $name." }

        # Logs keep the last few starts.
        $log = "$root/server.log"
        1..8 | ForEach-Object { Set-Content -LiteralPath $log -Value $_; Backup-ServerLog $log; Start-Sleep -Milliseconds 5 }
        Require (@(Get-ChildItem -LiteralPath $root -Filter 'server-*.log').Count -eq 5) 'Wrong number of kept logs.'
        Require ((Get-Content -LiteralPath $log) -ceq '8') 'Current log changed.'

        $held = Open-SetupLock $root
        try { Reject { Open-SetupLock $root } } finally { $held.Dispose() }

        # An unfinished setup can be resumed only while no world or settings exist.
        $pending = "$root/pending"
        New-Item -ItemType Directory -Path $pending | Out-Null
        Require ($null -eq (Get-PendingSetup $pending)) 'Resume offered for an empty folder.'
        $settings = [ordered]@{Bind='127.0.0.1'; Description='d'; InstallRoot=$pending; Identity='rustserver'; Hostname='h'; Seed=1
            WorldSize=3000; MaxPlayers=10; GamePort=28015; QueryPort=28017; RconPort=28016; Branch='stable'; BackupBeforeStart=$false}
        [ordered]@{InstallRoot=$pending; Settings=$settings; Owner=''} | ConvertTo-Json -Depth 4 |
            Set-Content -LiteralPath "$pending/reservation.json"
        Require ((Get-PendingSetup $pending).Config.Identity -ceq 'rustserver') 'Unfinished setup not found.'
        New-Item -ItemType Directory -Path "$pending/game/server" | Out-Null
        Require ($null -eq (Get-PendingSetup $pending)) 'Resume offered over existing world data.'
        Require ((Get-RecommendedSettings 8GB).WorldSize -ceq '3000' -and (Get-RecommendedSettings 16GB).MaxPlayers -ceq '50') 'Wrong recommendation.'
    } finally {
        $env:LOCALAPPDATA = $previousData
        if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
    }
}
Write-Host 'Preference, menu, reply, cleanup, log and resume tests passed.'

& {
    $dir = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $dir | Out-Null
    try {
        New-LocalConfig "$dir/a.cfg"
        New-LocalConfig "$dir/b.cfg"
        Reject { New-LocalConfig "$dir/a.cfg" }
        $first = Get-Content -LiteralPath "$dir/a.cfg" -Raw
        $second = Get-Content -LiteralPath "$dir/b.cfg" -Raw
        Require ($first -cne $second -and $first -cmatch '[a-f0-9]{64}') 'Credential uniqueness failed.'
        Require (-not (Test-Steam64 '76561190000000000')) 'Steam account range failed.'

        # A mistyped answer is asked again; Enter keeps the default; endless nonsense stops.
        & {
            $script:replies = [Collections.Generic.Queue[string]]::new([string[]]@('70000','abc','28025',''))
            function Read-Host { param($Prompt) $script:replies.Dequeue() }
            function Write-Warning($Message) {}
            Require ((Read-Answer 'Port' '28015' { param($v) ValidPort $v } 'Bad') -ceq '28025') 'A wrong value was not asked again.'
            Require ((Read-Answer 'Port' '28015' { param($v) ValidPort $v } 'Bad') -ceq '28015') 'Enter did not keep the default.'
            function Read-Host { param($Prompt) 'x' }
            Reject { Read-Answer 'Port' '28015' { param($v) ValidPort $v } 'Bad' }
        }

        # A failed SteamCMD download is tried three times and leaves no partial file.
        & {
            $script:tries = 0
            function Write-Warning($Message) {}
            function Invoke-WebRequest { param($Uri,$OutFile,[switch]$UseBasicParsing,$MaximumRedirection,$TimeoutSec)
                $script:tries++
                Set-Content -LiteralPath $OutFile -Value 'partial'
                if ($script:tries -lt $script:works) { throw 'network' }
            }
            $script:works = 3
            Get-SteamArchive "$dir/steam.zip" 0
            Require ($script:tries -eq 3 -and (Test-Path -LiteralPath "$dir/steam.zip")) 'Download was not retried.'
            Remove-Item -LiteralPath "$dir/steam.zip"
            $script:tries = 0; $script:works = 9
            Reject { Get-SteamArchive "$dir/steam.zip" 0 }
            Require ($script:tries -eq 3 -and -not (Test-Path -LiteralPath "$dir/steam.zip")) 'A failed download stayed.'
        }
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
}
Write-Host 'Credential generation and account range tests passed.'

& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing file' }
    $root = Join-Path $PSScriptRoot ('Test server ' + [guid]::NewGuid())
    $mgr = Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1'
    try {
        Install-Launchers $root $mgr
        Require ([IO.File]::ReadAllText((Join-Path $root 'StopServer.bat')).Contains('"%ps%" -NoProfile %policy% -File')) 'Launcher ignores the policy check.'
        $batch = @(Get-ChildItem -LiteralPath $root -Filter '*.bat')
        Require ($batch.Count -eq 9) 'Missing launchers'
        Require ([IO.File]::ReadAllText((Join-Path $root 'StopServer.bat')).Contains('set "PSModulePath="')) 'Inherited module path kept.'
        foreach ($file in $batch) {
            $text = [IO.File]::ReadAllText($file.FullName)
            Require ($text.Contains('"%~dp0management\Manage-RustServer.ps1"') -and
                $text.Contains('-InstallRoot "%~dp0."') -and $text -notmatch 'password|%\*|Bypass') 'Invalid launcher'
        }
        $start = Join-Path $root 'StartServer.bat'
        Remove-Item -LiteralPath $start
        Install-Launchers $root (Join-Path $root 'management/Manage-RustServer.ps1')
        Require ([IO.File]::ReadAllText($start).Contains(' start -InstallRoot')) 'Missing repaired start'
        if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
            Push-Location -LiteralPath $root
            try {
                Set-Content -LiteralPath 'management/Manage-RustServer.ps1' -Encoding ASCII -Value 'param($Action,$InstallRoot) if ($Action -ne "start" -or $args.Count -or [IO.Path]::GetFullPath($InstallRoot) -ne $PWD.Path) {exit 1}'
                & $env:ComSpec /d /c 'StartServer.bat ignored <nul'
                Require ($LASTEXITCODE -eq 0) 'Native start wrapper dispatch failed'
                [IO.File]::Copy($mgr,(Join-Path $root 'management/Manage-RustServer.ps1'),$true)
            } finally { Pop-Location }
        }
        [IO.File]::WriteAllText($start,'custom')
        Reject { Install-Launchers $root $mgr }
        Require ([IO.File]::ReadAllText($start) -eq 'custom') 'Unexpected overwrite'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Management launcher tests passed.'

& {
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing test path' }
    function Read-Host { param($Prompt) return $answer }
    $base = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    function New-Fixture([string]$Name,[string]$Identity,[int]$Port) {
        $root = Join-Path $base $Name
        New-Item -ItemType Directory -Path "$root/game/server/$Identity/cfg" | Out-Null
        New-LocalConfig "$root/game/server/$Identity/cfg/server.cfg"
        @{InstallRoot=$root; Identity=$Identity; Hostname=$Name; GamePort=$Port; RconPort=($Port+1); QueryPort=($Port+2)} |
            ConvertTo-Json | Set-Content -LiteralPath "$root/server-config.json"
        return $root
    }
    function Get-Tree([string]$Path) { Get-SnapshotManifest $Path | ConvertTo-Json -Depth 100 -Compress }
    try {
        New-Item -ItemType Directory -Path "$base/unrelated-app" | Out-Null
        Set-Content -LiteralPath "$base/unrelated-app/server-config.json" -Value '{"theme":"dark"}'
        $one = New-Fixture 'One' 'rustserver' 28015
        $two = New-Fixture 'Two' 'rustserver2' 28025
        $all = @(Get-Installations $base)
        Require ($all.Count -eq 2) 'Wrong inventory.'
        foreach ($odd in @('{}','[]','5','null','')) {
            Set-Content -LiteralPath "$base/unrelated-app/server-config.json" -Value $odd
            Require (@(Get-Installations $base).Count -eq 2) "Unrelated settings file broke the inventory: $odd"
        }
        $same = @{InstallRoot="$base/Copy"; Identity='rustserver'; GamePort=28015; RconPort=28016; QueryPort=28017}
        $live = @()
        function Get-CimInstance { param($ClassName,$Filter) foreach ($path in $live) { [pscustomobject]@{ExecutablePath=$path} } }
        Assert-StartIsolated $same $all 3>$null
        $live = @(Join-Path $one 'game\RustDedicated.exe')
        Reject { Assert-StartIsolated $same $all 3>$null }
        $next = Get-FreeDefaults $all
        Require ($next.Identity -ceq 'rustserver3' -and $next.GamePort -eq '28035') 'Wrong free defaults.'
        Require ((Get-FreeDefaults @()).GamePort -eq '28015') 'Wrong first default.'
        $new = @{InstallRoot="$base/Three"; Identity='third'; GamePort=28035; RconPort=28036; QueryPort=28037}
        Assert-Isolated $new $all
        foreach ($clash in @(@{Identity='RUSTSERVER'},@{GamePort=28027},@{QueryPort=28016},@{RconPort=28025})) {
            $copy = $new.Clone()
            foreach ($key in $clash.Keys) { $copy[$key] = $clash[$key] }
            Reject { Assert-Isolated $copy $all }
        }
        New-Item -ItemType Directory -Path "$base/Pending/steamcmd" | Out-Null
        @{InstallRoot="$base/Pending"; Identity='pending'; GamePort=28035; RconPort=28036; QueryPort=28037} |
            ConvertTo-Json | Set-Content -LiteralPath "$base/Pending/reservation.json"
        Reject { Assert-Isolated $new @(Get-Installations $base) }
        Set-Content -LiteralPath "$base/Pending/reservation.json" -Value '{'
        Reject { Get-Installations $base }
        Remove-Item -LiteralPath "$base/Pending" -Recurse -Force

        # Retention, export and import on one server leave the other untouched.
        $untouched = Get-Tree $two
        $backups = "$one/backups"
        foreach ($i in 1..6) {
            New-IdentityBackup $one "$one/game/server/rustserver"
            Start-Sleep -Milliseconds 5
        }
        $names = @(Get-ChildItem -LiteralPath $backups -Directory | Sort-Object Name | ForEach-Object Name)
        Require (Test-Path -LiteralPath "$backups/$($names[0])/settings.json") 'Settings not kept with backup.'
        Set-Content -LiteralPath "$backups/$($names[1])/manifest.json" -Value '{}'
        New-Item -ItemType Directory -Path "$backups/20000101-000000-000.partial","$backups/manual" | Out-Null
        Remove-OldSnapshots $backups 0 $names[5]
        Require (@(Get-ChildItem -LiteralPath $backups).Count -eq 8) 'Zero must keep everything.'
        Reject { Remove-OldSnapshots $backups 2 $names[5] }
        Remove-OldSnapshots $backups 3 $names[5] 3>$null
        $left = @(Get-ChildItem -LiteralPath $backups | ForEach-Object Name)
        foreach ($kept in @($names[1],$names[3],$names[4],$names[5],'manual','20000101-000000-000.partial')) {
            Require ($kept -in $left) "Removed $kept"
        }
        Require ($left.Count -eq 6) 'Old backups remain.'

        $away = Join-Path $base 'external'
        New-Item -ItemType Directory -Path $away | Out-Null
        $answer = 'no'
        Reject { Export-Snapshot $one 'rustserver' $names[5] $away }
        $answer = "EXPORT $($names[5])"
        Reject { Export-Snapshot $one 'rustserver' $names[5] "$one/backups" }
        Export-Snapshot $one 'rustserver' $names[5] $away 3>$null
        $export = Join-Path $away "rustserver-$($names[5])"
        Reject { Import-Snapshot $two 'rustserver2' $export }
        Remove-Item -LiteralPath "$backups/$($names[5])" -Recurse -Force
        Start-Sleep -Milliseconds 5
        Import-Snapshot $one 'rustserver' $export
        $imported = @(Get-ChildItem -LiteralPath $backups -Directory | Where-Object Name -Match '^[0-9]{8}-' | Sort-Object Name | ForEach-Object Name)[-1]
        Require ($imported -cgt $names[5]) 'Import not named by import time.'
        $null = Test-Snapshot $backups $imported
        Remove-OldSnapshots $backups 3 $imported 3>$null
        Require (Test-Path -LiteralPath "$backups/$imported") 'Retention removed the import.'
        Remove-Item -LiteralPath "$backups/$imported" -Recurse -Force
        # The clock was corrected backwards, so the backup just made has the earliest name. It stays.
        Get-ChildItem -LiteralPath $backups -Directory | Where-Object Name -Match '^[0-9]{8}-' | Remove-Item -Recurse -Force
        function New-Aged([int[]]$Minutes) {
            foreach ($minute in $Minutes) {
                $stamp = (Get-Date).AddMinutes($minute).ToString('yyyyMMdd-HHmmss-fff')
                New-IdentityBackup $one "$one/game/server/rustserver" $stamp 6>$null
                Start-Sleep -Milliseconds 30
                $stamp
            }
        }
        $made = @(New-Aged 0,0,0,-30)
        Remove-OldSnapshots $backups 3 $made[3] 3>$null 6>$null
        foreach ($name in $made) { Require (Test-Path -LiteralPath "$backups/$name") "Removed the backup $name" }
        # A copied folder has file times in copy order. Nothing goes while the two orders disagree.
        Get-ChildItem -LiteralPath $backups -Directory | Where-Object Name -Match '^[0-9]{8}-' | Remove-Item -Recurse -Force
        $copied = @(New-Aged -600,-180,-60,-20)
        $at = [datetime]::UtcNow
        foreach ($name in $copied) {
            $at = $at.AddSeconds(-1)
            (Get-Item -LiteralPath "$backups/$name/manifest.json").LastWriteTimeUtc = $at
        }
        $latest = @(New-Aged 0)[0]
        Remove-OldSnapshots $backups 3 $latest 6>$null
        foreach ($name in $copied) { Require (Test-Path -LiteralPath "$backups/$name") "Removed the copied backup $name" }
        # Made in order, the oldest go. One from a computer whose clock is ahead is kept and counts for nothing.
        Get-ChildItem -LiteralPath $backups -Directory | Where-Object Name -Match '^[0-9]{8}-' | Remove-Item -Recurse -Force
        $made = @(New-Aged -600,-180,1440,0)
        Remove-OldSnapshots $backups 3 $made[3] 3>$null 6>$null
        foreach ($name in $made) { Require (Test-Path -LiteralPath "$backups/$name") "A future backup counted: $name" }
        $latest = @(New-Aged 0)[0]
        Remove-OldSnapshots $backups 3 $latest 3>$null 6>$null
        Require (-not (Test-Path -LiteralPath "$backups/$($made[0])")) 'The oldest backup stayed.'
        foreach ($name in @($made[1..3]) + $latest) { Require (Test-Path -LiteralPath "$backups/$name") "Removed the newer backup $name" }
        # The other PowerShell edition may have written the same manifest in another order and with escapes.
        $stored = Get-Content -Raw -LiteralPath "$export/manifest.json" | ConvertFrom-Json
        $reordered = [ordered]@{}
        foreach ($property in @($stored.PSObject.Properties | Sort-Object Name -Descending)) { $reordered[$property.Name] = $property.Value }
        Set-Content -LiteralPath "$export/manifest.json" -Encoding UTF8 -Value (
            ($reordered | ConvertTo-Json -Depth 100).Replace('"cfg"','"c\u0066g"'))
        Start-Sleep -Milliseconds 5
        Import-Snapshot $one 'rustserver' $export
        Remove-Item -LiteralPath (Join-Path $backups @(Get-ChildItem -LiteralPath $backups -Directory | Where-Object Name -Match '^[0-9]{8}-' | Sort-Object Name | ForEach-Object Name)[-1]) -Recurse -Force
        Add-Content -LiteralPath "$export/data/cfg/server.cfg" -Value 'tampered'
        Reject { Import-Snapshot $one 'rustserver' $export }
        Require ((Get-Tree $two) -ceq $untouched) 'Unselected server changed.'
    } finally { Remove-Item -LiteralPath $base -Recurse -Force }
}
Write-Host 'Isolation, retention, export and import checks passed.'

# Custom map settings reach the launch line only after strict validation.
$c.Branch = 'stable'
$mapped = $c.Clone()
$mapped.MapUrl = 'https://maps.example.test/files/island.map?dl=1'
$line = Get-LaunchLine $mapped 'log.txt'
Require ($line.Contains('"+server.levelurl" "https://maps.example.test/files/island.map?dl=1"') -and -not $line.Contains('server.seed')) 'Custom map arguments'
Require ((Get-LaunchLine $c 'log.txt').Contains('"+server.seed" "1337"')) 'Procedural arguments'
foreach ($url in @('http://a.test/x.map','https://a.test/x.zip','https://a.test/x.map" "+rcon.password','https://user@a.test/x.map','file:///x.map','https://a.test/x map.map')) {
    $mapped.MapUrl = $url
    Reject { Assert-Settings $mapped }
}

& {
    . "$PSScriptRoot/../windows/Update.ps1"
    function Get-ServerProcess {}
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing private file.' }
    function Read-Host { param($Prompt) return $answer }
    function Install-Game($Root,$Stage,$Config) { Set-Content -LiteralPath "$Stage/RustDedicated.exe" -Value 'new' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $root = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    function New-Zip([string]$Path,[string[]]$Names) {
        $zip = [IO.Compression.ZipFile]::Open($Path,'Create')
        try {
            foreach ($name in $Names) {
                $writer = [IO.StreamWriter]::new($zip.CreateEntry($name).Open())
                $writer.Write('payload'); $writer.Dispose()
            }
        } finally { $zip.Dispose() }
    }
    function Get-FrameworkRelease([string]$Name) {
        return [pscustomobject]@{Name=$Name; Version='1'; Url="https://example.test/$Name"; Hash=$hash; Published=''}
    }
    function Save-Download([string]$Url,[string]$Path) { Copy-Item -LiteralPath $package -Destination $Path }
    try {
        $live = "$root/game"
        New-Item -ItemType Directory -Path "$live/server/rustserver","$root/out" | Out-Null
        Set-Content -LiteralPath "$live/server/rustserver/world.sav" -Value 'world'
        Set-Content -LiteralPath "$live/RustDedicated.exe" -Value 'old'
        $good = "$root/oxide.zip"
        New-Zip $good @('RustDedicated_Data/Managed/Oxide.Rust.dll')
        foreach ($bad in @('../escape.txt','/abs.txt','C:/x.txt','a/../../b','server/rustserver/world.sav','RustDedicated.exe','installer-framework.json','carbon /x')) {
            $file = "$root/bad.zip"
            New-Zip $file @('RustDedicated_Data/Managed/Oxide.Rust.dll',$bad)
            Reject { Expand-Framework $file "$root/out" 'RustDedicated_Data/Managed/Oxide.Rust.dll' }
            Remove-Item -LiteralPath $file
        }
        Require (@(Get-ChildItem -LiteralPath "$root/out" -Recurse).Count -eq 0) 'A rejected archive was extracted.'
        Reject { Expand-Framework $good "$root/out" 'carbon/managed/' }
        $package = $good
        $answer = 'UPDATE rustserver'
        $hash = '0' * 64
        Reject { Switch-Game $root $c UPDATE oxide 3>$null }
        Require ((Get-Content "$live/RustDedicated.exe") -eq 'old') 'Bad download changed the server.'
        $hash = (Get-FileHash -LiteralPath $good).Hash
        $staging = $c.Clone(); $staging.Branch = 'staging'
        Reject { Switch-Game $root $staging UPDATE oxide }
        Switch-Game $root $c UPDATE oxide 3>$null
        Require ((Get-InstalledFramework $live) -ceq 'oxide') 'Framework not recorded.'
        Require (Test-Path -LiteralPath "$live/RustDedicated_Data/Managed/Oxide.Rust.dll") 'Framework missing.'
        Require ((Get-Content "$live/server/rustserver/world.sav") -eq 'world') 'World lost.'
        New-Item -ItemType Directory -Path "$live/oxide/plugins" | Out-Null
        Set-Content -LiteralPath "$live/oxide/plugins/Mine.cs" -Value 'plugin'
        Set-Content -LiteralPath "$live/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll" -Value 'extension'
        Switch-Game $root $c UPDATE 3>$null
        Require ((Get-InstalledFramework $live) -ceq 'oxide' -and (Test-Path -LiteralPath "$live/oxide/plugins/Mine.cs")) 'Update lost framework or plugins.'
        Require (Test-Path -LiteralPath "$live/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll") 'Update lost an added extension.'
        Switch-Game $root $c UPDATE none
        Require ((Get-InstalledFramework $live) -ceq 'none') 'Framework not removed.'
        $answer = 'ROLLBACK rustserver'
        Switch-Game $root $c ROLLBACK
        Require (Test-Path -LiteralPath "$live/oxide/plugins/Mine.cs") 'Rollback lost plugins.'
        Remove-Item -LiteralPath "$live/installer-framework.json"
        $answer = 'UPDATE rustserver'
        Reject { Switch-Game $root $c UPDATE }
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Framework integrity, extraction, update and map checks passed.'

# Plugin files in backups, restore, export and import; disabling; and moving between frameworks.
& {
    . "$PSScriptRoot/../windows/Lifecycle.ps1"
    . "$PSScriptRoot/../windows/Update.ps1"
    function Get-ServerProcess { if ($script:running) { [pscustomobject]@{Id=1} } }
    function Assert-Private { param($Path) Require (Test-Path -LiteralPath $Path) 'Missing private file.' }
    function Read-Host { param($Prompt) return $script:answers.Dequeue() }
    function Say([string[]]$Lines) { $script:answers = [Collections.Generic.Queue[string]]::new(); foreach ($line in $Lines) { $script:answers.Enqueue($line) } }
    function Install-Game($Root,$Stage,$Config) { Set-Content -LiteralPath "$Stage/RustDedicated.exe" -Value 'new' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    function New-Zip([string]$Path,[string[]]$Names) {
        $zip = [IO.Compression.ZipFile]::Open($Path,'Create')
        try { foreach ($name in $Names) { $writer = [IO.StreamWriter]::new($zip.CreateEntry($name).Open()); $writer.Write('program'); $writer.Dispose() } }
        finally { $zip.Dispose() }
    }
    function Get-FrameworkRelease([string]$Name) {
        return [pscustomobject]@{Name=$Name; Version='1'; Url="https://example.test/$Name"; Hash=(Get-FileHash -LiteralPath "$base/$Name.zip").Hash; Published=''}
    }
    function Save-Download([string]$Url,[string]$Path) { Copy-Item -LiteralPath "$base/$($Url.Split('/')[-1]).zip" -Destination $Path }
    function Put([string]$File,[string]$Text) { $null = New-Item -ItemType Directory -Force -Path (Split-Path $File); Set-Content -LiteralPath $File -Value $Text }
    function Text([string]$File) { if (Test-Path -LiteralPath $File) { "$(Get-Content -Raw -LiteralPath $File)".Trim() } else { '(absent)' } }
    $base = Join-Path ([IO.Path]::GetTempPath()) ('Plugins ' + [guid]::NewGuid())
    $root = Join-Path $base 'Server'
    $linkType = if ([Environment]::OSVersion.Platform -eq 'Win32NT') { 'Junction' } else { 'SymbolicLink' }
    $script:running = $false
    try {
        $live = "$root/game"
        $identity = "$live/server/rustserver"
        $backups = "$root/backups"
        Put "$identity/cfg/server.cfg" ('rcon.password "' + ('b2' * 32) + '"')
        Put "$identity/world.sav" 'world one'
        Put "$live/RustDedicated.exe" 'old'
        New-Zip "$base/oxide.zip" @('RustDedicated_Data/Managed/Oxide.Rust.dll')
        New-Zip "$base/carbon.zip" @('carbon/managed/Carbon.dll','carbon/tools/tool.exe','winhttp.dll')
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE oxide 3>$null 6>$null
        Put "$live/oxide/plugins/Kit.cs" 'kit plugin'
        Put "$live/oxide/plugins/Old.cs" 'old plugin'
        Put "$live/oxide/config/Kit.json" 'kit settings'
        Put "$live/oxide/data/Kit.json" 'kit data one'
        Put "$live/oxide/data/Kit/players.json" 'players'
        Put "$live/oxide/lang/en/Kit.json" 'words'
        Put "$live/HarmonyMods/mod.dll" 'harmony'
        Put "$live/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll" 'extension'

        # Disable and enable move the one file; nothing else changes.
        $plugins = @(Get-Plugins $live)
        Require ($plugins.Count -eq 2 -and $plugins[0].Name -ceq 'Kit' -and $plugins[0].Settings -and $plugins[0].Data -and -not $plugins[1].Data) 'Wrong inventory.'
        $script:running = $true
        Say @('DISABLE Kit'); Reject { Set-Plugin $root 'Kit' $false }
        $script:running = $false
        Say @('yes'); Reject { Set-Plugin $root 'Kit' $false 6>$null }
        foreach ($bad in 'Nope','../plugins/Kit','*','Kit.cs') { Say @("DISABLE $bad"); Reject { Set-Plugin $root $bad $false } }
        Reject { Invoke-PluginCommand $root 'Kit' 'Kit' }
        Say @('remove Kit'); Reject { Invoke-PluginCommand $root '' '' 6>$null }
        Require (Test-Path -LiteralPath "$live/oxide/plugins/Kit.cs") 'A refused change moved the plugin.'
        Say @('DISABLE Kit'); Set-Plugin $root 'kit' $false 6>$null
        Require ((Text "$live/oxide/disabled-plugins/Kit.cs") -ceq 'kit plugin' -and -not (Test-Path -LiteralPath "$live/oxide/plugins/Kit.cs") -and
            (Text "$live/oxide/data/Kit.json") -ceq 'kit data one') 'Disable lost something.'
        Put "$live/oxide/plugins/Kit.cs" 'second copy'
        Say @('ENABLE Kit'); Reject { Set-Plugin $root 'Kit' $true 6>$null }
        Remove-Item -LiteralPath "$live/oxide/plugins/Kit.cs"
        Say @('ENABLE Kit'); Set-Plugin $root 'Kit' $true 6>$null
        Require ((Text "$live/oxide/plugins/Kit.cs") -ceq 'kit plugin') 'Enable lost the plugin.'
        Say @('DISABLE Old'); Set-Plugin $root 'Old' $false 6>$null

        # A backup holds the plugin files and says so; a changed one does not verify.
        $said = New-IdentityBackup $root $identity '20300101-000000-000' 6>&1 | Out-String -Width 4096
        Require ($said.Contains('includes plugin files') -and $said.Contains('oxide')) "Backup does not say what it holds: $said"
        $kept = "$backups/20300101-000000-000"
        foreach ($file in 'oxide/plugins/Kit.cs','oxide/disabled-plugins/Old.cs','oxide/data/Kit/players.json','oxide/config/Kit.json','HarmonyMods/mod.dll','extensions/Oxide.Ext.Mine.dll') {
            Require (Test-Path -LiteralPath "$kept/mods/$file") "Backup lacks $file"
        }
        $null = Test-Snapshot $backups '20300101-000000-000'
        Put "$kept/mods/oxide/plugins/Extra.cs" 'planted'
        Reject { Test-Snapshot $backups '20300101-000000-000' }
        Remove-Item -LiteralPath "$kept/mods/oxide/plugins/Extra.cs"
        Rename-Item -LiteralPath "$kept/mods-manifest.json" -NewName 'aside.json'
        Reject { Test-Snapshot $backups '20300101-000000-000' }
        Rename-Item -LiteralPath "$kept/aside.json" -NewName 'mods-manifest.json'

        # Export and import carry them.
        New-Item -ItemType Directory -Path "$base/away" | Out-Null
        Say @('EXPORT 20300101-000000-000'); Export-Snapshot $root 'rustserver' '20300101-000000-000' "$base/away" 3>$null 6>$null
        $exported = "$base/away/rustserver-20300101-000000-000"
        Require ((Text "$exported/mods/oxide/data/Kit.json") -ceq 'kit data one') 'Export lacks plugin data.'
        Start-Sleep -Milliseconds 5
        Put "$exported/mods/oxide/data/Kit.json" 'tampered'
        Reject { Import-Snapshot $root 'rustserver' $exported 6>$null }
        Put "$exported/mods/oxide/data/Kit.json" 'kit data one'
        Import-Snapshot $root 'rustserver' $exported 6>$null
        $imported = @(Get-ChildItem -LiteralPath $backups -Directory | Where-Object Name -NotLike '2030*' | Sort-Object Name)[-1].Name
        Require (Test-Path -LiteralPath "$backups/$imported/mods/oxide/plugins/Kit.cs") 'Import dropped plugin files.'

        # Restore: the world alone, or the plugin files with it. What is replaced is kept.
        Put "$identity/world.sav" 'world two'
        Put "$live/oxide/data/Kit.json" 'kit data two'
        Put "$live/oxide/plugins/Later.cs" 'later'
        Say @('yes'); Reject { Restore-Snapshot $identity $backups '20300101-000000-000' 'rustserver' $root 6>$null }
        Start-Sleep -Milliseconds 5
        Say @('RESTORE WORLD rustserver'); Restore-Snapshot $identity $backups '20300101-000000-000' 'rustserver' $root 6>$null
        Require ((Text "$identity/world.sav") -ceq 'world one' -and (Text "$live/oxide/data/Kit.json") -ceq 'kit data two') 'World-only restore touched plugins.'
        Put "$identity/world.sav" 'world two'
        # A file that cannot move undoes the whole restore.
        & {
            $script:move = ${function:Move-Path}
            function Move-Path($From,$To) { if ($To -like '*previous-mods*HarmonyMods') { throw 'in use' }; & $script:move $From $To }
            Start-Sleep -Milliseconds 5
            Say @('RESTORE rustserver')
            Reject { Restore-Snapshot $identity $backups '20300101-000000-000' 'rustserver' $root 6>$null }
        }
        Require ((Text "$identity/world.sav") -ceq 'world two' -and (Text "$live/oxide/data/Kit.json") -ceq 'kit data two' -and
            (Test-Path -LiteralPath "$live/oxide/plugins/Later.cs")) 'A failed restore left things half changed.'
        Start-Sleep -Milliseconds 5
        Say @('RESTORE rustserver'); Restore-Snapshot $identity $backups '20300101-000000-000' 'rustserver' $root 6>$null
        Require ((Text "$identity/world.sav") -ceq 'world one' -and (Text "$live/oxide/data/Kit.json") -ceq 'kit data one' -and
            -not (Test-Path -LiteralPath "$live/oxide/plugins/Later.cs") -and (Text "$live/HarmonyMods/mod.dll") -ceq 'harmony' -and
            (Text "$live/RustDedicated_Data/Managed/Oxide.Rust.dll") -ceq 'program') 'Restore did not return the plugin files.'
        Require (@(Get-ChildItem -LiteralPath $backups -Recurse -Filter 'Later.cs').Count -ge 1) 'The replaced plugin was thrown away.'

        # A link inside a plugin folder is refused, not followed.
        Put "$base/outside/precious.txt" 'keep'
        New-Item -ItemType $linkType -Path "$live/oxide/data/elsewhere" -Target "$base/outside" | Out-Null
        Reject { New-IdentityBackup $root $identity '20300101-000000-001' 6>$null }
        Say @('UPDATE rustserver'); Reject { Switch-Game $root $c UPDATE none 6>$null }
        if ($linkType -eq 'Junction') { [IO.Directory]::Delete("$live/oxide/data/elsewhere") } else { Remove-Item -LiteralPath "$live/oxide/data/elsewhere" }
        Require ((Text "$base/outside/precious.txt") -ceq 'keep' -and -not (Test-Path -LiteralPath "$backups/20300101-000000-001")) 'Followed a link.'

        # Oxide to vanilla: the files stay, nothing is called hand-added, and the list says they are not loaded.
        Start-Sleep -Milliseconds 5
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE none 3>$null 6>$null
        Require ((Get-InstalledFramework $live) -ceq 'none' -and (Get-PluginFramework $live) -ceq 'oxide') 'Vanilla forgot the plugin files.'
        Require ((Text "$live/oxide/data/Kit.json") -ceq 'kit data one' -and (Text "$live/HarmonyMods/mod.dll") -ceq 'harmony' -and
            (Text "$root/kept-extensions/Oxide.Ext.Mine.dll") -ceq 'extension' -and
            -not (Test-Path -LiteralPath "$live/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll")) 'Moving to vanilla lost files.'
        Require ((Show-Plugins $live 6>&1 | Out-String -Width 4096).Contains('nothing is loaded')) 'Vanilla list does not say so.'
        Start-Sleep -Milliseconds 5
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE 3>$null 6>$null
        Require ((Get-PluginFramework $live) -ceq 'oxide') 'A vanilla update forgot the framework.'

        # Vanilla to Carbon: copied into Carbon's folders, originals kept, disabled stays disabled.
        Start-Sleep -Milliseconds 5
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE carbon 3>$null 6>$null
        foreach ($pair in @(@('plugins/Kit.cs','kit plugin'),@('disabled-plugins/Old.cs','old plugin'),@('configs/Kit.json','kit settings'),
            @('data/Kit.json','kit data one'),@('data/Kit/players.json','players'),@('lang/en/Kit.json','words'))) {
            Require ((Text "$live/carbon/$($pair[0])") -ceq $pair[1]) "Carbon lacks $($pair[0])"
        }
        Require ((Text "$live/oxide/data/Kit.json") -ceq 'kit data one' -and (Text "$live/carbon/managed/Carbon.dll") -ceq 'program') 'Originals or program lost.'
        $updates = (Get-Content -Raw -LiteralPath "$live/carbon/config.json" | ConvertFrom-Json).SelfUpdating
        Require ($updates.Enabled -eq $false -and $updates.HookUpdates -eq $false) 'Carbon was installed with its self-update on.'

        # Every start switches it off again and leaves the other settings alone.
        & {
            function Get-LaunchLine { 'line' }
            function Start-ServerWindow($Line) { $script:launched = (Get-Content -Raw -LiteralPath "$live/carbon/config.json" | ConvertFrom-Json) }
            function Wait-ServerProcess { 'process' }
            function Backup-ServerLog {}
            $c = [pscustomobject]@{Identity='rustserver'; BackupBeforeStart=$false}
            $InstallRoot = $root; $gameDir = $live; $logFile = "$root/server.log"; $identityDir = $identity
            Put "$live/carbon/config.json" '{"SelfUpdating":{"Enabled":true,"HookUpdates":true,"Other":7},"Analytics":{"Enabled":true},"List":["one"]}'
            $null = Start-Launch $true $true
            Remove-Item -LiteralPath (Get-SessionMarker $root)
            $seen = $script:launched
            Require ($seen.SelfUpdating.Enabled -eq $false -and $seen.SelfUpdating.HookUpdates -eq $false -and $seen.SelfUpdating.Other -eq 7 -and
                $seen.Analytics.Enabled -eq $true -and @($seen.List).Count -eq 1) 'Start did not switch the self-update off cleanly.'
            $before = Text "$live/carbon/config.json"
            Disable-CarbonUpdates $live
            Require ((Text "$live/carbon/config.json") -ceq $before -and @(Get-ChildItem -LiteralPath "$live/carbon" | Where-Object Name -Like 'config.json.?*').Count -eq 0) 'Rewrote a sound file, or left copies.'
            foreach ($bad in '{"SelfUpdating":','["x"]','{"SelfUpdating":"yes"}') {
                Put "$live/carbon/config.json" $bad
                $script:launched = $null
                Reject { Start-Launch $true $true }
                Require ($null -eq $script:launched -and (Text "$live/carbon/config.json") -ceq $bad) "Started with an unreadable config: $bad"
            }
            foreach ($good in '{}','{"SelfUpdating":null}','') {
                Put "$live/carbon/config.json" $good
                Disable-CarbonUpdates $live
                Require ((Get-Content -Raw -LiteralPath "$live/carbon/config.json" | ConvertFrom-Json).SelfUpdating.HookUpdates -eq $false) "Not written for: $good"
            }
        }
        Require (Test-Path -LiteralPath "$live/carbon/config.json") 'No Carbon config.'
        Require (@(Get-Plugins $live | Where-Object Enabled).Count -eq 1) 'A disabled plugin came back.'

        # Back to Oxide: the newer Carbon state wins, what it replaces is kept, program files stay behind.
        Put "$live/carbon/data/Kit.json" 'kit data from carbon'
        Say @('DISABLE Kit'); Set-Plugin $root 'Kit' $false 6>$null
        Put "$live/carbon/modules/module.json" 'module'
        $null = New-IdentityBackup $root $identity '20300101-000000-002' 6>$null
        Require ((Test-Path -LiteralPath "$backups/20300101-000000-002/mods/carbon/modules/module.json") -and
            -not (Test-Path -LiteralPath "$backups/20300101-000000-002/mods/carbon/managed") -and
            -not (Test-Path -LiteralPath "$backups/20300101-000000-002/mods/carbon/tools")) 'Wrong Carbon backup content.'
        Start-Sleep -Milliseconds 5
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE oxide 3>$null 6>$null
        Require ((Text "$live/oxide/data/Kit.json") -ceq 'kit data from carbon' -and (Text "$live/oxide/disabled-plugins/Kit.cs") -ceq 'kit plugin' -and
            -not (Test-Path -LiteralPath "$live/oxide/plugins/Kit.cs")) 'Carbon state not carried back.'
        $aside = @(Get-ChildItem -LiteralPath "$live/oxide" -Directory -Filter 'replaced-*')
        Require ($aside.Count -eq 1 -and (Text "$($aside[0].FullName)/data/Kit.json") -ceq 'kit data one' -and
            (Text "$($aside[0].FullName)/plugins/Kit.cs") -ceq 'kit plugin') 'Replaced files were not kept.'
        Require ((Text "$live/carbon/modules/module.json") -ceq 'module' -and -not (Test-Path -LiteralPath "$live/carbon/managed") -and
            (Text "$live/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll") -ceq 'extension') 'Carbon files lost, or its program kept, or the extension not returned.'

        # A backup restored onto a server that never had a framework is not called hand-added.
        Remove-Item -LiteralPath "$live/oxide","$live/carbon","$live/installer-framework.json" -Recurse -Force
        Start-Sleep -Milliseconds 5
        Say @('RESTORE rustserver'); Restore-Snapshot $identity $backups '20300101-000000-000' 'rustserver' $root 6>$null
        Require ((Get-InstalledFramework $live) -ceq 'none' -and (Get-PluginFramework $live) -ceq 'oxide') 'Restored plugins look hand-added.'

        # The backup says which framework's folder was current, so a stale one never takes over.
        Put "$live/carbon/data/Kit.json" 'stale carbon data'
        Require ((Text "$backups/20300101-000000-000/mods/framework.txt") -ceq 'oxide') 'Framework not recorded in the backup.'
        $null = New-IdentityBackup $root $identity '20300101-000000-003' 6>$null
        Remove-Item -LiteralPath "$live/oxide","$live/carbon","$live/installer-framework.json" -Recurse -Force
        Start-Sleep -Milliseconds 5
        Say @('RESTORE rustserver'); Restore-Snapshot $identity $backups '20300101-000000-003' 'rustserver' $root 6>$null
        Require ((Test-Path -LiteralPath "$live/carbon/data/Kit.json") -and (Get-PluginFramework $live) -ceq 'oxide') 'The stale folder was taken as current.'

        # Harmony mods and extensions added after the backup are set aside, also when it held none.
        Remove-Item -LiteralPath "$live/HarmonyMods","$live/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll" -Recurse -Force
        Remove-Item -LiteralPath "$root/kept-extensions" -Recurse -Force
        Start-Sleep -Milliseconds 5
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE oxide 3>$null 6>$null
        $null = New-IdentityBackup $root $identity '20300101-000000-004' 6>$null
        Require (-not (Test-Path -LiteralPath "$backups/20300101-000000-004/mods/HarmonyMods")) 'Fixture holds Harmony mods.'
        Put "$live/HarmonyMods/late.dll" 'late'
        Put "$live/RustDedicated_Data/Managed/Oxide.Ext.Late.dll" 'late'
        Start-Sleep -Milliseconds 5
        Say @('RESTORE rustserver'); Restore-Snapshot $identity $backups '20300101-000000-004' 'rustserver' $root 6>$null
        Require (-not (Test-Path -LiteralPath "$live/HarmonyMods") -and -not (Test-Path -LiteralPath "$live/RustDedicated_Data/Managed/Oxide.Ext.Late.dll") -and
            (Test-Path -LiteralPath "$live/RustDedicated_Data/Managed/Oxide.Rust.dll")) 'Later additions stayed.'
        foreach ($file in 'late.dll','Oxide.Ext.Late.dll') {
            Require (@(Get-ChildItem -LiteralPath $backups -Recurse -Filter $file | Where-Object FullName -Like '*previous-mods*').Count -eq 1) "Thrown away: $file"
        }

        # Plugin files are not restored over the other framework, and a source without plugins removes none.
        Start-Sleep -Milliseconds 5
        Say @('UPDATE rustserver'); Switch-Game $root $c UPDATE carbon 3>$null 6>$null
        Put "$live/carbon/plugins/Only.cs" 'carbon only'
        Put "$live/carbon/data/Only.json" 'carbon data'
        Start-Sleep -Milliseconds 5
        Say @('RESTORE rustserver'); Reject { Restore-Snapshot $identity $backups '20300101-000000-004' 'rustserver' $root 3>$null 6>$null }
        Start-Sleep -Milliseconds 5
        Say @('RESTORE WORLD rustserver'); Restore-Snapshot $identity $backups '20300101-000000-004' 'rustserver' $root 3>$null 6>$null
        Require ((Text "$live/carbon/plugins/Only.cs") -ceq 'carbon only') 'World-only restore touched plugins.'
        Remove-Item -LiteralPath "$live/oxide" -Recurse -Force -ErrorAction Stop
        Put "$live/oxide/plugins/Only.cs" 'oxide only'
        $null = New-Item -ItemType Directory -Force -Path "$live/carbon/plugins"
        Remove-Item -Path "$live/carbon/plugins/*.cs"
        if (Test-Path -LiteralPath "$live/carbon/disabled-plugins") { Remove-Item -LiteralPath "$live/carbon/disabled-plugins" -Recurse -Force }
        Copy-PluginFiles $live 'carbon' 'oxide' 6>$null
        Require ((Text "$live/oxide/plugins/Only.cs") -ceq 'oxide only') 'A source without plugins removed the plugins of the target.'

        # A framework added by hand stays refused after a restore.
        Remove-Item -LiteralPath "$live/installer-framework.json"
        Start-Sleep -Milliseconds 5
        Say @('RESTORE rustserver'); Reject { Restore-Snapshot $identity $backups '20300101-000000-004' 'rustserver' $root 3>$null 6>$null }
        Start-Sleep -Milliseconds 5
        Say @('RESTORE WORLD rustserver'); Restore-Snapshot $identity $backups '20300101-000000-004' 'rustserver' $root 3>$null 6>$null
        Require (-not (Test-Path -LiteralPath "$live/installer-framework.json")) 'Restore recorded a hand-added framework.'
        Reject { Get-InstalledFramework $live }

        # A restore cut off part way is noticed, with the place of the earlier files.
        Write-JsonFile "$live/installer-framework.json" @{Name='carbon'}
        $null = New-IdentityBackup $root $identity '20300101-000000-005' 6>$null
        Require ($null -eq (Get-RestoreNotice $root)) 'Notice without an interrupted restore.'
        & {
            $script:move = ${function:Move-Path}
            $script:moves = 0
            # Fails on the third move and on every move after it, so nothing can be undone either.
            function Move-Path($From,$To) { $script:moves++; if ($script:moves -ge 3) { throw 'power lost' }; & $script:move $From $To }
            Start-Sleep -Milliseconds 5
            Say @('RESTORE rustserver')
            Reject { Restore-Snapshot $identity $backups '20300101-000000-005' 'rustserver' $root 6>$null }
        }
        $notice = Get-RestoreNotice $root
        Require ($notice -and $notice.Contains('20300101-000000-005') -and $notice.Contains('previous') -and $notice.Contains(' -> ')) "No usable notice: $notice"
        $held = [IO.File]::Open("$root/manager.lock",'OpenOrCreate','ReadWrite','None')
        try { Require ((Get-RestoreNotice $root).Contains('Another management operation')) 'A running restore was called interrupted.' } finally { $held.Dispose() }
        Remove-Item -LiteralPath "$root/restore-pending.json"

        # A backup that fails part way leaves nothing behind.
        & {
            function Copy-Verified { throw 'copy failed' }
            Reject { New-IdentityBackup $root $identity '20300101-000000-006' 6>$null }
        }
        Require (-not (Test-Path -LiteralPath "$backups/20300101-000000-006.partial") -and -not (Test-Path -LiteralPath "$backups/20300101-000000-006")) 'A failed backup was left behind.'
    } finally { Remove-Item -LiteralPath $base -Recurse -Force }
}
Write-Host 'Plugin list, backup, restore and framework move checks passed.'

& {
    . "$PSScriptRoot/../windows/Diagnostics.ps1"
    foreach ($case in @(@('127.0.0.1','this computer'),@('172.31.0.1','private LAN'),@('172.32.0.1','public'),
        @('192.168.1.2','private LAN'),@('100.64.0.1','carrier-grade NAT or VPN'),@('100.128.0.1','public'),@('169.254.3.3','no network address assigned'))) {
        Require ((Get-AddressKind $case[0]) -ceq $case[1]) "Wrong address kind for $($case[0])"
    }
    function Get-NetUDPEndpoint { [pscustomobject]@{LocalPort=28015; OwningProcess=$owner; LocalAddress='0.0.0.0'} }
    function Get-NetTCPConnection { param($State) [pscustomobject]@{LocalPort=28016; LocalAddress=$rcon} }
    $process = [pscustomobject]@{Id=42}
    $owner = 42; $rcon = '127.0.0.1'
    $report = @(Get-PortReport $c $process) -join '|'
    Require ($report -match 'Game UDP 28015: open' -and $report -match 'Query UDP 28017: PROBLEM' -and $report -match 'this computer only') 'Running report'
    $owner = 7; $rcon = '0.0.0.0'
    $report = @(Get-PortReport $c $null) -join '|'
    Require ($report -match 'used by process 7' -and $report -match 'Query UDP 28017: free' -and $report -match 'Block it') 'Stopped report'
    # No rule for the program is an answer; being refused is not.
    function Get-NetFirewallApplicationFilter { param($Program,$ErrorAction) Write-Error -Message 'none' -Category $category -ErrorAction Stop }
    $category = 'ObjectNotFound'
    Require (@(Get-InboundRules 'x').Count -eq 0) 'No rule was not an empty answer.'
    $category = 'PermissionDenied'
    Reject { Get-InboundRules 'x' }
}
Write-Host 'Network report checks passed.'

& {
    . "$PSScriptRoot/../windows/Frameworks.ps1"
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing path' }
    function Get-MapUrl($Value) { return [string]$Value.MapUrl }
    function Write-StoreFile($Path,$Value) { $Value | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Path -Encoding UTF8 }
    function Read-StoreFile($Path) { return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json }
    function Save-Download([string]$Url,[string]$Path) {
        if ($script:body -eq '') { throw 'no route' }
        [IO.File]::WriteAllText($Path,$script:body)
    }
    $root = Join-Path $PSScriptRoot ('Maps ' + [guid]::NewGuid())
    $url = 'https://maps.example.test/castle.map'
    $old = [pscustomobject]@{MapUrl=''}
    $new = [pscustomobject]@{MapUrl=$url}
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        $script:body = 'first ' * 400
        Assert-MapUnchanged $root $old $new '' 6>$null
        $first = Get-MapFingerprint $root $url
        Require ($first.Length -eq 64) 'First check not recorded.'
        $script:body = 'second ' * 400
        Reject { Assert-MapUnchanged $root $old $new '' 6>$null }
        $script:body = '<html>' * 400
        Set-MapFingerprint $root $url ('0' * 64)
        Reject { Assert-MapUnchanged $root $old $new '' 6>$null }
        # An unreachable link is only reported.
        $script:body = ''
        Assert-MapUnchanged $root $old $new '' 6>$null 3>$null
        # A newer accepted file outranks the digest kept with the saved name.
        $script:body = 'second ' * 400
        Set-MapFingerprint $root $url (Get-MapDigest $url $root)
        Assert-MapUnchanged $root $old $new $first 6>$null
        foreach ($number in 1..4) { $script:body = "$number " * 2000; $null = Get-MapDigest $url $root }
        if ((Get-PSDrive -Name ([IO.Path]::GetPathRoot($root).Substring(0,1))).Free -ge 5GB) {
            Require (@(Get-ChildItem -LiteralPath "$root/map-cache").Count -eq 3) 'Wrong number of kept copies.'
        }
        function Read-Host { param($Prompt) return 'CLEAR MAPS' }
        Show-MapCache $root 'clear' 6>$null
        Require (-not (Get-ChildItem -LiteralPath $root -Recurse -Filter '*.map')) 'Copies left behind.'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Custom map check passed.'

& {
    . "$PSScriptRoot/../windows/Instances.ps1"
    function Get-Installations($Base,[switch]$SkipDamaged) {
        [pscustomobject]@{Root='C:\s\b'; Complete=$true}
        [pscustomobject]@{Root='C:\s\a'; Complete=$true}
        [pscustomobject]@{Root='C:\s\half'; Complete=$false}
    }
    function Test-Path { param($LiteralPath) return $script:present }
    function Get-ChildItem {}
    $script:present = $false
    function Show-Screen {}
    function Show-Installations($Installations) {}
    function Write-Caution($Text) {}
    function Write-Good($Text) {}
    function Read-Host { param($Prompt) return $script:typed }
    function Invoke-ServerUninstall($Manager,$Root) { $script:ran += @($Root); return $script:code }
    $script:ran = @(); $script:code = 0
    $script:typed = 'no'
    Reject { Uninstall-EveryServer 'C:\s' 'C:\p\Manage-RustServer.ps1' 6>$null }
    Require (-not $script:ran.Count) 'Uninstalled without the phrase.'
    $script:typed = 'UNINSTALL ALL'
    Uninstall-EveryServer 'C:\s' 'C:\p\Manage-RustServer.ps1' 6>$null
    Require (($script:ran -join ',') -ceq 'C:\s\a,C:\s\b') 'Wrong servers or order.'
    $script:ran = @(); $script:code = 1
    Uninstall-EveryServer 'C:\s' 'C:\p\Manage-RustServer.ps1' 6>$null
    Require ($script:ran.Count -eq 2) 'Stopped although the server was removed.'
    $script:ran = @(); $script:present = $true
    Reject { Uninstall-EveryServer 'C:\s' 'C:\p\Manage-RustServer.ps1' 6>$null }
    Require ($script:ran.Count -eq 1) 'Went on after a failed uninstall.'
}
& {
    # A real child process: its exit code comes back alone, whatever it printed.
    . "$PSScriptRoot/../windows/Instances.ps1"
    $child = Join-Path $PSScriptRoot ('Child ' + [guid]::NewGuid() + '.ps1')
    try {
        Set-Content -LiteralPath $child -Value 'param($Action,$InstallRoot) Write-Host "child $Action $InstallRoot"; Write-Output "printed"; exit 3'
        $code = Invoke-ServerUninstall $child 'C:\a folder'
        Require ($code -is [int] -and $code -eq 3) "Child exit code lost: $code"
    } finally { Remove-Item -LiteralPath $child }
}
Write-Host 'Uninstall all checks passed.'

& {
    . "$PSScriptRoot/../windows/Remote.ps1"
    $env:RUST_REMOTE_HOME = Join-Path $PSScriptRoot ('Remote ' + [guid]::NewGuid())
    $key = 'ptlc_' + ('a' * 40)
    # Stand-ins for Windows account encryption and the network.
    function Protect-RemoteKey([string]$Key) { return 'sealed:' + $Key.Length }
    function Unprotect-RemoteKey([string]$Text) { return $script:storedKey }
    $script:panel = @(); $script:answer = $null
    function Invoke-PanelRequest($Profile,[string]$Name,[string]$Method,[string]$Path,$Body,[byte[]]$Raw) { $script:panel += ,@($Method,$Path,$Body,$Raw); return $script:answer }
    $script:answers = New-Object Collections.Generic.Queue[string]
    function Read-Host { param($Prompt) return $script:answers.Dequeue() }
    try {
        Add-RemoteProfile vps ssh-linux @{host='vps.example.com'; user='admin'; port='2222'; instance='second'}
        Add-RemoteProfile panel pterodactyl @{url='https://panel.example.com'; server='1a7ce997'}
        Add-RemoteProfile office ssh-windows @{host='h'; user='DOMAIN\john.smith'; root='C:\Users\a\AppData\Local\Rust Server'}
        $bad = @(
            @('ssh-linux',@{host='-oProxyCommand=x'; user='a'}), @('ssh-linux',@{host='h h'; user='a'}), @('ssh-linux',@{host='h'; user='a b'}),
            @('ssh-linux',@{host='h'; user='a'; port='0'}), @('ssh-linux',@{host='h'; user='a'; instance='x; y'}),
            @('ssh-windows',@{host='h'; user='a'; root='C:\a" & calc'}), @('ssh-windows',@{host='h'; user='a'; root='C:\a\..\b'}),
            @('ssh-windows',@{host='h'; user='a'; root='C:\a\'}), @('ssh-windows',@{host='h'; user='a'; root='C:\a\\b'}),
            @('ssh-windows',@{host='h'; user='a'; root='C:\a '}), @('ssh-windows',@{host='h'; user='-oX'; root='C:\a'}),
            @('pterodactyl',@{url='http://panel.example.com'; server='1a7ce997'}), @('pterodactyl',@{url='https://u:p@panel.example.com'; server='1a7ce997'}),
            @('pterodactyl',@{url='https://panel.example.com/x?a=b'; server='1a7ce997'}), @('pterodactyl',@{url='https://panel.example.com'; server='../x'}),
            @('telnet',@{}))
        foreach ($case in $bad) { Reject { Add-RemoteProfile 'bad' $case[0] $case[1] } }
        foreach ($name in 'list','key','Bad Name') { Reject { Add-RemoteProfile $name 'ssh-linux' @{host='h'; user='a'} } }
        Reject { Add-RemoteProfile vps ssh-linux @{host='h'; user='a'} }
        $profiles = Read-RemoteProfiles
        Require ($profiles['vps'].port -eq 2222 -and $profiles['panel'].url -ceq 'https://panel.example.com') 'Profiles not stored.'
        # Commands are built from checked words only.
        $line = (Get-SshArguments $profiles['vps'] @('status'))
        Require ($line[-1] -ceq 'sudo rustctl --instance second status' -and $line[-2] -ceq 'vps.example.com' -and $line[-3] -ceq '--') 'Linux command.'
        foreach ($word in 'x; reboot','$(id)','a b','-oProxyCommand=x','--instance','') { Reject { Get-SshArguments $profiles['vps'] @('status',$word) } }
        $windows = (Get-SshArguments $profiles['office'] @('verify','-Snapshot','20260101-000000-001'))[-1]
        Require ($windows -ceq 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Users\a\AppData\Local\Rust Server\management\Manage-RustServer.ps1" verify -InstallRoot "C:\Users\a\AppData\Local\Rust Server" -Snapshot 20260101-000000-001') "Windows command: $windows"
        # Keys need a panel profile and look like keys.
        foreach ($name in 'vps','missing','../victim') { Reject { Set-RemoteKey $name $key } }
        Reject { Set-RemoteKey 'panel' 'not-a-key' }
        Set-RemoteKey 'panel' $key
        $script:storedKey = $key
        Require ((Get-RemoteKey 'panel') -ceq $key) 'Key not returned.'
        Require (-not (Select-String -Path (Join-Path $env:RUST_REMOTE_HOME 'keys/panel') -SimpleMatch $key -Quiet)) 'Key stored in the clear.'
        # Panel actions are enforced and need the typed phrase.
        foreach ($action in 'wipe','restore','config','update','framework') { Reject { Invoke-RemoteAction 'panel' $action @() } }
        $script:answers.Enqueue('no')
        Reject { Invoke-RemoteAction 'panel' 'restart' @() }
        Require ($script:panel.Count -eq 0) 'Sent without the phrase.'
        $script:answers.Enqueue('CHANGE panel'); $null = Invoke-RemoteAction 'panel' 'restart' @() 6>$null
        $script:answers.Enqueue('CHANGE panel'); $null = Invoke-RemoteAction 'panel' 'console' @('say','hello') 6>$null
        Require ($script:panel[0][1] -ceq '/servers/1a7ce997/power' -and $script:panel[0][2].signal -ceq 'restart') 'Power request.'
        Require ($script:panel[1][1] -ceq '/servers/1a7ce997/command' -and $script:panel[1][2].command -ceq 'say hello') 'Console request.'
        foreach ($line in ('x' * 201),([string][char]0xe9)) {
            $script:answers.Enqueue('CHANGE panel'); Reject { Invoke-RemoteAction 'panel' 'console' @($line) }
        }
        # The guided setup stores the same checked profiles and asks for the key hidden.
        function Read-PanelKey { return $key }
        $script:setupAnswers = New-Object Collections.Generic.Queue[string]
        function Read-Host { param($Prompt) return $script:setupAnswers.Dequeue() }
        $realAction = ${function:Invoke-RemoteAction}
        function Invoke-RemoteAction([string]$Name,[string]$Action,[string[]]$Words) { $script:setupTest = "$Name $Action"; return 0 }
        function Start-Setup([string[]]$Given) { $script:setupAnswers.Clear(); foreach ($line in $Given) { $script:setupAnswers.Enqueue($line) }; $script:setupTest = ''; return (Start-RemoteSetup 6>$null) }
        Require ((Start-Setup @('3','shop','https://panel.example.com','1a7ce997','carbon','y')) -eq 0 -and $script:setupTest -ceq 'shop status') 'Panel setup.'
        Require ((Read-RemoteProfiles)['shop'].framework -ceq 'carbon') 'Setup framework.'
        Require ((Start-Setup @('1','vps2','vps.example.com','admin','','','n')) -eq 0 -and -not $script:setupTest -and (Read-RemoteProfiles)['vps2'].port -eq 22) 'Linux setup.'
        $null = Start-Setup @('2','office2','h.example.com','DOMAIN\me','2200','C:\Users\a\RustServer','n')
        Require ((Read-RemoteProfiles)['office2'].root -ceq 'C:\Users\a\RustServer') 'Windows setup.'
        function Read-PanelKey { return 'bad' }
        $script:setupAnswers.Clear(); foreach ($line in '3','nokey','https://panel.example.com','1a7ce997','','n') { $script:setupAnswers.Enqueue($line) }
        $said = ''; try { $null = Start-RemoteSetup 6>$null } catch { $said = $_.Exception.Message }
        Require ($said.Contains('saved without a key. Run: key nokey')) "Key failure text: $said"
        Remove-RemoteProfile 'nokey'
        function Read-PanelKey { return $key }
        foreach ($given in @(@('9'),@('1','Bad Name','h','a','','','n'),@('1','x','h h','a','','','n'),@('3','p2','http://panel.example.com','1a7ce997','','n'),@('3','p3','https://panel.example.com','1a7ce997','x','n'),@('1','setup','h','a','','','n'))) {
            Reject { $null = Start-Setup $given }
        }
        Require (@((Read-RemoteProfiles).Keys | Sort-Object) -join ',' -ceq 'office,office2,panel,shop,vps,vps2') "Setup left profiles: $((Read-RemoteProfiles).Keys -join ',')"
        Remove-Item Function:\Read-Host, Function:\Read-PanelKey
        ${function:Invoke-RemoteAction} = $realAction
        function Read-Host { param($Prompt) return $script:answers.Dequeue() }
        # Plugin files go only to the plugin folder of the framework, only as checked text.
        Reject { Add-RemoteProfile 'bad' 'pterodactyl' @{url='https://panel.example.com'; server='1a7ce997'; framework='../x'} }
        Add-RemoteProfile carbonp pterodactyl @{url='https://panel.example.com'; server='1a7ce997'; framework='carbon'}
        Set-RemoteKey 'carbonp' $key
        Require ((Read-RemoteProfiles)['panel'].framework -ceq 'oxide') 'Default framework.'
        $script:panel = @()
        $item = { param($n,$s,$f) [pscustomobject]@{attributes=[pscustomobject]@{name=$n; size=$s; is_file=$f}} }
        $script:answer = [pscustomobject]@{data=@((& $item 'Mine.cs' 13 $true),(& $item 'x y.cs' 1 $true),(& $item 'data' 0 $false))}
        $shown = Invoke-RemoteAction 'carbonp' 'plugins' @() 6>&1 | Out-String
        Require ($shown.Contains('Mine.cs | 13 bytes') -and -not $shown.Contains('x y') -and $script:panel[0][1] -ceq '/servers/1a7ce997/files/list?directory=%2Fcarbon%2Fplugins') "Plugin list: $shown"
        $mine = Join-Path $env:RUST_REMOTE_HOME 'Mine.cs'
        Set-Content -LiteralPath $mine -Value 'class Mine {}' -NoNewline
        $script:answers.Enqueue('no'); Reject { Invoke-RemoteAction 'carbonp' 'plugin-put' @($mine) }
        Require ($script:panel.Count -eq 1) 'Plugin sent without the phrase.'
        $script:answers.Enqueue('CHANGE carbonp'); $null = Invoke-RemoteAction 'carbonp' 'plugin-put' @($mine) 6>$null
        Require ($script:panel[1][1] -ceq '/servers/1a7ce997/files/write?file=%2Fcarbon%2Fplugins%2FMine.cs' -and [Text.Encoding]::UTF8.GetString($script:panel[1][3]) -ceq 'class Mine {}') 'Plugin write.'
        $script:answers.Enqueue('CHANGE carbonp'); $null = Invoke-RemoteAction 'carbonp' 'plugin-delete' @('Mine.cs') 6>$null
        Require ($script:panel[2][1] -ceq '/servers/1a7ce997/files/delete' -and $script:panel[2][2].root -ceq '/carbon/plugins' -and $script:panel[2][2].files[0] -ceq 'Mine.cs') 'Plugin delete.'
        $count = $script:panel.Count
        $odd = @{Bad='Bad.cs'; Big='Big.cs'; Empty='Empty.cs'; Wrong='notes.txt'}
        [IO.File]::WriteAllBytes((Join-Path $env:RUST_REMOTE_HOME 'Bad.cs'),[byte[]](0xff,0xfe))
        [IO.File]::WriteAllBytes((Join-Path $env:RUST_REMOTE_HOME 'Big.cs'),[byte[]]::new(1MB + 1))
        [IO.File]::WriteAllBytes((Join-Path $env:RUST_REMOTE_HOME 'Empty.cs'),[byte[]]::new(0))
        Set-Content -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'notes.txt') -Value 'x'
        foreach ($file in @($odd.Values | ForEach-Object { Join-Path $env:RUST_REMOTE_HOME $_ }) + @($env:RUST_REMOTE_HOME,(Join-Path $env:RUST_REMOTE_HOME 'Gone.cs'),'..\..\x\Mine.cs')) {
            $script:answers.Enqueue('CHANGE carbonp'); Reject { Invoke-RemoteAction 'carbonp' 'plugin-put' @($file) }
        }
        $script:answers.Enqueue('CHANGE carbonp'); Reject { Invoke-RemoteAction 'carbonp' 'plugin-put' @() }
        foreach ($words in @('../Mine.cs'),@('a/b.cs'),@('Mine.CS'),@('Mine.cs','Other.cs'),@(),@('.cs'),@(('x' * 70) + '.cs')) {
            $script:answers.Enqueue('CHANGE carbonp'); Reject { Invoke-RemoteAction 'carbonp' 'plugin-delete' $words }
        }
        Require ($script:panel.Count -eq $count) 'A refused plugin file was sent.'
        # Files and backups through the panel: reads ask nothing, a restore needs its own phrase, and nothing is sent when refused.
        $realReceive = ${function:Receive-SignedFile}
        $script:received = @()
        function Receive-SignedFile([string]$Url,[long]$Limit,[string]$Folder,[string]$FileName) { $script:received += ,@($Url,$Limit,$FileName); return [pscustomobject]@{Path="$Folder\$FileName"; Size=12; Hash=('ab' * 32)} }
        $uuid = '0a1b2c3d-1111-2222-3333-444455556666'
        $script:answer = [pscustomobject]@{data=@([pscustomobject]@{attributes=[pscustomobject]@{name='cfg'; size=0; is_file=$false}},[pscustomobject]@{attributes=[pscustomobject]@{name='users.cfg'; size=5; is_file=$true}})}
        $shown = Invoke-PanelAction (Read-RemoteProfiles)['panel'] 'panel' 'files' @('/server/rust')
        Require ($shown.Contains('cfg/ | 0 bytes') -and $script:panel[-1][1] -ceq '/servers/1a7ce997/files/list?directory=%2Fserver%2Frust') 'File list.'
        $script:answer = [pscustomobject]@{attributes=[pscustomobject]@{url='https://node.example.com/d?token=abc'}}
        $script:answers.Clear()
        $null = Invoke-RemoteAction 'panel' 'download' @('/server/rust/cfg/users.cfg') 6>$null
        Require ($script:received[-1][2] -ceq 'users.cfg' -and $script:received[-1][1] -eq 64MB) 'Download.'
        $null = Invoke-RemoteAction 'panel' 'backup-download' @($uuid) 6>$null
        Require ($script:received[-1][2] -ceq "backup-$uuid.tar.gz" -and $script:received[-1][1] -eq 4GB) 'Backup download.'
        $count = $script:panel.Count
        foreach ($case in @(@('files','relative'),@('files','/a/../b'),@('files','/a b'),@('download','/'),@('download'),@('backup-download','nope'),@('backup-restore'))) {
            Reject { Invoke-RemoteAction 'panel' $case[0] @($case | Select-Object -Skip 1) }
        }
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE panel')
        Reject { Invoke-RemoteAction 'panel' 'backup-restore' @($uuid) }
        Require ($script:panel.Count -eq $count) 'A refused file action was sent.'
        $script:answer = $null
        $script:answers.Clear(); $script:answers.Enqueue("RESTORE $uuid")
        $null = Invoke-RemoteAction 'panel' 'backup-restore' @($uuid) 6>$null
        Require ($script:panel[-1][1] -ceq "/servers/1a7ce997/backups/$uuid/restore" -and $script:panel[-1][2].truncate -eq $false) 'Restore request.'
        # A host that only offers SFTP: checked profile, only file commands, nothing run there.
        foreach ($bad in @(@{host='files.example.com'; user='a b'},@{host='files.example.com'; user='rust'; root='relative'},@{host='files.example.com'; user='rust'; root='/a/../b'},@{host='files.example.com'; user='rust'; root='/a b'})) { Reject { Get-RemoteProfile 'sftp' $bad } }
        $sf = Get-RemoteProfile 'sftp' @{host='files.example.com'; user='rust.1a2b'; port='2022'; root='/home/rust/server'; framework='carbon'}
        Add-RemoteProfile files sftp @{host='files.example.com'; user='rust.1a2b'; port='2022'; root='/home/rust/server'; framework='carbon'}
        $jail = Get-RemoteProfile 'sftp' @{host='files.example.com'; user='rust'}
        Require ($sf.root -ceq '/home/rust/server' -and $jail.root -ceq '/' -and $jail.framework -ceq 'oxide' -and $sf.port -eq 2022) 'Sftp profile.'
        $realSftp = ${function:Invoke-Sftp}
        $script:sent = @()
        function Invoke-Sftp($Profile,[string[]]$Commands,[string]$Folder) {
            $script:sent += ,@($Commands,$Folder)
            if ($Commands[0] -like 'ls -l "/home/rust/server/server/cfg/users.cfg"') { return "-rw-r--r--    1 rust rust     5 Dec 15 08:00 /home/rust/server/server/cfg/users.cfg`n" }
            if ($Commands[0] -like 'get *') { [IO.File]::WriteAllBytes((Join-Path $Folder ($Commands[0].Split('"')[3])),[Text.Encoding]::ASCII.GetBytes('hello')); return '' }
            return "drwxr-xr-x    2 rust rust  4096 Dec 15 08:00 cfg`n-rw-r--r--    1 rust rust    13 Dec 15 08:00 Mine.cs`n-rw-r--r--    1 rust rust     5 Dec 15 2025 My Plugin.cs`n"
        }
        Require ((Invoke-PanelSftp $sf 'files' 'files' @()).Contains('cfg/ | 4096 bytes') -and $script:sent[-1][0][0] -ceq 'ls -l "/home/rust/server/"') 'Sftp files.'
        Require ((Invoke-PanelSftp $sf 'files' 'plugins' @()) -ceq 'Mine.cs | 13 bytes' -and $script:sent[-1][0][0] -ceq 'ls -l "/home/rust/server/carbon/plugins"') 'Sftp plugins.'
        $got = Invoke-PanelSftp $sf 'files' 'download' @('/server/cfg/users.cfg')
        Require ($got.Contains('Saved 5 bytes') -and $got.Contains('2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824')) 'Sftp download.'
        $good = Join-Path $env:RUST_REMOTE_HOME 'Mine.cs'; [IO.File]::WriteAllText($good,'class Mine {}')
        $script:answers.Clear(); $script:answers.Enqueue('no')
        Reject { Invoke-RemoteAction 'files' 'plugin-put' @($good) }
        $count = $script:sent.Count
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE files')
        $null = Invoke-RemoteAction 'files' 'plugin-put' @($good) 6>$null
        Require ($script:sent[$count][0][0] -ceq 'put "payload" "/home/rust/server/carbon/plugins/Mine.cs"' -and -not (Get-ChildItem -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'sftp-stage'))) 'Sftp put.'
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE files')
        $null = Invoke-RemoteAction 'files' 'plugin-delete' @('Mine.cs') 6>$null
        Require ($script:sent[-1][0][0] -ceq 'rm "/home/rust/server/carbon/plugins/Mine.cs"') 'Sftp delete.'
        $count = $script:sent.Count
        foreach ($case in @(@('files','relative'),@('files','/a/../b'),@('files','/a"b'),@('download','/'),@('download'),@('plugin-delete','../x.cs'),@('plugin-put'),@('start'),@('status'),@('console'),@('backup'),@('restart'))) {
            $script:answers.Clear(); $script:answers.Enqueue('CHANGE files')
            Reject { Invoke-RemoteAction 'files' $case[0] @($case | Select-Object -Skip 1) }
        }
        Require ($script:sent.Count -eq $count) 'A refused sftp action was sent.'
        # Upload keeps a copy of the file it replaces, and sends nothing when it cannot tell what is there.
        $cfg = Join-Path $env:RUST_REMOTE_HOME 'users.cfg'; [IO.File]::WriteAllText($cfg,'new')
        function Invoke-Sftp($Profile,[string[]]$Commands,[string]$Folder) {
            $script:sent += ,@($Commands,$Folder)
            if ($Commands[0] -like 'get *') { [IO.File]::WriteAllBytes((Join-Path $Folder ($Commands[0].Split('"')[3])),[Text.Encoding]::ASCII.GetBytes('old')); return '' }
            if ($Commands[0] -notlike 'ls *') { return '' }
            $asked = $Commands[0].Split('"')[1]
            if ($asked.EndsWith('users.cfg') -and $script:missing) { throw "Can't ls: `"$asked`" not found." }
            return $script:listing
        }
        $row = "-rw-r--r--    1 rust rust     3 Dec 15 08:00 "
        Require (@(Get-SftpEntries "-rw-rw-r--    ? 1000     1000     4 Dec 31 02:29 /srv/cfg/f.cfg")[0].Size -eq 4) 'OpenSSH listing with ? link count.'
        $script:listing = "$($row)users.cfg`n"; $script:missing = $false
        Remove-Item -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'downloads') -Recurse -Force -ErrorAction SilentlyContinue
        $count = $script:sent.Count
        $sentUp = Invoke-PanelSftp $sf 'files' 'upload' @($cfg,'/server/cfg/users.cfg')
        $verbs = @($script:sent[$count..($script:sent.Count - 1)] | ForEach-Object { $_[0][0].Split(' ')[0] }) -join ' '
        Require ($verbs -ceq 'ls ls get put' -and $sentUp.Contains('is saved as') -and -not (Get-ChildItem -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'sftp-stage'))) "Sftp upload: $verbs"
        foreach ($case in @(@("$($row)Users.cfg`n",$true),@("$($row)users.cfg.`n",$true),@("users.cfg`n",$true),@("$($row)users.cfg`n",$true),@('',$false),
                @("lrwxrwxrwx    1 rust rust     9 Dec 15 08:00 users.cfg -> /etc/x`n",$false),@("-rw-r--r--    1 rust rust     3 15 dec 08:00 users.cfg`n",$false))) {
            $script:listing = $case[0]; $script:missing = $case[1]; $count = $script:sent.Count
            Reject { Invoke-PanelSftp $sf 'files' 'upload' @($cfg,'/server/cfg/users.cfg') }
            Require (-not @($script:sent | Select-Object -Skip $count | Where-Object { $_[0][0] -like 'put *' }).Count) "Sftp upload sent over: $($case[0])"
        }
        $count = $script:sent.Count
        foreach ($path in '/server/.env','/server/','/','/a/../b') { Reject { Invoke-PanelSftp $sf 'files' 'upload' @($cfg,$path) } }
        Require ($script:sent.Count -eq $count) 'A refused upload reached the host.'
        ${function:Invoke-Sftp} = $realSftp
        # AMP: signs in per command, never stores the password, logs out, asks the typed phrase before the password.
        foreach ($bad in @(@{url='http://amp.example.com'; user='admin'},@{url='https://amp.example.com/x'; user='admin'},@{url='https://amp.example.com'; user='a b'},@{url='https://amp.example.com'; user='admin'; instance='../x'})) { Reject { Get-RemoteProfile 'amp' $bad } }
        Add-RemoteProfile amp1 amp @{url='https://amp.example.com:8080'; user='admin'; instance='1a2b3c4d-1111'}
        Require ((Get-Content -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'remote.json') -Raw) -notmatch 'password') 'AMP profile stores a password.'
        $realAmp = ${function:Invoke-AmpCall}; $realPwd = ${function:Read-AmpPassword}
        $script:calls = @(); $script:asked = 0
        function Read-AmpPassword([string]$User) { $script:asked++; return 'pw' }
        function Invoke-AmpCall($Profile,[string]$Path,$Body) {
            $script:calls += ,@($Path,$Body)
            switch ($Path) {
                'Core/Login' { return [pscustomobject]@{success=$true; sessionID='abcd1234-5678'} }
                'Core/GetStatus' { return [pscustomobject]@{State=20; Metrics=[pscustomobject]@{'CPU Usage'=[pscustomobject]@{RawValue=12}; 'Active Users'=[pscustomobject]@{RawValue=3}}} }
                'LocalFileBackupPlugin/GetBackups' { return @([pscustomobject]@{Title='one'; Id='x-1'}) }
                default { return [pscustomobject]@{} }
            }
        }
        $ampProfile = (Read-RemoteProfiles)['amp1']
        Require ((Invoke-Amp $ampProfile 'amp1' 'status' @() 'pw') -ceq 'Ready | cpu usage 12 | active users 3') 'AMP status.'
        Require ($script:calls[0][0] -ceq 'Core/Login' -and $script:calls[0][1].username -ceq 'admin' -and $script:calls[-1][0] -ceq 'Core/Logout') 'AMP login or logout.'
        Require ((Invoke-Amp $ampProfile 'amp1' 'backups' @() 'pw') -ceq 'one | x-1') 'AMP backups.'
        $script:calls = @()
        $null = Invoke-Amp $ampProfile 'amp1' 'restart' @() 'pw'
        Require (($script:calls | ForEach-Object { $_[0] }) -join ',' -ceq 'Core/Login,Core/Restart,Core/Logout') 'AMP restart calls.'
        $script:answers.Clear(); $script:answers.Enqueue('no'); $script:asked = 0
        Reject { Invoke-RemoteAction 'amp1' 'restart' @() }
        Require ($script:asked -eq 0) 'The password was asked before the phrase.'
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE amp1'); $script:calls = @()
        $null = Invoke-RemoteAction 'amp1' 'restart' @() 6>$null
        Require ($script:asked -eq 1 -and $script:calls[1][0] -ceq 'Core/Restart') 'AMP restart through run.'
        $script:asked = 0; $script:answers.Clear()
        $null = Invoke-RemoteAction 'amp1' 'status' @() 6>$null
        Require ($script:asked -eq 1) 'AMP status through run.'
        $script:asked = 0
        foreach ($action in 'files','download','wipe','backup-restore','plugins') { $script:answers.Clear(); $script:answers.Enqueue('CHANGE amp1'); Reject { Invoke-RemoteAction 'amp1' $action @() } }
        Require ($script:asked -eq 0) 'A refused AMP action asked for the password.'
        ${function:Invoke-AmpCall} = $realAmp; ${function:Read-AmpPassword} = $realPwd
        # The menu offers only what a profile can do and goes through Invoke-RemoteAction.
        $names = @((Read-RemoteProfiles).Keys | Sort-Object)
        $fi = [string]([array]::IndexOf($names,'files') + 1); $vi = [string]([array]::IndexOf($names,'vps') + 1)
        Require ($fi -ne '0' -and $vi -ne '0') 'Menu test profiles missing.'
        Reject { $null = Get-RemoteProfile 'sftp' @{host='h.example.com'; user='rust'}; Add-RemoteProfile menu sftp @{host='h.example.com'; user='rust'} }
        $realRun = ${function:Invoke-RemoteAction}
        $script:seen = @()
        function Invoke-RemoteAction([string]$Name,[string]$Action,[string[]]$Words) { $script:seen += ,@($Name,$Action,($Words -join ' ')); return 0 }
        $script:answers.Clear()
        foreach ($line in @('99',$fi,'x','2','/server','','b',$fi,'1','','','b',$vi,'b','q')) { $script:answers.Enqueue($line) }
        $menuText = Show-RemoteMenu 6>&1 | Out-String
        Require ($script:seen.Count -eq 2 -and $script:seen[0][0] -ceq 'files' -and $script:seen[0][1] -ceq 'files' -and $script:seen[0][2] -ceq '/server' -and $script:seen[1][1] -ceq 'download') "Menu actions: $($script:seen | ForEach-Object { $_ -join ',' })"
        Require ($menuText.Contains('Choose one of the numbers, S or Q.') -and $menuText.Contains('Choose one of the numbers or B.') -and $menuText.Contains('List a folder')) 'Menu text.'
        $sftpPart = ($menuText -split 'Remote servers')[2]
        Require ($sftpPart.Contains('Send a plugin file  (asks you to confirm)') -and -not $sftpPart.Contains('List plugin files  (asks') -and -not $sftpPart.Contains('Start the server') -and $menuText.Contains('Start the server  (asks you to confirm)')) 'Menu confirm markers.'
        ${function:Invoke-RemoteAction} = $realRun
        $script:answers.Clear()
        ${function:Receive-SignedFile} = $realReceive
        foreach ($address in 'http://node.example.com/x','https://u:p@node.example.com/x','ftp://node.example.com/x') { Reject { Receive-SignedFile $address 100 $env:RUST_REMOTE_HOME 'f' } }
        $script:answers.Clear()
        $script:answers.Clear()
        $script:answer = $null
        $log = Get-Content -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'remote-audit.log') -Raw
        Require ($log.Contains('"action":"restart"') -and -not $log.Contains($key) -and -not $log.Contains('hello')) 'Audit content.'
        # Capabilities are found by reading only, and say what is missing and why.
        $script:server = [pscustomobject]@{attributes=[pscustomobject]@{feature_limits=[pscustomobject]@{backups=0}}
            meta=[pscustomobject]@{is_server_owner=$false; user_permissions=@('control.start','file.read','backup.read','backup.create')}}
        function Invoke-PanelRequest($Profile,[string]$Name,[string]$Method,[string]$Path,$Body,[byte[]]$Raw) {
            $script:panel += ,@($Method,$Path,$Body,$Raw)
            if ($Path.Contains('oxide')) { throw 'The panel answered 404. Nothing was changed.' }
            if ($Path -ceq '/servers/1a7ce997') { return $script:server }
            return [pscustomobject]@{data=@()}
        }
        $count = $script:panel.Count
        $shown = Invoke-RemoteAction 'panel' 'capabilities' @() 6>&1 | Out-String
        Require (-not @($script:panel | Select-Object -Skip $count | Where-Object { $_[0] -cne 'GET' }).Count) 'Capabilities changed something.'
        Require ($shown.Contains('Available: backups, files, start, status') -and $shown.Contains('the key lacks control.stop') -and $shown.Contains('the panel allows this server no backups') -and $shown.Contains('/oxide/plugins could not be listed')) "Panel capabilities: $shown"
        $script:sshAnswer = [pscustomobject]@{Code=0; Err=''; Out="manager=present`nPRODUCT = 'WildCat Studio | Rust Server Installer | 2.1.0-alpha.2'`nMANAGER_REVISION = 15`nsudo=ok`n"}
        function Invoke-SshRead([string[]]$Arguments) { $script:sshArguments = $Arguments; return $script:sshAnswer }
        $shown = Get-SshCapabilities (Read-RemoteProfiles)['vps'] 'vps'
        Require ($shown.Contains('version 2.1.0-alpha.2, revision 15') -and $shown.Contains('Available: backup') -and $script:sshArguments -ccontains 'BatchMode=yes' -and $script:sshArguments -ccontains 'ForwardAgent=no' -and $script:sshArguments -cnotcontains '-t') "Linux capabilities: $shown"
        $script:sshAnswer = [pscustomobject]@{Code=0; Err=''; Out="manager=present`r`n`$Product = 'A | B | 2.0.0'`r`n`$ManagementRevision = 15`r`n"}
        Require ((Get-SshCapabilities (Read-RemoteProfiles)['office'] 'office').Contains('version 2.0.0, revision 15')) 'Windows capabilities.'
        $probe = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($script:sshArguments[-1].Split(' ')[-1]))
        Require ($probe.Contains("`$m='C:\Users\a\AppData\Local\Rust Server\management'") -and $probe -cnotmatch 'Set-|Remove-|New-') 'Windows probe.'
        $script:sshAnswer = [pscustomobject]@{Code=255; Out=''; Err="Permission denied (publickey).$([char]27)[2J"}
        $shown = Get-SshCapabilities (Read-RemoteProfiles)['vps'] 'vps'
        Require ($shown.Contains('Permission denied') -and $shown.Contains('Unknown: backup') -and -not $shown.Contains([string][char]27)) 'Refused sign-in.'
        function Invoke-Sftp($Profile,[string[]]$Commands,[string]$Folder) {
            if ($Commands[0].Contains('plugins')) { throw (New-Object IO.IOException('stat: No such file or directory.')) }
            return ''
        }
        $shown = Get-SftpCapabilities (Read-RemoteProfiles)['files'] 'files'
        Require ($shown.Contains('Available: download, files') -and $shown.Contains('there is no folder') -and $shown.Contains('Unknown: upload')) "Sftp capabilities: $shown"
        # A transfer that stops part way is noted, and checked before anything is changed again.
        $script:hostData = $null; $script:cut = $true
        function Invoke-Sftp($Profile,[string[]]$Commands,[string]$Folder) {
            $words = $Commands[0].Split('"')
            if ($words[0] -ceq 'put ') {
                $data = [IO.File]::ReadAllBytes((Join-Path $Folder $words[1]))
                $script:hostData = if ($script:cut) { [byte[]]$data[0..1] } else { $data }
                if ($script:cut) { throw (New-Object IO.IOException('The host did not finish in time. What happened there is not known.')) }
                return ''
            }
            if ($words[0] -ceq 'get ') { [IO.File]::WriteAllBytes((Join-Path $Folder $words[3]),$script:hostData); return '' }
            if ($null -eq $script:hostData) {
                if ($words[1].EndsWith('users.cfg')) { throw "Can't ls: `"$($words[1])`" not found." }
                return ''
            }
            return "-rw-r--r--    1 r r $($script:hostData.Length) Dec 15 08:00 $($words[1].TrimEnd('/') -replace '/users\.cfg$','')/users.cfg`n"
        }
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE files')
        Reject { Invoke-RemoteAction 'files' 'upload' @($cfg,'/cfg/users.cfg') }
        Require ((Get-RemotePending 'files').path -ceq '/cfg/users.cfg') 'Partial transfer not noted.'
        $shown = Invoke-RemoteAction 'files' 'recheck' @() 6>&1 | Out-String
        Require ($shown.Contains('has 2 bytes, not the 3') -and (Get-RemotePending 'files')) "Recheck: $shown"
        $script:answers.Clear(); $script:answers.Enqueue('no')
        Reject { Invoke-RemoteAction 'files' 'upload' @($cfg,'/cfg/users.cfg') 6>$null }
        Require ([bool](Get-RemotePending 'files')) 'Note lost on cancel.'
        $script:hostData = [IO.File]::ReadAllBytes($cfg)
        $shown = Invoke-RemoteAction 'files' 'recheck' @() 6>&1 | Out-String
        Require ($shown.Contains('the change happened') -and -not (Get-RemotePending 'files')) "Recheck settled: $shown"
        # An answer that never came is noted; a refusal is not.
        function Invoke-PanelRequest($Profile,[string]$Name,[string]$Method,[string]$Path,$Body,[byte[]]$Raw) {
            if ($Method -ceq 'GET') { throw 'The panel could not be reached.' }
            throw $script:failure
        }
        $script:failure = New-Object IO.IOException('The panel could not be reached. The change may still have happened. Check status.')
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE panel')
        Reject { Invoke-RemoteAction 'panel' 'stop' @() }
        Require ((Get-RemotePending 'panel').action -ceq 'stop') 'Timeout not noted.'
        $script:failure = 'The panel answered 403. Check the key and its rights.'
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE panel')
        Reject { Invoke-RemoteAction 'panel' 'start' @() 6>$null }
        Require ((Get-RemotePending 'panel').action -ceq 'stop') 'Earlier note lost.'
        Set-RemotePending 'panel' $null
        $script:answers.Clear(); $script:answers.Enqueue('CHANGE panel')
        Reject { Invoke-RemoteAction 'panel' 'start' @() }
        Require (-not (Get-RemotePending 'panel')) 'A refusal was noted.'
        # A panel copy of another size than listed, and odd listings, stop the upload.
        $script:entry = [pscustomobject]@{name='users.cfg'; is_file=$true; size=9}
        $script:methods = @()
        function Invoke-PanelRequest($Profile,[string]$Name,[string]$Method,[string]$Path,$Body,[byte[]]$Raw) {
            $script:methods += $Method
            if ($Path.Contains('/files/list')) { return [pscustomobject]@{data=@([pscustomobject]@{attributes=$script:entry})} }
            return [pscustomobject]@{attributes=[pscustomobject]@{url='https://node.example.com/once'}}
        }
        $realReceive2 = ${function:Receive-SignedFile}
        function Receive-SignedFile($Url,$Limit,$Folder,$FileName) { return [pscustomobject]@{Path='copy'; Size=3; Hash='x'; Checked=$false} }
        $panelProfile = (Read-RemoteProfiles)['panel']
        foreach ($size in 9,'9',$null,-1) {
            $script:entry.size = $size
            Reject { Invoke-PanelFiles $panelProfile 'panel' 'upload' @($cfg,'/cfg/users.cfg') }
        }
        Require ($script:methods -cnotcontains 'POST') 'Uploaded over an untrusted copy.'
        Require ((Invoke-PanelFiles $panelProfile 'panel' 'download' @('/cfg/users.cfg')).Contains('could not be checked')) 'Unchecked download not said.'
        ${function:Receive-SignedFile} = $realReceive2
        # Text from the other side cannot drive the window.
        $e = [string][char]27
        $script:entry = [pscustomobject]@{uuid="a$e[2J"; name="b$e]0;t$([char]7)"; bytes=1; size=1; is_file=$true}
        foreach ($action in 'files','backups') { Require ((Invoke-PanelAction $panelProfile 'panel' $action @()) -cnotmatch '[\x1b\x07]') "Escapes shown by $action." }
        $state = @{Held=''}
        Require ((Get-ScreenText "ok$e[3" $state) -ceq 'ok') 'Cut sequence.'
        Require ((Get-ScreenText "1mred$e[0m`r`n`ttab$e[6n$e[2;5H$e]52;c;x" $state) -ceq "$e[31mred$e[0m`r`n`ttab$e[2;5H") 'Screen filter.'
        Require ((Get-ScreenText "y$([char]7)z$([char]7)$([char]0x9b)q" $state) -ceq 'zq') 'Clipboard sequence.'
        foreach ($opener in ']','P','X','^','_') {
            $state = @{Held=''}
            $seen = (Get-ScreenText "a$e$($opener)junk" $state) + (Get-ScreenText " more`r`nPassword: " $state)
            Require ($seen.EndsWith("`r`nPassword: ") -and -not $seen.Contains($e)) 'Output held back.'
        }
        # An SSH listing neither settles nor replaces a note; upload needs the right to read what it replaces.
        $realSsh = ${function:Invoke-Ssh}
        function Invoke-Ssh([string[]]$Arguments) { return 0 }
        Set-RemotePending 'vps' ([ordered]@{action='update'; time=(Get-Now)})
        $script:answers.Clear(); $script:answers.Enqueue('RETRY vps')
        $null = Invoke-RemoteAction 'vps' 'plugins' @() 6>$null
        Require ((Get-RemotePending 'vps').action -ceq 'update') 'A listing dropped the note.'
        Set-RemotePending 'vps' $null
        ${function:Invoke-Ssh} = $realSsh
        Require ($PanelPermission['upload'] -ccontains 'file.read-content') 'Upload permissions.'
        # A stopped transfer takes the program's own child with it, and nothing else.
        $parent = Start-Process $env:ComSpec -ArgumentList '/c','ping -n 60 127.0.0.1 >nul' -PassThru -WindowStyle Hidden
        $children = @()
        for ($i = 0; $i -lt 50 -and -not $children.Count; $i++) { Start-Sleep -Milliseconds 100; $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($parent.Id) AND Name='PING.EXE'") }
        Stop-OwnProcess $parent
        Require ($children.Count -eq 1 -and $parent.HasExited -and -not (Get-Process -Id $children[0].ProcessId -ErrorAction SilentlyContinue)) 'A child process was left running.'
        # The real argument line and process start, with a command shell as the stand-in program.
        Require ((ConvertTo-ArgumentLine @('-p','22','a b','say "hi"')) -ceq '-p 22 "a b" "say \"hi\""') 'Argument line.'
        Require ((Invoke-Ssh @('/c','exit 3') $env:ComSpec) -eq 3) 'Real child exit code.'
        # An SSH failure is reported as unknown; other exit codes are passed on.
        function Invoke-Ssh([string[]]$Arguments) { return $script:exit }
        $script:exit = 3
        Require ((Invoke-RemoteAction 'vps' 'backup' @()) -eq 3) 'Exit code lost.'
        $script:exit = 255
        Reject { Invoke-RemoteAction 'vps' 'restart' @() }
        Require ((Get-Content -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'remote-audit.log') | Select-Object -Last 1).Contains('outcome unknown')) 'Unknown outcome not recorded.'
        Reject { Invoke-RemoteAction 'vps' 'console' @() }
        Remove-RemoteProfile 'panel'
        Require (-not (Test-Path -LiteralPath (Join-Path $env:RUST_REMOTE_HOME 'keys/panel')) -and -not (Read-RemoteProfiles).Contains('panel')) 'Profile or key kept.'
    } finally { Remove-Item -LiteralPath $env:RUST_REMOTE_HOME -Recurse -Force -ErrorAction SilentlyContinue; Remove-Item Env:RUST_REMOTE_HOME }
}
Write-Host 'Remote client checks passed.'

& {
    . "$PSScriptRoot/../windows/Maintenance.ps1"
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing path' }
    function Read-Host { param($Prompt) return 'WIPE map rustserver' }
    function Get-ServerProcess {}
    $root = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    $live = Join-Path $root 'game/server/rustserver'
    $conf = $c.Clone()
    $conf.MapUrl = 'https://maps.example.test/files/island.map'
    try {
        New-Item -ItemType Directory -Path "$live/cfg" | Out-Null
        foreach ($name in @('island.291.sav','island.291.sav.1','other.291.sav','proceduralmap.3500.1337.291.sav')) {
            Set-Content -LiteralPath "$live/$name" -Value 'world'
        }
        Reset-World $conf $live $root 'map' *>$null
        Require (-not (Test-Path -LiteralPath "$live/island.291.sav") -and -not (Test-Path -LiteralPath "$live/island.291.sav.1")) 'Current map save kept.'
        Require ((Test-Path -LiteralPath "$live/other.291.sav") -and (Test-Path -LiteralPath "$live/proceduralmap.3500.1337.291.sav")) 'Wiped another world.'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Custom map wipe scope checks passed.'

& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing file' }
    function Get-ServerProcess {}
    function Read-Host { param($Prompt) return $answer }
    $root = Join-Path $PSScriptRoot ('Upgrade ' + [guid]::NewGuid())
    $mgr = Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1'
    try {
        Install-Launchers $root $mgr
        Require (Test-ManagementCurrent $root $mgr) 'Fresh copy reported stale.'
        if ([Environment]::OSVersion.Platform -ne 'Win32NT') { function Get-OpenLaunchers {} }
        Set-Content -LiteralPath "$root/management/windows/Lifecycle.ps1" -Value 'old'
        Require (-not (Test-ManagementCurrent $root $mgr)) 'Stale copy missed.'
        $answer = 'no'
        Reject { Update-Management $root $mgr 'rustserver' }
        $answer = 'UPGRADE rustserver'
        [IO.File]::WriteAllText("$root/StartServer.bat",'launcher from an older version')
        Update-Management $root $mgr 'rustserver'
        Require (Test-ManagementCurrent $root $mgr) 'Upgrade incomplete.'
        Require ([IO.File]::ReadAllText("$root/StartServer.bat").Contains(' start -InstallRoot')) 'Old launcher not replaced.'
        $kept = @(Get-ChildItem -LiteralPath $root -Recurse -Filter 'StartServer.bat' | Where-Object { $_.Directory.Name -like 'management-previous-*' })
        Require ($kept.Count -eq 1) 'Old launcher not kept.'
        Require (@(Get-ChildItem -LiteralPath $root -Directory -Filter 'management-previous-*').Count -eq 1) 'Old scripts not kept.'
        # A late failure puts back exactly what was there, and an open launcher window blocks the upgrade.
        [IO.File]::WriteAllText("$root/StartServer.bat",'older launcher')
        Remove-Item -LiteralPath "$root/StopServer.bat"
        Set-Content -LiteralPath "$root/management/windows/Lifecycle.ps1" -Value 'old'
        $real = ${function:Install-Launchers}
        function Install-Launchers($Root,$Manager) { & $real $Root $Manager; throw 'late failure' }
        Start-Sleep -Milliseconds 5
        Reject { Update-Management $root $mgr 'rustserver' }
        Require ([IO.File]::ReadAllText("$root/StartServer.bat") -ceq 'older launcher') 'Launcher not restored.'
        Require (-not (Test-Path -LiteralPath "$root/StopServer.bat")) 'New launcher left behind.'
        Require (-not (Test-ManagementCurrent $root $mgr)) 'Old scripts not restored.'
        function Get-OpenLaunchers { 'window' }
        Reject { Update-Management $root $mgr 'rustserver' }
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Management upgrade checks passed.'

& {
    . "$PSScriptRoot/../windows/Config.ps1"
    $base = [pscustomobject]@{Hostname='S'; Description='d'; MaxPlayers=50; Seed=1; WorldSize=3500; Bind='127.0.0.1'; GamePort=28015; QueryPort=28017; RconPort=28016; BackupKeep=0; BackupBeforeStart=$false; MapUrl=''}
    foreach ($case in @(@('radiation','false'),@('stability','false'),@('decayscale','0.5'),@('decayscale','9.99'))) {
        $name = @{radiation='Radiation'; stability='Stability'; decayscale='DecayScale'}[$case[0]]
        Require ((Get-ChangedSettings $base $case[0] $case[1]).$name -ceq $case[1]) "Setting $($case[0]) not stored."
    }
    foreach ($case in @(@('saveinterval','300'),@('radiation','maybe'),@('stability','1'),@('decayscale','10'),@('decayscale','1.234'),@('decayscale','-1'))) {
        Reject { $null = Get-ChangedSettings $base $case[0] $case[1] }
    }
    $set = Get-ChangedSettings $base 'decayscale' '2'
    Require (-not (Get-ChangedSettings $set 'decayscale' $null).PSObject.Properties['DecayScale']) 'Decay speed not returned to the default.'
    $withDecay = $c.Clone(); $withDecay.DecayScale = '2'
    Require ((Get-LaunchLine $withDecay 'C:\x.txt').Contains('"+decay.scale" "2"')) 'Decay speed not passed to the game.'
}
Write-Host 'More game settings checks passed.'

if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
    # The check runner's limits: output and exit codes come back, and a step that never ends is stopped with its children.
    & {
        . "$PSScriptRoot/../tools/limited.ps1"
        $ran = Invoke-Limited 'cmd.exe' @('/c','echo one& echo two 1>&2& exit 3') 60 6>$null
        Require ($ran.ExitCode -eq 3 -and -not $ran.TimedOut -and (@($ran.Lines | ForEach-Object { $_.Trim() } | Sort-Object) -join ',') -ceq 'one,two') "Runner output or exit code: $($ran.Lines -join '|') $($ran.ExitCode)"
        $before = @(Get-Process ping -ErrorAction SilentlyContinue).Count
        $stuck = Invoke-Limited 'cmd.exe' @('/c','ping -n 120 127.0.0.1 >nul') 2 6>$null
        Require ($stuck.TimedOut -and $stuck.ExitCode -eq -1 -and $stuck.Seconds -lt 30) 'A step that never ends was not stopped.'
        Require (@(Get-Process ping -ErrorAction SilentlyContinue).Count -le $before) 'A child of the stopped step is still running.'
        # A child that keeps the output pipe open after its parent ended still counts against the limit.
        $held = Invoke-Limited 'cmd.exe' @('/c','start /b ping -n 9 127.0.0.1 >nul & exit') 2 6>$null
        Require ($held.TimedOut -and $held.Seconds -lt 8) "The limit did not bound an open pipe: $($held.Seconds) s"
        $missing = Invoke-Limited 'no-such-program-here' @() 5 6>$null
        Require ($missing.ExitCode -eq -1 -and -not $missing.TimedOut -and $missing.Lines[0] -like 'The program could not be started*') 'A program that cannot start was not a failure.'
        Enable-KeepAwake; Disable-KeepAwake
    }
    Write-Host 'Check runner limits passed.'
}

if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
    # Compiles the helper and checks that it refuses a process that is not the expected server.
    & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File "$PSScriptRoot/../windows/ConsoleCommand.ps1" -ProcessId $PID -Command 'quit' -ExpectedPath 'C:\not-the-server.exe'
    Require ($LASTEXITCODE -eq 6) 'Console helper accepted the wrong process.'
    # Hosted runners exit with the last native code; this refusal was expected.
    $global:LASTEXITCODE = 0
    Write-Host 'Console helper target check passed.'
    # The launch helper passes a quoted line through unchanged.
    & {
        . "$PSScriptRoot/../windows/Common.ps1"
        . "$PSScriptRoot/../windows/Lifecycle.ps1"
        $dir = Join-Path $PSScriptRoot ('Launch ' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $dir | Out-Null
        try {
            $exe = $env:ComSpec
            $gameDir = $dir
            Start-ServerWindow '/d /c "echo started>"proof file.txt""'
            # A new window can take well over ten seconds on a small or busy computer.
            for ($i=0; $i -lt 300 -and -not (Test-Path -LiteralPath "$dir/proof file.txt"); $i++) { Start-Sleep -Milliseconds 200 }
            Require (Test-Path -LiteralPath "$dir/proof file.txt") 'The launch helper did not start the program.'
            Require (-not $env:WILDCAT_LAUNCH_LINE) 'The launch line was left in the environment.'
            } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
    }
    Write-Host 'Server launch helper check passed.'
    # The server process can take a moment to appear, and may never.
    & {
        . "$PSScriptRoot/../windows/Common.ps1"
        . "$PSScriptRoot/../windows/Lifecycle.ps1"
        function Start-Sleep { param($Milliseconds) }
        $script:looks = 0
        function Get-ServerProcess { $script:looks++; if ($script:looks -ge 3) { return 'server' } }
        Require ((Wait-ServerProcess) -eq 'server') 'A slow start was not found.'
        function Get-ServerProcess {}
        Reject { Wait-ServerProcess }
    }
}

& {
    . "$PSScriptRoot/../windows/Maintenance.ps1"
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing test path' }
    function Get-ServerProcess { if ($running) { return 123 } }
    function Read-Host { throw 'Unexpected prompt' }
    $running = $false
    $root = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString())
    $conf = $c.Clone()
    $conf.InstallRoot = $root
    $live = Join-Path $root 'game/server/rustserver'
    $file = Join-Path $root 'wipe.json'
    $plan = [pscustomobject]@{First='2026-01-31'; Days=0; Last=''; Enabled=$true; Time='04:05'
        Zone=[TimeZoneInfo]::Local.Id; Scope='map'; Identity=$conf.Identity; Seed=$conf.Seed
        Root=$root; Branch=$conf.Branch; WorldSize=$conf.WorldSize}
    $now = [datetime]::new(2026,3,31,4,5,0)
    try {
        New-Item -ItemType Directory -Path "$live/cfg" | Out-Null
        $map = "$live/proceduralmap.3500.1337.291.sav"
        Set-Content -LiteralPath $map -Value 'keep'
        Require (-not (Test-WipeDay $plan ([datetime]::new(2026,2,28)))) 'Short month'
        foreach ($interval in @(7,14,29)) {
            $plan.Days = $interval
            Require (Test-WipeDay $plan ([datetime]::new(2026,1,31).AddDays($interval))) 'Recurrence'
        }
        $plan.Days = 0
        $plan.Scope = 'all'
        Reject { Assert-WipePlan $plan $conf }
        $plan.Scope = 'map'
        Save-WipePlan $plan $file
        Invoke-DueWipe $conf $live ($now.AddMinutes(1))
        Require (Test-Path -LiteralPath $map) 'Missed wipe replayed'
        Invoke-DueWipe $conf $live $now
        Require (-not (Test-Path -LiteralPath $map)) 'Scheduled reset failed'
        Set-Content -LiteralPath $map -Value 'keep'
        Invoke-DueWipe $conf $live $now
        Require (Test-Path -LiteralPath $map) 'Repeated wipe'
        $running = $true
        Reject { Invoke-DueWipe $conf $live ($now.AddMonths(2)) }
        $running = $false
        function New-IdentityBackup { throw 'Backup failed' }
        Reject { Invoke-DueWipe $conf $live ($now.AddMonths(4)) }
        Require (Test-Path -LiteralPath $map) 'Backup or running guard failed'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Offline schedule and failure checks passed.'

if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
    & {
        . "$PSScriptRoot/../windows/Maintenance.ps1"
        function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing test path' }
        function Get-ScheduledTask {}
        function New-ScheduledTaskTrigger([switch]$Daily,$At) { return 'daily' }
        function New-ScheduledTaskPrincipal($UserId,$LogonType,$RunLevel) { Require ($RunLevel -eq 'Limited') 'Task elevation'; return 'limited' }
        function Get-PolicyArgument { '-ExecutionPolicy RemoteSigned ' }
        function New-ScheduledTaskAction($Execute,$Argument) {
            Require ($Argument.StartsWith('-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File ')) 'Task lost the script setting'
            $state.Execute = $Execute
            $state.Argument = $Argument
            Require ($Argument.Contains(' due -InstallRoot "') -and $Argument.Contains($root)) 'Bad task action'
            return 'due'
        }
        function New-ScheduledTaskSettingsSet($MultipleInstances,$ExecutionTimeLimit) { return $MultipleInstances }
        function Register-ScheduledTask($TaskName,$Action,$Principal,$Trigger,$Settings) {
            Require ($Action -eq 'due' -and $Principal -eq 'limited' -and $Settings -eq 'IgnoreNew') 'Bad task'
            $state.Registered = $true
            $state.Name = $TaskName
        }
        function Read-Host($Prompt) { return $answers.Dequeue() }
        $root = Join-Path $PSScriptRoot ('Schedule ' + [guid]::NewGuid())
        $conf = $c.Clone()
        $conf.InstallRoot = $root
        $state = @{Registered=$false}
        $answers = [Collections.Queue]::new()
        $manager = Join-Path $root 'management/Manage-RustServer.ps1'
        $plan = Join-Path $root 'wipe.json'
        try {
            New-Item -ItemType Directory -Path $root | Out-Null
            foreach ($confirmation in @('cancel','SCHEDULE map rustserver')) {
                foreach ($item in @('new','biweekly',(Get-Date).AddDays(1).ToString('yyyy-MM-dd'),'04:15','map',$confirmation)) {
                    $answers.Enqueue($item)
                }
                Set-WipeSchedule $conf $manager
                Require ($state.Registered -eq ($confirmation -ne 'cancel')) 'Unexpected registration'
            }
            Require ((Get-Content -LiteralPath $plan -Raw | ConvertFrom-Json).Enabled) 'Plan inactive'
            $answers.Enqueue('pause')
            $answers.Enqueue('PAUSE')
            Set-WipeSchedule $conf $manager
            Require (-not (Get-Content -LiteralPath $plan -Raw | ConvertFrom-Json).Enabled) 'Plan remained active'
            function Get-ScheduledTask { [pscustomobject]@{TaskName=$state.Name; State='Ready'
                Actions=@([pscustomobject]@{Execute=$state.Execute; Arguments=$state.Argument})} }
            foreach ($arguments in @($state.Argument,$state.Argument.Replace('-ExecutionPolicy RemoteSigned ',''))) {
                $state.Argument = $arguments
                $answers.Enqueue('')
                Set-WipeSchedule $conf $manager
            }
            $state.Argument = $arguments
            foreach ($program in @(Get-KnownTaskPrograms)) {
                $state.Execute = $program
                $answers.Enqueue('')
                Set-WipeSchedule $conf $manager
            }
            $state.Execute = Join-Path $root 'other.exe'
            Reject { Set-WipeSchedule $conf $manager }
            $state.Execute = (Get-Process -Id $PID).Path
            $state.Argument = '-File something-else.ps1'
            Reject { Set-WipeSchedule $conf $manager }
        } finally { Remove-Item -LiteralPath $root -Recurse -Force }
    }
    Write-Host 'Simulated scheduler registration passed.'
}

& {
    . "$PSScriptRoot/../windows/Common.ps1"
    . "$PSScriptRoot/../windows/Interface.ps1"
    $policy = @{}
    function Get-ExecutionPolicy { param([switch]$List)
        foreach ($scope in 'MachinePolicy','UserPolicy','Process','CurrentUser','LocalMachine') {
            $value = if ($policy.ContainsKey($scope)) { $policy[$scope] } else { 'Undefined' }
            [pscustomobject]@{Scope=$scope; ExecutionPolicy=$value}
        }
    }
    $probe = [scriptblock]::Create(((Get-PolicyProbe) -replace '\bexit\b','return'))
    Require ((Get-PolicyArgument) -ceq '-ExecutionPolicy RemoteSigned ') 'Default policy not accommodated.'
    Require ((& $probe) -eq 0) 'Launcher check missed the default.'
    foreach ($scope in 'MachinePolicy','UserPolicy','CurrentUser','LocalMachine') {
        foreach ($value in 'Restricted','AllSigned','RemoteSigned') {
            $policy.Clear(); $policy[$scope] = $value
            Require ((Get-PolicyArgument) -ceq '') "Overrode $scope $value"
            $expected = if ($value -eq 'RemoteSigned') { 1 } else { 3 }
            Require ((& $probe) -eq $expected) "Launcher misread $scope $value"
        }
    }
    $policy.Clear(); $policy.Process = 'RemoteSigned'
    Require ((Get-PolicyArgument) -ceq '-ExecutionPolicy RemoteSigned ') 'Own launcher hid the default from tasks.'
    Require ((& $probe) -ne 0) 'Launcher would override the calling session.'
    Require (@(Get-KnownTaskPrograms) -contains (Get-Process -Id $PID).Path) 'Current PowerShell not accepted.'
    if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
        Require (@(Get-KnownTaskPrograms | Where-Object { $_ -like '*WindowsPowerShell*powershell.exe' }).Count -ge 1 -and
            @(Get-KnownTaskPrograms | Where-Object { $_ -like '*PowerShell\7\pwsh.exe' }).Count -ge 1) 'A PowerShell edition is missing.'
    }
    $known = @(Get-KnownTaskArguments '-File "a.ps1" due')
    $saved = $env:PSExecutionPolicyPreference
    try {
        $env:PSExecutionPolicyPreference = 'RemoteSigned'
        $task = @('powershell','-NoProfile','-NonInteractive')
        $policy.Clear(); Assert-TaskPolicy $task
        foreach ($value in 'Restricted','AllSigned') {
            $policy.Clear(); $policy.LocalMachine = $value
            Reject { Assert-TaskPolicy $task }
            Assert-TaskPolicy @('powershell','-NoProfile')
            $policy.CurrentUser = 'RemoteSigned'; Assert-TaskPolicy $task
        }
    } finally { $env:PSExecutionPolicyPreference = $saved }
    Require ($known.Count -eq 2 -and $known -ccontains '-NoProfile -NonInteractive -File "a.ps1" due') 'Existing tasks stranded.'
    if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
        # The real command the launchers run, under whatever this host has configured.
        Remove-Item Function:Get-ExecutionPolicy
        $chosen = @(Get-ExecutionPolicy -List | Where-Object { $_.ExecutionPolicy -ne 'Undefined' })
        $expected = if (-not $chosen.Count) { 0 } elseif ($chosen[0].ExecutionPolicy -in @('Restricted','AllSigned')) { 3 } else { 1 }
        & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -Command (Get-PolicyProbe)
        Require ($LASTEXITCODE -eq $expected) 'Native policy check disagrees with the host.'
        # Force the default branch in a real launcher and confirm the manager receives the setting.
        $root = Join-Path $PSScriptRoot ('Policy ' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $root | Out-Null
        function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing file.' }
        try {
            Install-Launchers $root (Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1')
            $start = Join-Path $root 'StartServer.bat'
            [IO.File]::WriteAllText($start,[IO.File]::ReadAllText($start).Replace((Get-PolicyProbe),'exit 0'),[Text.Encoding]::ASCII)
            Set-Content -LiteralPath "$root/management/Manage-RustServer.ps1" -Encoding ASCII -Value 'if ($env:PSExecutionPolicyPreference -ne "RemoteSigned") { exit 1 }'
            $said = (& $env:ComSpec /d /c "`"$start`" <nul" | Out-String)
            Require ($LASTEXITCODE -eq 0) 'Launcher did not pass the setting on.'
            Require ($said.Contains('allowed for this window only')) 'The setting was applied silently.'
            $blocked = [IO.File]::ReadAllText($start).Replace('-Command "exit 0"','-Command "exit 3"')
            [IO.File]::WriteAllText($start,$blocked,[Text.Encoding]::ASCII)
            $said = (& $env:ComSpec /d /c "`"$start`" <nul" | Out-String)
            Require ($LASTEXITCODE -ne 0 -and $said.Contains('blocks these scripts')) 'A blocking setting was not explained.'
            $window = Start-Process -FilePath $env:ComSpec -ArgumentList '/d /c "ping -n 30 127.0.0.1 >nul & rem StartServer.bat"' -PassThru -WindowStyle Hidden
            try {
                        Require (@(Get-OpenLaunchers).Count -ge 1) 'Open launcher window not found.'
            } finally { & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $window.Id | Out-Null }
        } finally { Remove-Item -LiteralPath $root -Recurse -Force }
        # The real Start-Installer.bat beside a stand-in installer: announce, pause, then pass the setting on.
        $root = Join-Path $PSScriptRoot ('Setup ' + [guid]::NewGuid())
        New-Item -ItemType Directory -Path "$root/windows" | Out-Null
        try {
            $setup = Join-Path $root 'Start-Installer.bat'
            $text = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot) 'Start-Installer.bat'))
            foreach ($name in 'windows/Common.ps1','Manage-RustServer.ps1') { Set-Content -LiteralPath "$root/$name" -Value '' }
            Set-Content -LiteralPath "$root/Install-RustServer.ps1" -Encoding ASCII -Value '"policy=$env:PSExecutionPolicyPreference"'
            foreach ($case in @(@(0,'allowed for this window only'),@(3,'blocks the installer'))) {
                [IO.File]::WriteAllText($setup,$text.Replace((Get-PolicyProbe),"exit $($case[0])"),[Text.Encoding]::ASCII)
                $said = (& $env:ComSpec /d /c "`"$setup`" <nul" | Out-String)
                Require ($said.Contains($case[1])) "Setup did not explain case $($case[0])."
                Require ($said.Contains('policy=RemoteSigned') -eq ($case[0] -eq 0)) "Setup applied the wrong setting in case $($case[0])."
            }
        } finally { Remove-Item -LiteralPath $root -Recurse -Force }
        $global:LASTEXITCODE = 0
    }
    Write-Host 'Default execution policy tests passed.'
}

& {
    . "$PSScriptRoot/../windows/Common.ps1"
    . "$PSScriptRoot/../windows/Interface.ps1"
    $manifest = [ordered]@{ 'b.txt'='22'; 'A.txt'='11'; cfg=[ordered]@{ 'x & y.cfg'='33' }; empty=[ordered]@{} }
    $stored = '{"empty":{},"cfg":{"x \u0026 y.cfg":"33"},"A.txt":"11","b.txt":"22"}'
    Require (Test-ManifestMatch $stored $manifest) 'Order or escaping changed the result.'
    foreach ($bad in @($stored.Replace('"11"','"12"'),$stored.Replace('"empty":{},',''),$stored.Replace('"b.txt":"22"','"b.txt":"22","c":"1"'))) {
        Require (-not (Test-ManifestMatch $bad $manifest)) "Difference missed: $bad"
    }
    Require (Test-ManifestMatch '{"Keys":"1"}' ([ordered]@{Keys='1'})) 'A single entry or a file named Keys broke the comparison.'
    $setup = Join-Path (Split-Path $PSScriptRoot) 'Start-Installer.bat'
    Require ([IO.File]::ReadAllText($setup).Contains((Get-PolicyProbe))) 'Setup and launchers check the policy differently.'
    $root = Join-Path $PSScriptRoot ('Revision ' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path "$root/management/windows" -Force | Out-Null
    function Test-ManagementCurrent { $false }
    function Get-ServerProcess {}
    try {
        Set-Content -LiteralPath "$root/management/windows/Common.ps1" -Value ('$ManagementRevision = ' + ($ManagementRevision + 1))
        $message = ''
        try { Update-Management $root (Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1') 'rustserver' }
        catch { $message = $_.Exception.Message }
        Require ($message.Contains('newer than this package')) 'Downgrade allowed.'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
    Write-Host 'Manifest and revision tests passed.'
}

# Crash restart: simulated server processes, real state files and the real manager lock.
& {
    . "$PSScriptRoot/../windows/Common.ps1"
    . "$PSScriptRoot/../windows/Interface.ps1"
    . "$PSScriptRoot/../windows/Lifecycle.ps1"
    function Get-ServerProcess { $script:current }
    function Get-CimInstance { param($Filter) }
    function Start-Sleep { param($Seconds,$Milliseconds)
        if ($Seconds) { $script:waited += $Seconds; if ($script:during) { & $script:during } } }
    function New-Fake([int]$Code) {
        $fake = [pscustomobject]@{Id=9; Handle=1; ExitCode=$Code}
        $fake | Add-Member ScriptMethod WaitForExit { param($timeout) $script:current = $null; return $true }
        return $fake
    }
    function Assert-Private($Path) { Require (Test-Path -LiteralPath $Path) 'Missing file.' }
    function Get-FreeBytes($Path) { $script:free }
    function New-IdentityBackup($Root,$Source,$Name) {
        if ($script:backupFails) { throw 'Storage full' }
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $Root "backups/$Name")
        $script:made++
    }
    function Start-Launch([bool]$Unverified,[bool]$SkipBackup) {
        Require ($Unverified -and $SkipBackup) 'A crash restart must not prompt, prune or back up by itself.'
        $script:launches++
        $script:current = New-Fake $script:next
        return $script:current
    }
    function Run-Watch([int]$First,[int]$Then=1) {
        $script:next = $Then; $script:launches = 0; $script:waited = 0; $script:made = 0; $script:current = New-Fake $First
        Remove-Item -Path "$root/crash-restart.log" -Force -ErrorAction Ignore
        Enable-CrashWatch $root
        Invoke-CrashWatch $root 6>$null
    }
    $base = Join-Path ([IO.Path]::GetTempPath()) ('Crash ' + [guid]::NewGuid())
    $root = Join-Path $base 'Server'
    function New-Seen {
        $fake = [pscustomobject]@{Id=9; Handle=1; ExitCode=0}
        $fake | Add-Member ScriptMethod WaitForExit { param($timeout) $script:seen = Test-CrashWatching $root; $script:current = $null; return $true }
        return $fake
    }
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        $script:during = $null
        $script:free = 100GB
        $script:backupFails = $false
        $settings = $c.Clone(); $settings.InstallRoot = $root; $settings.CrashRestart = $true; $settings.BackupBeforeStart = $true
        New-Item -ItemType Directory -Path "$root/game/server/rustserver/cfg" | Out-Null
        Set-Content -LiteralPath "$root/game/RustDedicated.exe" -Value 'program'
        $secret = "$root/game/server/rustserver/cfg/server.cfg"
        New-LocalConfig $secret
        $sound = [IO.File]::ReadAllText($secret)
        Write-JsonFile (Join-Path $root 'server-config.json') $settings
        foreach ($code in 0,-1,-1073741510,1073807364) {
            Run-Watch $code
            Require ($script:launches -eq 0 -and -not (Get-ArmedToken $root)) "Restarted after a deliberate end $code."
        }
        Run-Watch -1073741819
        Require ($script:launches -eq 3 -and $script:waited -eq 130) "Wrong limit or backoff: $($script:launches) after $($script:waited) s."
        Require (-not (Get-ArmedToken $root)) 'Still armed after giving up.'
        $log = Get-Content -Raw -LiteralPath "$root/crash-restart.log"
        Require ($script:made -eq 1 -and $log.Contains('Backed up as ') -and $log.Contains('was made earlier in this run')) "Repeated restarts must back up once: $($script:made)."
        Require ((Get-Content -Raw -LiteralPath "$root/crash-restart.log").Contains('Gave up after 3')) 'Giving up was not recorded.'
        $script:seen = $false; $script:current = New-Seen
        Enable-CrashWatch $root
        Invoke-CrashWatch $root 6>$null
        Require ($script:seen -and -not (Test-CrashWatching $root)) 'A running watch was not recognised, or a finished one still was.'
        Run-Watch 3 -1
        Require ($script:launches -eq 1 -and $script:waited -eq 10) 'Restarted after the administrator quit the restarted server.'
        Require ($script:made -eq 1) 'The first restart did not back up.'
        $script:free = 1GB
        Run-Watch 3
        $log = Get-Content -Raw -LiteralPath "$root/crash-restart.log"
        Require ($script:launches -eq 3 -and $script:made -eq 0 -and $log.Contains('less than 20 GiB') -and
            -not $log.Contains('Backed up') -and -not $log.Contains('made earlier')) "Claimed a backup on a full disk: $log"
        $script:free = 100GB
        $script:backupFails = $true
        Run-Watch 3
        $log = Get-Content -Raw -LiteralPath "$root/crash-restart.log"
        Require ($script:launches -eq 0 -and -not $log.Contains('Backed up') -and -not $log.Contains('made earlier')) "Claimed a failed backup: $log"
        $script:backupFails = $false
        $settings.BackupBeforeStart = $false; Write-JsonFile (Join-Path $root 'server-config.json') $settings
        Run-Watch 3
        $log = Get-Content -Raw -LiteralPath "$root/crash-restart.log"
        Require ($script:launches -eq 3 -and $script:made -eq 0 -and $log -notmatch '(?i)backup|backed up') "Spoke of backups that are off: $log"
        $settings.BackupBeforeStart = $true; Write-JsonFile (Join-Path $root 'server-config.json') $settings
        Add-Content -LiteralPath $secret -Value 'server.hostname "changed"'
        Run-Watch 1
        Require ($script:launches -eq 0 -and (Get-Content -Raw -LiteralPath "$root/crash-restart.log").Contains('Check private server.cfg.')) 'Restarted with a changed server.cfg.'
        [IO.File]::WriteAllText($secret,$sound)

        # An old watch that was waiting cannot cancel what a later start armed.
        Enable-CrashWatch $root
        $old = Get-ArmedToken $root
        $held = [IO.File]::Open("$root/manager.lock",'OpenOrCreate','ReadWrite','None')
        try {
            $script:during = { Enable-CrashWatch $root; $script:newer = Get-ArmedToken $root }
            $null = Invoke-CrashRestart $root $old 6>$null
        } finally { $held.Dispose(); $script:during = $null }
        Require ($script:newer -cne $old -and (Get-ArmedToken $root) -ceq $script:newer) 'An old watch disarmed the new one.'
        Disable-CrashWatch $root $old
        Require ((Get-ArmedToken $root) -ceq $script:newer) 'A stale token disarmed.'
        Disable-CrashWatch $root $script:newer
        Require (-not (Get-ArmedToken $root)) 'The own token did not disarm.'

        # A stop or maintenance during the wait cancels it.
        $script:during = { Disable-CrashWatch $root }
        Run-Watch 1
        Require ($script:launches -eq 0 -and $script:waited -eq 1) 'A cancelled restart ran.'
        $script:during = $null
        $held = [IO.File]::Open("$root/manager.lock",'OpenOrCreate','ReadWrite','None')
        try { Run-Watch 1 } finally { $held.Dispose() }
        Require ($script:launches -eq 0 -and -not (Get-ArmedToken $root)) 'Restarted during maintenance.'
        $settings.CrashRestart = $false; Write-JsonFile (Join-Path $root 'server-config.json') $settings
        Run-Watch 1
        Require ($script:launches -eq 0) 'Restarted although switched off.'
        $settings.CrashRestart = $true; Write-JsonFile (Join-Path $root 'server-config.json') $settings

        # A second watch leaves the first one in charge; a server already gone is not restarted.
        $held = [IO.File]::Open("$root/watch.lock",'OpenOrCreate','ReadWrite','None')
        try {
            Run-Watch 1
            Require ($script:launches -eq 0 -and (Get-ArmedToken $root)) 'Two watches ran.'
            # A watch that does not leave stops the next start, instead of a promise nothing keeps.
            & { function Get-ServerProcess {}; $InstallRoot = $root; $c = $settings
                function Start-Launch { throw 'Launched past a running watch.' }
                Remove-Item -LiteralPath (Get-SessionMarker $root) -ErrorAction SilentlyContinue
                $message = ''
                try { Start-Game 6>$null } catch { $message = $_.Exception.Message }
                Require ($message -like '*watch is still running*') "Started beside a stuck watch: $message" }
            Reject { Stop-CrashWatch $root }
        } finally { $held.Dispose() }
        Enable-CrashWatch $root
        $script:current = $null; $script:launches = 0
        Invoke-CrashWatch $root 6>$null
        Require ($script:launches -eq 0 -and -not (Get-ArmedToken $root)) 'Restarted a server it never saw.'

        # Start arms only when opted in; stop disarms even when there is nothing to stop.
        function Get-ServerProcess {}
        function Start-Launch([bool]$Unverified,[bool]$SkipBackup) { return [pscustomobject]@{Id=1; HasExited=$false} }
        function Test-CrashWatching($Root) { $script:watching }
        $script:watching = $true
        function Test-Listening($Process) { $true }
        function Start-CrashWatch($Root) { $script:watches++ }
        $InstallRoot = $root
        Remove-Item -LiteralPath (Get-SessionMarker $root) -ErrorAction SilentlyContinue
        $script:watches = 0
        $off = $settings.Clone(); $off.CrashRestart = $false
        & { $c = $off; Start-Game 6>$null }
        Require ($script:watches -eq 0 -and -not (Get-ArmedToken $root)) 'Watched without opting in.'
        $said = & { $c = $settings; Start-Game 6>&1 3>&1 } | Out-String
        Require ($script:watches -eq 1 -and (Get-ArmedToken $root) -and $said.Contains('Crash restart is on')) 'Opted in but not watched.'
        Remove-Item -LiteralPath (Get-SessionMarker $root) -ErrorAction SilentlyContinue
        $script:watching = $false
        $said = & { $c = $settings; Start-Game 6>&1 3>&1 } | Out-String
        Require (-not $said.Contains('Crash restart is on') -and $said.Contains('not watching it') -and -not (Get-ArmedToken $root)) "Claimed to watch: $said"
        Require ((Get-CrashRestartState $settings $root $true) -ceq 'on, but NOT watching this run') 'Missing watch not reported.'
        Require ((Get-CrashRestartState $settings $root $false) -ceq 'on, from the next start') 'Stopped state wrong.'
        $script:watching = $true
        Require ((Get-CrashRestartState $settings $root $true) -ceq 'on, watching') 'Watching state wrong.'
        Stop-Game 3>$null 6>$null
        Require (-not (Get-ArmedToken $root)) 'A manager stop left crash restart armed.'

        # Changing the setting needs the phrase, and an older settings file gains the property.
        Remove-Item -LiteralPath (Get-SessionMarker $root) -ErrorAction SilentlyContinue
        $plain = Read-ServerConfig (Join-Path $root 'server-config.json')
        $plain.PSObject.Properties.Remove('CrashRestart')
        function Read-Host { param($Prompt) 'yes' }
        Reject { Set-CrashRestart $plain (Join-Path $root 'server-config.json') $root 6>$null }
        function Read-Host { param($Prompt) 'ENABLE rustserver' }
        Set-CrashRestart $plain (Join-Path $root 'server-config.json') $root 6>$null
        Require ((Read-ServerConfig (Join-Path $root 'server-config.json')).CrashRestart -eq $true) 'Not switched on.'
    } finally { Remove-Item -LiteralPath $base -Recurse -Force }
}
Write-Host 'Crash restart limit, backoff and cancellation checks passed.'

& {
    foreach ($name in 'Common','Interface','Frameworks','Plugins','Diagnostics','Lifecycle','Instances','Doctor') { . "$PSScriptRoot/../windows/$name.ps1" }
    function Assert-Private($Path) {}
    function Get-ServerProcess { [pscustomobject]@{Id=1} }
    function Test-Listening($Process) { $true }
    function Test-CrashWatching($Root) { $script:watching }
    $base = Join-Path ([IO.Path]::GetTempPath()) ('Care ' + [guid]::NewGuid())
    $root = Join-Path $base 'Server'
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        $settings = $c.Clone(); $settings.InstallRoot = $root; $settings.CrashRestart = $true
        Write-JsonFile (Join-Path $root 'server-config.json') $settings
        foreach ($case in @(@($false,'WARN'),@($true,'PASS'))) {
            $script:watching = $case[0]
            $check = @(Get-DoctorChecks $root 'unused' | Where-Object Name -EQ 'Crash restart')
            Require ($check.Count -eq 1 -and $check[0].Status -ceq $case[1]) "Doctor says $($check[0].Status) when watching is $($case[0])."
        }
        $script:watching = $false
        $shown = Show-Dashboard (Read-ServerConfig (Join-Path $root 'server-config.json')) $root 6>&1 | Out-String
        Require ($shown.Contains('NOT watching')) "Dashboard hides the missing watch: $shown"
    } finally { Remove-Item -LiteralPath $base -Recurse -Force }
}
Write-Host 'Crash restart status reporting checks passed.'

# An ended or ending process stays listed without its path for a while. That is not a running server
# that cannot be verified, and a running one that cannot be verified is still refused.
& {
    . "$PSScriptRoot/../windows/Common.ps1"
    . "$PSScriptRoot/../windows/Lifecycle.ps1"
    $exe = 'C:\here\game\RustDedicated.exe'
    $ExitPatience = 30
    $VerifyPatience = 1
    $world = @{Lists=@(); Calls=0; Processes=@{}}
    function Get-CimInstance { param($ClassName,$Filter)
        $at = [Math]::Min($world.Calls,$world.Lists.Count-1); $world.Calls++
        $world.Lists[$at] | Where-Object { $_ }
    }
    function Get-Process { param($Id,$ErrorAction) $world.Processes[[int]$Id] }
    function Entry([int]$Id,$Path,[int]$Handles=190) { [pscustomobject]@{ProcessId=$Id; ExecutablePath=$Path; HandleCount=$Handles} }
    function Set-World($Lists,$Processes) { $world.Lists = @($Lists); $world.Calls = 0; $world.Processes = $Processes }
    $alive = [pscustomobject]@{Id=1; Path=$exe; HasExited=$false}
    $ended = [pscustomobject]@{Id=2; Path=$null; HasExited=$true}
    $leaving = [pscustomobject]@{Id=3; Path=$null; HasExited=$false}
    # Access denied reads as neither.
    $denied = [pscustomobject]@{Id=4; Path=$null; HasExited=$null}

    Set-World (,@(Entry 2 $null)) @{2=$ended}
    Require ($null -eq (Get-ServerProcess) -and $world.Calls -eq 1) 'An ended process counted.'
    Set-World (,@(Entry 2 $exe)) @{2=$ended}
    Require ($null -eq (Get-ServerProcess)) 'An ended process counted as running.'
    Set-World (,@(Entry 9 $null)) @{}
    Require ($null -eq (Get-ServerProcess)) 'A process that has gone counted.'
    Set-World (,@(@((Entry 1 $exe),(Entry 2 $null 0)))) @{1=$alive; 2=$ended}
    Require ((Get-ServerProcess).Id -eq 1) 'The running server was missed beside an ended one.'
    # Leaving: no handles, not yet signalled. Waited for, also past the short grace.
    $lists = @(1..8 | ForEach-Object { ,@(Entry 3 $null 0) }) + @(,@())
    Set-World $lists @{3=$leaving}
    Require ($null -eq (Get-ServerProcess) -and $world.Calls -eq 9) "A leaving process was not waited for: $($world.Calls)"
    foreach ($case in @(@($leaving,3),@($denied,4))) {
        Set-World (,@(Entry $case[1] $null)) @{($case[1])=$case[0]}
        $message = ''
        try { $null = Get-ServerProcess } catch { $message = $_.Exception.Message }
        Require ($message.Contains('Cannot verify a running server')) "A running unverifiable process was accepted: $($case[1]) $message"
    }
    Set-World (,@(Entry 1 $exe)) @{1=[pscustomobject]@{Id=1; Path='C:\other\RustDedicated.exe'; HasExited=$false}}
    Reject { Get-ServerProcess }
}
Write-Host 'Ended process checks passed.'

if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
    # A real child that takes a moment to leave memory, as Rust does, with a handle to it still held.
    & {
        . "$PSScriptRoot/../windows/Common.ps1"
        . "$PSScriptRoot/../windows/Lifecycle.ps1"
        $root = Join-Path $PSScriptRoot ('Native exit ' + [guid]::NewGuid())
        $exe = Join-Path $root 'game\RustDedicated.exe'
        New-Item -ItemType Directory -Path (Split-Path $exe) | Out-Null
        try {
            Set-Content -LiteralPath "$root/stand.cs" -Value @'
using System; using System.Diagnostics; using System.Threading; using System.Collections.Generic;
public static class Program {
    public static void Main(string[] args) {
        var held = new List<byte[]>();
        for (int i = 0; i < 16; i++) { var b = new byte[64 * 1024 * 1024]; for (int j = 0; j < b.Length; j += 4096) b[j] = 1; held.Add(b); }
        for (int i = 0; i < 100; i++) new Thread(() => Thread.Sleep(Timeout.Infinite)) { IsBackground = true }.Start();
        System.IO.File.WriteAllText(args[0], "ready");
        while (!System.IO.File.Exists(args[0] + ".end")) Thread.Sleep(20);
        Process.GetCurrentProcess().Kill();
    }
}
'@
            $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
            & $compiler /nologo /platform:x64 "/out:$exe" "$root\stand.cs" | Out-Null
            Require (Test-Path -LiteralPath $exe) 'The stand-in was not built.'
            $listedEnding = 0
            foreach ($round in 1..5) {
                $ready = Join-Path $root "ready$round"
                $started = Start-Process -FilePath $exe -ArgumentList "`"$ready`"" -WindowStyle Hidden -PassThru
                try {
                    for ($i=0; $i -lt 300 -and -not (Test-Path -LiteralPath $ready); $i++) { Start-Sleep -Milliseconds 100 }
                    Require (Test-Path -LiteralPath $ready) 'The stand-in did not start.'
                    $held = Get-ServerProcess
                    Require ($held.Id -eq $started.Id) 'The running stand-in was not found.'
                    $null = $held.Handle
                    Set-Content -LiteralPath "$ready.end" -Value x
                    $clock = [Diagnostics.Stopwatch]::StartNew()
                    do {
                        $listedEnding += @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'" | Where-Object { -not $_.ExecutablePath }).Count
                        # Throws "Cannot verify a running server" if an ending process is taken for one.
                        $found = Get-ServerProcess
                    } while ($found -and $clock.Elapsed.TotalSeconds -lt 60)
                    Require (-not $found -and $held.HasExited -and $held.ExitCode -eq -1) 'The ended stand-in still counts as running.'
                    foreach ($again in 1..10) { Require ($null -eq (Get-ServerProcess)) 'It came back.' }
                } finally { if (-not $started.HasExited) { $started.Kill() } }
            }
            Write-Host "Ending processes seen without a path: $listedEnding"
        } finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Write-Host 'Native ended process checks passed.'
}

if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
    # Real processes: a copy of cmd.exe named like the server, so the process search and exit codes are native.
    & {
        . "$PSScriptRoot/../windows/Common.ps1"
        . "$PSScriptRoot/../windows/Interface.ps1"
        . "$PSScriptRoot/../windows/Lifecycle.ps1"
        $root = Join-Path $PSScriptRoot ('Native crash ' + [guid]::NewGuid())
        $InstallRoot = $root
        $exe = Join-Path $root 'game\RustDedicated.exe'
        $gameDir = Split-Path $exe
        $logFile = Join-Path $root 'server.log'
        $identityDir = Join-Path $root 'identity'
        function Assert-Private($Path) {}
        function Start-ServerWindow($Line) {
            $arguments = '/d /c "ping -n 4 127.0.0.1 >nul & exit ' + $script:code + '"'
            $null = Start-Process -FilePath $exe -ArgumentList $arguments -WindowStyle Hidden
        }
        $CrashDelays = @(1,1,1)
        try {
            New-Item -ItemType Directory -Path $gameDir | Out-Null
            Copy-Item -LiteralPath $env:ComSpec -Destination $exe
            $settings = $c.Clone(); $settings.InstallRoot = $root; $settings.CrashRestart = $true
            Write-JsonFile (Join-Path $root 'server-config.json') $settings
            New-Item -ItemType Directory -Path "$gameDir\server\$($settings.Identity)\cfg" | Out-Null
            New-LocalConfig "$gameDir\server\$($settings.Identity)\cfg\server.cfg"
            foreach ($case in @(@(7,3,'Gave up'),@(0,0,'ended normally (code 0)'))) {
                $script:code = $case[0]
                Remove-Item -LiteralPath "$root/crash-restart.log" -ErrorAction SilentlyContinue
                Enable-CrashWatch $root
                Start-ServerWindow ''
                Start-Sleep -Milliseconds 500
                Invoke-CrashWatch $root 6>$null
                $log = Get-Content -Raw -LiteralPath "$root/crash-restart.log"
                Require ($log.Contains($case[2])) "Native watch for exit $($case[0]): $log"
                Require ([regex]::Matches($log,'Server started again').Count -eq $case[1]) "Wrong native restart count: $log"
            }
            # A frozen server closed by the monitor ends with a quit's exit code, and is still restarted.
            Remove-Item -LiteralPath "$root/crash-restart.log","$root/crash-restart.history" -ErrorAction SilentlyContinue
            Enable-CrashWatch $root
            $frozen = Start-Process -FilePath $exe -ArgumentList '/d /c "ping -n 60 127.0.0.1 >nul"' -WindowStyle Hidden -PassThru
            Set-Content -LiteralPath "$root/crash-restart.hung" -Value $frozen.Id -Encoding ASCII
            $script:code = 0
            $killer = Start-Process -FilePath $env:ComSpec -ArgumentList "/d /c `"ping -n 4 127.0.0.1 >nul & taskkill /F /PID $($frozen.Id) >nul`"" -WindowStyle Hidden -PassThru
            Invoke-CrashWatch $root 6>$null
            $log = Get-Content -Raw -LiteralPath "$root/crash-restart.log"
            Require ([regex]::Matches($log,'Server started again').Count -eq 1 -and $log.Contains('ended normally (code 0)')) "Native frozen restart: $log"
            New-Item -ItemType Directory -Path "$root/management" | Out-Null
            Set-Content -LiteralPath "$root/management/Manage-RustServer.ps1" -Encoding ASCII -Value 'param($Action,$InstallRoot) Set-Content -LiteralPath (Join-Path $InstallRoot "watch-proof.txt") -Value $Action'
            Start-CrashWatch $root
            for ($i=0; $i -lt 100 -and -not (Test-Path -LiteralPath "$root/watch-proof.txt"); $i++) { Start-Sleep -Milliseconds 200 }
                Require ((Get-Content -LiteralPath "$root/watch-proof.txt") -ceq 'watch') 'The watch did not start.'
            # Real watch processes: one takes up the server, and a second start replaces it.
            $windows = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../windows')).Path
            $lines = @('param($Action,$InstallRoot)') + @(foreach ($name in 'Common','Interface','Lifecycle') { ". '$windows\$name.ps1'" }) +
                @('$exe = Join-Path $InstallRoot ''game\RustDedicated.exe''','Invoke-CrashWatch $InstallRoot')
            Set-Content -LiteralPath "$root/management/Manage-RustServer.ps1" -Encoding ASCII -Value $lines
            $server = Start-Process -FilePath $exe -ArgumentList '/d /c "ping -n 90 127.0.0.1 >nul"' -WindowStyle Hidden -PassThru
            try {
                Start-ConfirmedWatch $root
                $first = Get-ArmedToken $root
                Require (Test-CrashWatching $root) 'No real watch.'
                Start-ConfirmedWatch $root
                Require ((Get-ArmedToken $root) -cne $first -and (Test-CrashWatching $root)) 'The second watch did not take over.'
                Start-Sleep -Seconds 4
                Require (Test-CrashWatching $root) 'The earlier watch cancelled the later one.'
                Stop-CrashWatch $root
                Require (-not (Test-WatchProcess $root)) 'The watch did not leave.'
            } finally {
                Disable-CrashWatch $root
                & "$env:SystemRoot\System32\taskkill.exe" /T /F /PID $server.Id | Out-Null
                $global:LASTEXITCODE = 0
            }
        } finally {
            # Windows can hold the ended stand-in program for a moment.
            foreach ($attempt in 1..10) {
                        try { Remove-Item -LiteralPath $root -Recurse -Force; break } catch { if ($attempt -eq 10) { throw } }
            }
        }
    }
    Write-Host 'Native crash restart checks passed with a stand-in program.'
    # Doctor against the real Windows queries: every check must be able to read what it needs.
    & {
        . "$PSScriptRoot/../windows/Common.ps1"
        . "$PSScriptRoot/../windows/Interface.ps1"
        . "$PSScriptRoot/../windows/Frameworks.ps1"
        . "$PSScriptRoot/../windows/Diagnostics.ps1"
        . "$PSScriptRoot/../windows/Lifecycle.ps1"
        . "$PSScriptRoot/../windows/Instances.ps1"
        . "$PSScriptRoot/../windows/Doctor.ps1"
        function Assert-Private($Path) { $null = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
        $base = Join-Path $PSScriptRoot ('Doctor ' + [guid]::NewGuid())
        $root = Join-Path $base 'Server'
        try {
            New-Item -ItemType Directory -Path "$root/game/server/rustserver/cfg","$root/game/steamapps" | Out-Null
            New-LocalConfig "$root/game/server/rustserver/cfg/server.cfg"
            Set-Content -LiteralPath "$root/game/steamapps/appmanifest_258550.acf" -Value '"buildid" "123"'
            $settings = $c.Clone(); $settings.InstallRoot = $root; $settings.Bind = '0.0.0.0'
            Write-JsonFile (Join-Path $root 'server-config.json') $settings
            $checks = @(Get-DoctorChecks $root (Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1'))
            $blind = @($checks | Where-Object Detail -Like 'This could not be checked*' | ForEach-Object Name)
            Require (-not $blind.Count) "Doctor could not read: $($blind -join ', ')"
            Require ($checks.Count -ge 15) "Only $($checks.Count) checks ran."
            $report = @(Get-SupportReport $root (Join-Path (Split-Path $PSScriptRoot) 'Manage-RustServer.ps1')) -join "`n"
            Require ($report.Contains('Server Doctor') -and -not $report.Contains($root)) "Native report failed: $report"
        } finally { Remove-Item -LiteralPath $base -Recurse -Force }
    }
    Write-Host 'Native doctor and support report checks passed.'
}

# Uninstall, rename, clone, archive, doctor and support report through the real manager script.
# A copy of the package gets stand-ins for the Windows account, process, task and network queries.
& {
    $isWindowsHost = [Environment]::OSVersion.Platform -eq 'Win32NT'
    $work = Join-Path $(if ($isWindowsHost) { $PSScriptRoot } else { [IO.Path]::GetTempPath() }) ('Care ' + [guid]::NewGuid())
    $package = Join-Path $work 'package'
    $base = Join-Path $work 'base'
    $away = Join-Path $work 'away'
    New-Item -ItemType Directory -Path "$package/windows",$base,$away | Out-Null
    $repo = Split-Path $PSScriptRoot
    Copy-Item -LiteralPath "$repo/Manage-RustServer.ps1" -Destination $package
    Copy-Item -Path "$repo/windows/*.ps1" -Destination "$package/windows"
    $stubs = @'

function Assert-Root([string]$Path) { Require ([IO.Path]::GetFileName($Path) -cmatch '\A[\w][\w -]{0,49}\z') 'Bad folder.' }
function Assert-Private([string]$Path) { $null = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
function Get-CimInstance { param($ClassName,$Filter)
    if ($ClassName -eq 'Win32_ComputerSystem') { return [pscustomobject]@{TotalPhysicalMemory=32GB} }
    # Another server is always running elsewhere, so the process filters are really evaluated.
    [pscustomobject]@{ExecutablePath='C:\elsewhere\game\RustDedicated.exe'; ProcessId=1}
    if ($env:CARE_RUNNING) { [pscustomobject]@{ExecutablePath=$env:CARE_RUNNING; ProcessId=$PID} } }
function Get-ScheduledTask { if ($env:CARE_TASKS) { Get-Content -Raw -LiteralPath $env:CARE_TASKS | ConvertFrom-Json | ForEach-Object { $_ } } }
function Get-ScheduledTaskInfo { [pscustomobject]@{LastTaskResult=0} }
function Unregister-ScheduledTask { param($InputObject,[switch]$Confirm) Add-Content -LiteralPath "$env:CARE_TASKS.removed" -Value $InputObject.TaskName }
function Get-NetUDPEndpoint {}
function Get-NetTCPConnection { param($State) }
function Get-ExecutionPolicy { param([switch]$List) [pscustomobject]@{Scope='LocalMachine'; ExecutionPolicy='RemoteSigned'} }
function Get-OpenLaunchers { if ($env:CARE_WINDOW) { 'window' } }
function Get-TaskPrefix([string]$Root) { 'WildCat Rust S-1-5-21-1 ' + [IO.Path]::GetFileName($Root) + ' ' }
'@
    if (-not $isWindowsHost) { $stubs += "`nfunction New-PrivateRoot([string]`$Path) { `$null = New-Item -ItemType Directory -Path `$Path -ErrorAction Stop }" }
    # The last file the manager loads, so these replace the real queries in the copy only.
    Add-Content -LiteralPath "$package/windows/Doctor.ps1" -Value $stubs
    # The wizard stops loading here, so it gets its own folder stand-in.
    Add-Content -LiteralPath "$package/windows/Update.ps1" -Value "`nfunction Assert-Root([string]`$Path) {}"
    Copy-Item -LiteralPath "$repo/Install-RustServer.ps1" -Destination $package
    $manager = Join-Path $package 'Manage-RustServer.ps1'
    $answers = [Collections.Generic.Queue[string]]::new()
    function Read-Host { param($Prompt) if ($answers.Count) { $answers.Dequeue() } }
    function Say([string[]]$Values) { $answers.Clear(); foreach ($value in $Values) { $answers.Enqueue($value) } }
    function Run([string]$Action,[string]$Root,[hashtable]$More=@{}) { & $manager $Action -InstallRoot $Root @More 6>&1 3>&1 | Out-String -Width 4096 }
    function Get-Tree([string]$Path) { . "$repo/windows/Common.ps1"; Get-SnapshotManifest $Path | ConvertTo-Json -Depth 100 -Compress }
    function New-Server([string]$Name,[string]$Identity,[int]$Port) {
        $root = Join-Path $base $Name
        $live = "$root/game/server/$Identity"
        New-Item -ItemType Directory -Path "$live/cfg","$root/game/RustDedicated_Data/Managed","$root/game/steamapps","$root/steamcmd","$root/game/oxide/plugins","$root/game/oxide/data" | Out-Null
        Set-Content -LiteralPath "$live/cfg/server.cfg" -Value ('rcon.password "' + ('a1' * 32) + '"') -Encoding ASCII
        Set-Content -LiteralPath "$live/cfg/users.cfg" -Value 'ownerid 76561198000000001 "" ""'
        Set-Content -LiteralPath "$live/proceduralmap.3500.1337.291.sav" -Value "world of $Name"
        Set-Content -LiteralPath "$root/game/RustDedicated.exe" -Value 'program'
        Set-Content -LiteralPath "$root/game/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll" -Value 'extension'
        Set-Content -LiteralPath "$root/game/oxide/plugins/Mine.cs" -Value 'plugin'
        Set-Content -LiteralPath "$root/game/oxide/data/bank.json" -Value 'data'
        Set-Content -LiteralPath "$root/game/installer-framework.json" -Value '{"Name":"oxide","Version":"2.0.1"}'
        Set-Content -LiteralPath "$root/game/steamapps/appmanifest_258550.acf" -Value '"buildid" "123"'
        Set-Content -LiteralPath "$root/steamcmd/steamcmd.exe" -Value 'steam'
        Set-Content -LiteralPath "$root/server.log" -Value 'log line with 203.0.113.9'
        [ordered]@{Bind='127.0.0.1'; Description='Welcome'; InstallRoot=$root; Identity=$Identity; Hostname="Secretname $Name"; Seed=1337
            WorldSize=3500; MaxPlayers=50; GamePort=$Port; QueryPort=($Port+2); RconPort=($Port+1); Branch='stable'; BackupBeforeStart=$false} |
            ConvertTo-Json | Set-Content -LiteralPath "$root/server-config.json"
        [ordered]@{InstallRoot=$root; Identity=$Identity; GamePort=$Port; RconPort=($Port+1); QueryPort=($Port+2)} |
            ConvertTo-Json | Set-Content -LiteralPath "$root/reservation.json"
        $null = Run launchers $root
        return $root
    }
    function New-TaskFile([string]$Root,[string]$Arguments) {
        $script = Join-Path $Root 'management/Manage-RustServer.ps1'
        if (-not $Arguments) { $Arguments = '-NoProfile -NonInteractive -File "' + $script + '" backup -InstallRoot "' + $Root + '"' }
        $file = Join-Path $work 'tasks.json'
        ConvertTo-Json -Depth 5 -InputObject @(@{TaskName=('WildCat Rust S-1-5-21-1 ' + (Split-Path $Root -Leaf) + ' backup'); State='Ready'
            Actions=@(@{Execute=(Get-Process -Id $PID).Path; Arguments=$Arguments})}) | Set-Content -LiteralPath $file
        $env:CARE_TASKS = $file
    }
    $previousPlain = $env:WILDCAT_PLAIN
    $env:WILDCAT_PLAIN = '1'
    $linkType = if ($isWindowsHost) { 'Junction' } else { 'SymbolicLink' }
    try {
        $alpha = New-Server 'Alpha' 'alpha' 28015
        $other = New-Server 'Other' 'other' 28025
        $untouched = Get-Tree $other

        # A backup by the manager, with three dated in the future and three to keep: the new one stays.
        $delta = New-Server 'Delta' 'delta' 28045
        $settings = Get-Content -Raw -LiteralPath "$delta/server-config.json" | ConvertFrom-Json
        $settings | Add-Member -NotePropertyName BackupKeep -NotePropertyValue 3
        $settings | ConvertTo-Json | Set-Content -LiteralPath "$delta/server-config.json"
        foreach ($day in 1..3) {
            $null = Run backup $delta
            $newest = Get-ChildItem -LiteralPath "$delta/backups" -Directory | Where-Object Name -NotLike '2099*' | Select-Object -First 1
            Rename-Item -LiteralPath $newest.FullName -NewName "2099010$day-000000-000"
        }
        $null = Run backup $delta
        $left = @(Get-ChildItem -LiteralPath "$delta/backups" -Directory | ForEach-Object Name)
        Require ($left.Count -eq 4 -and @($left -notlike '2099*').Count -eq 1) "The backup just made was removed: $left"
        Remove-Item -LiteralPath $delta -Recurse -Force

        # Settings, presets, saved configurations, maps and rotation, through the real manager.
        $gamma = New-Server 'Gamma' 'gamma' 28035
        $file = "$gamma/server-config.json"
        $live = Join-Path $gamma 'game/server/gamma'
        $secret = [IO.File]::ReadAllText("$live/cfg/server.cfg")
        function Now { Get-Content -Raw -LiteralPath $file | ConvertFrom-Json }
        function Count-Backups { if (Test-Path -LiteralPath "$gamma/backups") { @(Get-ChildItem -LiteralPath "$gamma/backups" -Directory).Count } else { 0 } }
        function Count-History { @(Get-ChildItem -LiteralPath "$gamma/config-history" -File -ErrorAction SilentlyContinue).Count }
        function Config([string[]]$Words) { & $manager config @Words -InstallRoot $gamma 6>&1 3>&1 | Out-String -Width 4096 }
        function Map([string[]]$Words) { & $manager map @Words -InstallRoot $gamma 6>&1 3>&1 | Out-String -Width 4096 }

        # The command line: show, set with a preview and phrase, refusal of bad values, reset.
        $said = Config 'show'
        Require ($said.Contains('Player limit: 50') -and $said.Contains('Game mode: game default')) "config show: $said"
        Reject { Config 'set','maxplayers','9999' }
        Reject { Config 'set','identity','other' }
        Reject { Config 'set','website','http://example.com' }
        Say @('APPLY'); Reject { Config 'set','maxplayers','80' }
        Require ((Now).MaxPlayers -eq 50 -and (Count-History) -eq 0) 'Applied without the phrase.'
        Say @('APPLY gamma'); $said = Config 'set','maxplayers','80'
        Require ((Now).MaxPlayers -eq 80 -and (Count-History) -eq 1 -and $said.Contains('Player limit: 50 -> 80')) "config set: $said"
        Say @('APPLY gamma'); $null = Config 'set','hostname','Fresh','Name'
        Require ((Now).Hostname -ceq 'Fresh Name') 'Words were not joined.'
        foreach ($pair in @(@('gamemode','softcore'),@('pve','true'),@('website','https://example.com/a?b=1&c=2'),@('headerimage','https://example.com/h.png'))) {
            Say @('APPLY gamma'); $null = Config 'set',$pair[0],$pair[1]
        }
        & {
            . "$repo/windows/Common.ps1"
            $line = Get-LaunchLine (Read-ServerConfig $file) 'C:\log.txt'
            foreach ($part in '"+server.gamemode" "softcore"','"+server.pve" "true"','"+server.url" "https://example.com/a?b=1&c=2"','"+server.headerimage" "https://example.com/h.png"') {
                Require ($line.Contains($part)) "Launch line lacks $part : $line"
            }
        }
        Say @('APPLY gamma'); $null = Config 'reset','maxplayers'
        Say @('APPLY gamma'); $null = Config 'set','pve','-'
        Require ((Now).MaxPlayers -eq 50 -and -not (Now).PSObject.Properties['Pve']) 'Defaults not restored.'
        Reject { Config 'reset','port' }
        Say @('APPLY gamma'); Reject { Config 'set','port','28025' }
        Require ((Now).GamePort -eq 28035) 'Took a port another server holds.'
        Reject { Config 'repair' }

        # Looking or cancelling leaves a pending crash restart alone; saving a change cancels it.
        Set-Content -LiteralPath "$gamma/crash-restart.armed" -Value 'token'
        $null = Config 'show'; $null = Config 'history'; $null = Map 'list'
        Say @('no'); Reject { Config 'set','maxplayers','70' }
        Say @(''); $null = Run presets $gamma
        Say @(''); $null = Run edit $gamma
        Require (Test-Path -LiteralPath "$gamma/crash-restart.armed") 'Looking cancelled the crash restart.'
        Say @('APPLY gamma'); $null = Config 'set','maxplayers','70'
        Require (-not (Test-Path -LiteralPath "$gamma/crash-restart.armed")) 'A saved change kept the crash restart.'
        Say @('APPLY gamma'); $null = Config 'set','maxplayers','80'

        # An unquoted comma is refused, not dropped; a quoted one is kept.
        $message = ''
        try { $null = & $manager config set hostname Big, Fun -InstallRoot $gamma 6>&1 } catch { $message = $_.Exception.Message }
        Require ($message.Contains('quotes') -and (Now).Hostname -ceq 'Fresh Name') "Unquoted comma: $message"
        Say @('APPLY gamma'); $null = & $manager config set hostname 'Big, Fun' -InstallRoot $gamma 6>&1
        Require ((Now).Hostname -ceq 'Big, Fun') 'Quoted comma lost.'
        Say @('APPLY gamma'); $null = Config 'set','hostname','Fresh','Name'

        # History and restore: the settings from before the chosen change.
        $said = Config 'history'
        $id = [regex]::Match($said,'([0-9]{8}-[0-9]{6}-[0-9]{3}) .*config set gamemode').Groups[1].Value
        Require ($id.Length -gt 0) "History: $said"
        Say @('APPLY gamma'); $null = Config 'restore',$id
        Require (-not (Now).PSObject.Properties['GameMode'] -and -not (Now).PSObject.Properties['Website'] -and (Now).MaxPlayers -eq 80) 'Restore did not return the earlier settings.'

        # A clock set back must not put a new change behind an older one.
        $last = @(Get-ChildItem -LiteralPath "$gamma/config-history" -File | Sort-Object Name)[-1]
        Copy-Item -LiteralPath $last.FullName -Destination "$gamma/config-history/20990101-000000-999.json"
        Say @('APPLY gamma'); $null = Config 'set','maxplayers','81'
        $newest = "$gamma/config-history/20990101-000001-000.json"
        Require ((Test-Path -LiteralPath $newest) -and (Config 'history') -match '(?s)20990101-000001-000.*20990101-000000-999') 'History order.'
        Remove-Item -LiteralPath "$gamma/config-history/20990101-000000-999.json",$newest
        Say @('APPLY gamma'); $null = Config 'set','maxplayers','80'

        # Editor: a wrong value is asked again, Enter applies after the phrase, running is view only.
        Say @('5','9999','60','','APPLY gamma'); $said = Run edit $gamma
        Require ($said.Contains('From 1 to 500') -and (Now).MaxPlayers -eq 60) "Editor: $said"

        # A new world needs its own phrase, a clean stop and a verified backup, and keeps the old save.
        Say @('APPLY gamma'); Reject { Config 'set','seed','42' }
        Set-Content -LiteralPath "$gamma/unverified-session.txt" -Value 'crash'
        Say @('NEW WORLD gamma'); Reject { Config 'set','seed','42' }
        Remove-Item -LiteralPath "$gamma/unverified-session.txt"
        Say @('NEW WORLD gamma'); $null = Config 'set','seed','42'
        Require ((Now).Seed -eq 42 -and (Count-Backups) -eq 1 -and (Test-Path -LiteralPath "$live/proceduralmap.3500.1337.291.sav")) 'New world not safe.'
        Say @('NEW WORLD gamma'); $null = Config 'set','seed','1337'

        # Presets and named configurations. Ports never come from either.
        Say @('NEW WORLD gamma'); $null = Run presets $gamma @{Words=@('small')}
        Require ((Now).MaxPlayers -eq 10 -and (Now).WorldSize -eq 2500 -and (Now).Hostname -ceq 'Fresh Name') 'Preset not applied.'
        Say @('APPLY gamma'); $null = Run presets $gamma @{Words=@('hardcore')}
        Say @('APPLY gamma'); $null = Run presets $gamma @{Words=@('normal-rules')}
        Require (-not (Now).PSObject.Properties['GameMode']) 'normal-rules kept a game mode.'
        $null = Config 'save','weekend'
        Say @('NEW WORLD gamma'); $null = Run presets $gamma @{Words=@('large')}
        Require ((Now).MaxPlayers -eq 100 -and (Now).WorldSize -eq 4250) 'large preset'
        Say @('NEW WORLD gamma'); $null = Config 'load','weekend'
        Require ((Now).MaxPlayers -eq 10 -and (Now).WorldSize -eq 2500 -and (Now).GamePort -eq 28035) 'Saved configuration not applied.'
        $stored = Join-Path $base 'WildCatRustConfigurations/weekend.json'
        Require (-not (Get-Content -Raw -LiteralPath $stored).Contains('Port')) 'Ports saved.'
        Require ((Config 'saved').Contains('weekend: Fresh Name, 10 players')) 'Saved list.'
        Reject { Config 'save','..\escape' }
        Say @('no'); Reject { Config 'save','weekend' }
        Say @('DELETE weekend'); $null = Config 'delete','weekend'
        Require (-not (Test-Path -LiteralPath $stored)) 'Not deleted.'
        Say @('NEW WORLD gamma'); $null = Config 'set','worldsize','3500'

        # Saved maps.
        $null = Map 'save','home'
        $null = Map 'save','isle','555','4000'
        $null = Map 'save','other','999','3000'
        $null = Map 'save','last','777','4500'
        Say @('NEW WORLD gamma'); $null = Map 'use','isle'
        Require ((Now).Seed -eq 555 -and (Now).WorldSize -eq 4000) 'Saved map not used.'
        Say @('NEW WORLD gamma'); $null = Map 'use','home'
        Say @('NEW WORLD gamma'); $null = & $manager maps random 3000 -InstallRoot $gamma 6>&1
        Require ((Now).WorldSize -eq 3000 -and (Now).Seed -ne 1337) 'Random map.'
        Say @('NEW WORLD gamma'); $null = Map 'use','home'
        Say @('FORGET isle'); $null = Map 'forget','isle'
        Reject { Map 'use','isle' }
        Reject { Map 'save','bad','https://example.com/proceduralMap.map' }
        Reject { Map 'https://example.com/proceduralmap.3500.1.map' }

        # Inventory and rotation; each map wipe moves to the next map and starts it fresh.
        Set-Content -LiteralPath "$live/proceduralmap.3000.999.291.sav" -Value 'stale world of the next map'
        Reject { Map 'rotation','home','missing' }
        Say @('no'); Reject { Map 'rotation','home','other','last' }
        Say @('ROTATE gamma'); $said = Map 'rotation','home','other','last'
        Require ($said.Contains('deletes the saves of the map being switched to')) "Rotation confirmation: $said"
        $said = Map 'list'
        Require ($said.Contains('Next map wipe switches to: other') -and $said.Contains('procedural, seed 999, size 3000: last saved')) "map list: $said"
        & {
            . "$repo/windows/Common.ps1"; . "$repo/windows/Lifecycle.ps1"; . "$repo/windows/Maintenance.ps1"
            function Assert-Private($Path) { $null = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
            Save-WipePlan ([pscustomobject]@{First='2026-01-31'; Days=0; Last=''; Enabled=$true; Time='04:05'; Zone=[TimeZoneInfo]::Local.Id
                Scope='map'; Identity='gamma'; Seed=1337; Root=$gamma; Branch='stable'; WorldSize=3500; Map=''}) "$gamma/wipe.json"
        }
        Say @('no'); Reject { Run wipe $gamma @{Scope='map'} }
        Require ((Now).Seed -eq 1337 -and (Test-Path -LiteralPath "$live/proceduralmap.3500.1337.291.sav")) 'Cancelled wipe rotated.'
        Set-Content -LiteralPath "$live/player.blueprints.5.db" -Value 'learned'
        Say @('WIPE blueprints gamma'); $null = Run wipe $gamma @{Scope='blueprints'}
        Require ((Now).Seed -eq 1337) 'A blueprint wipe rotated.'
        Say @('WIPE map gamma'); $said = Run wipe $gamma @{Scope='map'}
        Require ($said.Contains('Any saves of that map are deleted too') -and (Now).Seed -eq 999 -and (Now).WorldSize -eq 3000) "No rotation: $said"
        Require (-not (Test-Path -LiteralPath "$live/proceduralmap.3500.1337.291.sav") -and -not (Test-Path -LiteralPath "$live/proceduralmap.3000.999.291.sav")) 'Old saves left.'
        $after = Get-Content -Raw -LiteralPath "$gamma/wipe.json" | ConvertFrom-Json
        Require ($after.Seed -eq 999 -and $after.WorldSize -eq 3000) 'Wipe plan not carried forward.'
        # The scheduled path rotates too, wraps round, and needs no save of its own.
        & {
            . "$repo/windows/Common.ps1"; . "$repo/windows/Frameworks.ps1"; . "$repo/windows/Lifecycle.ps1"; . "$repo/windows/Maintenance.ps1"
            function Assert-Private($Path) { $null = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
            function Get-ServerProcess {}
            function Read-Host { throw 'Unexpected prompt' }
            Set-Content -LiteralPath "$live/proceduralmap.3000.999.291.sav" -Value 'played'
            Invoke-DueWipe (Read-ServerConfig $file) $live ([datetime]::new(2026,3,31,4,5,0)) 6>$null
            Require ((Now).Seed -eq 777 -and (Now).WorldSize -eq 4500) 'Scheduled wipe did not rotate.'
            Invoke-Wipe (Read-ServerConfig $file) $live $gamma 'map' -Scheduled 6>$null
            Require ((Now).Seed -eq 1337) 'Rotation did not wrap.'
            Assert-WipePlan (Get-Content -Raw -LiteralPath "$gamma/wipe.json" | ConvertFrom-Json) (Now)

            # A setting that the plan records but the world does not use keeps the plan valid.
            $custom = Copy-Settings (Now); $custom.MapUrl = 'https://example.com/Town.map'
            Write-StoreFile $file $custom
            Write-StoreFile "$gamma/wipe.json" ([pscustomobject]@{First='2026-01-31'; Days=0; Last=''; Enabled=$true; Time='04:05'; Zone=[TimeZoneInfo]::Local.Id
                Scope='map'; Identity='gamma'; Seed=1337; Root=$gamma; Branch='stable'; WorldSize=3500; Map=$custom.MapUrl})
            function Read-Host { 'APPLY gamma' }
            $changed = Get-ChangedSettings (Now) 'seed' '5'
            Publish-Settings $gamma $file (Now) $changed 'test' 6>$null
            Assert-WipePlan (Get-Content -Raw -LiteralPath "$gamma/wipe.json" | ConvertFrom-Json) (Now)

            # Returning to a procedural map through map uses its own phrase.
            function Read-Host { 'MAP gamma' }
            Invoke-MapCommand $gamma $file @('procedural') 6>$null
            Require (-not (Get-MapUrl (Now))) 'map procedural not applied.'

            # Running server: nothing is saved.
            function Get-ServerProcess { 'running' }
            function Read-Host { throw 'Unexpected prompt' }
            $held = Get-Content -Raw -LiteralPath $file
            Reject { Publish-Settings $gamma $file (Now) (Get-ChangedSettings (Now) 'maxplayers' '90') 'test' }
            Require ((Get-Content -Raw -LiteralPath $file) -ceq $held) 'Changed a running server.'
            function Get-ServerProcess {}

            # A changed custom map in the rotation stops the wipe before anything is removed.
            $book = Read-MapBook $gamma
            $book.Maps['isle'] = [pscustomobject]@{MapUrl='https://example.com/Isle.map'; Sha256=('0' * 64)}
            $book.Rotation = @('isle')
            Write-MapBook $gamma $book
            function Get-MapDigest($Url,$WorkFolder) { return ('1' * 64) }
            Set-Content -LiteralPath "$live/Town.5.291.sav" -Value 'played'
            Reject { Invoke-Wipe (Read-ServerConfig $file) $live $gamma 'map' -Scheduled 6>$null }
            Require (Test-Path -LiteralPath "$live/Town.5.291.sav") 'Wiped toward a changed map.'
        }
        Say @('ROTATE gamma'); $null = Map 'rotation','off'
        Require (@((Get-Content -Raw -LiteralPath "$gamma/maps.json" | ConvertFrom-Json).rotation | Where-Object { $_ }).Count -eq 0) 'Rotation not cleared.'

        # A saved map without both numbers is reported as damage, not half used.
        $book = Get-Content -Raw -LiteralPath "$gamma/maps.json"
        Set-Content -LiteralPath "$gamma/maps.json" -Value '{"format":1,"maps":{"half":{"Seed":5}},"rotation":[]}'
        foreach ($words in @(@('list'),@('use','half'))) {
            $message = ''
            try { $null = Map $words } catch { $message = $_.Exception.Message }
            Require ($message.Contains('saved map list is damaged')) "Half a map: $message"
        }
        Set-Content -LiteralPath "$gamma/maps.json" -Value $book

        # A custom map named proceduralmap, set up by an earlier version: blueprints can still be wiped,
        # by hand and on schedule, other settings can change, and the world saves are not touched.
        $held = Get-Content -Raw -LiteralPath $file
        $legacy = Now
        $legacy | Add-Member NoteProperty MapUrl 'https://example.com/proceduralmap.map' -Force
        $legacy | ConvertTo-Json | Set-Content -LiteralPath $file
        Set-Content -LiteralPath "$live/proceduralmap.5.291.sav" -Value 'played'
        Set-Content -LiteralPath "$live/player.blueprints.5.db" -Value 'learned'
        Say @('WIPE blueprints gamma'); $null = Run wipe $gamma @{Scope='blueprints'}
        Require (-not (Test-Path -LiteralPath "$live/player.blueprints.5.db") -and (Test-Path -LiteralPath "$live/proceduralmap.5.291.sav")) 'Blueprint wipe.'
        Reject { Run wipe $gamma @{Scope='map'} }
        Set-Content -LiteralPath "$live/player.blueprints.5.db" -Value 'learned'
        & {
            . "$repo/windows/Common.ps1"; . "$repo/windows/Frameworks.ps1"; . "$repo/windows/Lifecycle.ps1"; . "$repo/windows/Maintenance.ps1"
            function Assert-Private($Path) { $null = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
            function Get-ServerProcess {}
            function Read-Host { throw 'Unexpected prompt' }
            Invoke-Wipe (Read-ServerConfig $file) $live $gamma 'blueprints' -Scheduled 6>$null
        }
        Require (-not (Test-Path -LiteralPath "$live/player.blueprints.5.db")) 'Scheduled blueprint wipe.'
        Say @('APPLY gamma'); $null = Config 'set','maxplayers','40'
        Require ((Now).MaxPlayers -eq 40) 'Settings blocked by the earlier map.'
        Remove-Item -LiteralPath "$live/proceduralmap.5.291.sav"
        Set-Content -LiteralPath $file -Value $held

        # No stored file holds the password.
        $password = [regex]::Match($secret,'"([a-f0-9]+)"').Groups[1].Value
        Require ($password.Length -gt 0) 'No password to look for.'
        foreach ($stored in Get-ChildItem -LiteralPath "$gamma/config-history","$gamma/maps.json" -File) {
            Require (-not (Get-Content -Raw -LiteralPath $stored.FullName).Contains($password)) "Password in $($stored.Name)"
        }

        # A damaged settings file is repaired from history, never by hand.
        Set-Content -LiteralPath $file -Value '{ broken'
        $message = ''
        try { $null = Run status $gamma } catch { $message = $_.Exception.Message }
        Require ($message.Contains('config repair')) "No way out offered: $message"
        Reject { Config 'show' }
        Say @('no'); Reject { Config 'repair' }
        # Another server whose settings are damaged too does not stop the repair.
        $broken = Join-Path $base 'Broken'
        New-Item -ItemType Directory -Path "$broken/management" | Out-Null
        Set-Content -LiteralPath "$broken/server-config.json" -Value '{ broken'
        Say @('REPAIR gamma'); $said = Config 'repair'
        Require ((Now).Identity -ceq 'gamma' -and (Now).InstallRoot -eq $gamma -and $said.Contains('from change ')) "Settings not repaired: $said"
        Require (@(Get-ChildItem -LiteralPath $gamma -Filter 'server-config.json.damaged-*').Count -eq 1) 'Damaged file not kept.'
        Require ((Get-Content -Raw -LiteralPath "$live/cfg/server.cfg") -ceq $secret) 'Credential changed.'
        # From a backup, the build is asked for and nothing about retention is taken.
        Remove-Item -LiteralPath "$gamma/config-history" -Recurse -Force
        Set-Content -LiteralPath $file -Value '{ broken'
        Say @('','REPAIR gamma'); $said = Run edit $gamma
        Require ($said.Contains('from backup ') -and (Now).Identity -ceq 'gamma' -and (Now).Branch -ceq 'stable' -and (Now).BackupKeep -eq 0 -and (Now).CrashRestart -eq $false) "Backup repair: $said"
        Require ((Get-Tree $other) -ceq $untouched) 'Another server changed.'
        Remove-Item -LiteralPath $gamma,$broken -Recurse -Force

        # Doctor and support report: read only, and nothing private in the report.
        $before = Get-Tree $alpha
        $said = Run doctor $alpha
        foreach ($text in '[PASS] Settings','[PASS] Files','[WARN] Backup','Next:','checks:') { Require ($said.Contains($text)) "Doctor lacks $text : $said" }
        Require ((Get-Tree $alpha) -ceq $before) 'Doctor changed something.'
        $null = Run support-report $alpha @{Destination=$away}
        $report = Get-Content -Raw -LiteralPath (Get-ChildItem -LiteralPath $away -Filter 'support-report-*.txt').FullName
        Require ($report.Contains('oxide 2.0.1') -and $report.Contains('Plugin files: 1, disabled: 0') -and $report.Contains('Server Doctor')) "Report incomplete: $report"
        # The product line carries the version, which may contain a word such as alpha; the server's name must still not appear.
        $checked = [regex]::Replace($report,'Rust Server Installer \| \d+\.\d+\.\d+(-[a-z]+\.\d+)?','Rust Server Installer |')
        foreach ($secret in ('a1' * 16),'76561198000000001','Secretname','203.0.113',$base,'alpha','rcon.password','ownerid') {
            Require (-not $checked.Contains($secret)) "Report leaks $secret : $report"
        }
        & {
            . "$repo/windows/Doctor.ps1"
            $line = Protect-ReportLine 'id 76561198000000001 at 203.0.113.9 and 192.168.1.4 local 127.0.0.1 version 5.1.26100.9818' '/nowhere'
            Require ($line -ceq 'id (id) at (address) and (address) local 127.0.0.1 version 5.1.26100.9818') "Scrubber: $line"
        }
        Remove-Item -Path "$away/support-report-*.txt"
        Require ((Run network $alpha).Contains('Network report')) 'network is not the network report.'

        # A damaged server is reported, not thrown.
        $good = Get-Content -Raw -LiteralPath "$other/server-config.json"
        Set-Content -LiteralPath "$other/server-config.json" -Value '{'
        Require ((Run doctor $other).Contains('[FAIL] Settings')) 'Damaged settings not reported.'
        [IO.File]::WriteAllText("$other/server-config.json",$good)
        $untouched = Get-Tree $other

        # Clone: refused without the phrase and while running; then separate ports, folder and credential.
        Say @('','','','no')
        Reject { Run clone $alpha @{NewName='Beta'} }
        Require (-not (Test-Path -LiteralPath "$base/Beta")) 'Cancelled clone left files.'
        $env:CARE_RUNNING = Join-Path $alpha 'game\RustDedicated.exe'
        Say @('','','','CLONE alpha'); Reject { Run clone $alpha @{NewName='Beta'} }
        $env:CARE_RUNNING = ''
        foreach ($bad in 'Alpha','Other','../escape','con/x') { Say @('','','','CLONE alpha'); Reject { Run clone $alpha @{NewName=$bad} } }
        Say @('other','','','CLONE alpha'); Reject { Run clone $alpha @{NewName='Beta'} }
        Say @('','','','CLONE alpha')
        $null = Run clone $alpha @{NewName='Beta'}
        $beta = Join-Path $base 'Beta'
        $copy = Get-Content -Raw -LiteralPath "$beta/server-config.json" | ConvertFrom-Json
        Require ($copy.Identity -ceq 'rustserver' -and $copy.GamePort -eq 28035 -and $copy.InstallRoot -eq $beta -and $copy.CrashRestart -eq $false) 'Wrong clone settings.'
        Require ((Test-Path -LiteralPath "$beta/game/oxide/plugins/Mine.cs") -and -not (Test-Path -LiteralPath "$beta/game/oxide/data") -and
            (Test-Path -LiteralPath "$beta/game/server/rustserver/cfg/users.cfg") -and
            -not (Test-Path -LiteralPath "$beta/game/server/rustserver/proceduralmap.3500.1337.291.sav") -and
            (Test-Path -LiteralPath "$beta/StartServer.bat")) 'Wrong clone content.'
        Require ((Get-Content -Raw -LiteralPath "$beta/game/server/rustserver/cfg/server.cfg") -cne (Get-Content -Raw -LiteralPath "$alpha/game/server/alpha/cfg/server.cfg")) 'Credential shared.'
        Say @('third','Third','y','CLONE alpha')
        $null = Run clone $alpha @{NewName='Gamma'}
        Require (Test-Path -LiteralPath "$base/Gamma/game/server/third/proceduralmap.3500.1337.291.sav") 'World not copied.'
        Require (Test-Path -LiteralPath "$base/Gamma/game/oxide/data/bank.json") 'Plugin data not copied with the world.'
        Set-Content -LiteralPath "$alpha/unverified-session.txt" -Value 'x'
        Say @('fourth','Fourth','y','CLONE alpha'); Reject { Run clone $alpha @{NewName='Delta'} }
        Remove-Item -LiteralPath "$alpha/unverified-session.txt"

        Require (-not (Test-Path -LiteralPath "$base/Gamma/clone-unfinished.json") -and -not (Test-Path -LiteralPath "$base/Gamma/clone.lock")) 'A finished clone looks unfinished.'

        # A clone whose window was closed: listed, unusable, and removable once nothing is making it.
        $half = Join-Path $base 'Half'
        New-Item -ItemType Directory -Path "$half/game","$half/management" | Out-Null
        Set-Content -LiteralPath "$half/game/RustDedicated.exe" -Value 'part'
        @{Source=$alpha} | ConvertTo-Json | Set-Content -LiteralPath "$half/clone-unfinished.json"
        @{InstallRoot=$half; Identity='half'; GamePort=28095; RconPort=28096; QueryPort=28097} | ConvertTo-Json | Set-Content -LiteralPath "$half/reservation.json"
        Require ((Run list $alpha).Contains('unfinished clone')) 'Unfinished clone not listed.'
        Require ((Run doctor $alpha).Contains('clone did not finish')) 'Doctor misses the unfinished clone.'
        Require ((Run doctor $half).Contains('A clone into this folder did not finish')) 'Doctor misreads the unfinished clone.'
        Reject { Run start $half }
        Say @('','','','CLONE alpha')
        $message = ''
        try { $null = Run clone $alpha @{NewName='Half'} } catch { $message = $_.Exception.Message }
        Require ($message.Contains('uninstall -InstallRoot') -and $message.Contains($half)) "No way out offered: $message"
        $making = [IO.File]::Open("$half/clone.lock",'OpenOrCreate','ReadWrite','None')
        try { Say @('DELETE UNFINISHED Half'); Reject { Run uninstall $half } } finally { $making.Dispose() }
        Say @('yes'); Reject { Run uninstall $half }
        Require (Test-Path -LiteralPath "$half/game") 'Removed without the phrase.'
        Say @('DELETE UNFINISHED Half'); $null = Run uninstall $half
        Require (-not (Test-Path -LiteralPath $half) -and (Test-Path -LiteralPath "$alpha/game/RustDedicated.exe")) 'Unfinished clone not removed cleanly.'

        # Rename: tasks, windows, the phrase and the installed copy block it.
        New-TaskFile $beta ''
        Say @('RENAME rustserver TO Moved'); Reject { Run rename $beta @{NewName='Moved'} }
        $env:CARE_TASKS = ''
        Say @('yes'); Reject { Run rename $beta @{NewName='Moved'} }
        $env:CARE_WINDOW = '1'; Say @('RENAME rustserver TO Moved'); Reject { Run rename $beta @{NewName='Moved'} }; $env:CARE_WINDOW = ''
        Say @('RENAME rustserver TO Moved'); Reject { & "$beta/management/Manage-RustServer.ps1" rename -InstallRoot $beta -NewName Moved 6>$null }
        Say @('RENAME rustserver TO Moved')
        $null = Run rename $beta @{NewName='Moved'}
        $moved = Join-Path $base 'Moved'
        Require (-not (Test-Path -LiteralPath $beta) -and -not (Test-Path -LiteralPath "$moved/rename-pending.json")) 'Rename incomplete.'
        Require ((Get-Content -Raw -LiteralPath "$moved/server-config.json" | ConvertFrom-Json).InstallRoot -eq $moved) 'Settings keep the old folder.'
        Require ((Run status $moved).Contains('Stopped')) 'Renamed server is not manageable.'
        # Interrupted between moving the folder and rewriting the settings: the next command finishes it.
        $again = Join-Path $base 'Again'
        @{From=$moved; To=$again} | ConvertTo-Json | Set-Content -LiteralPath "$moved/rename-pending.json"
        Move-Item -LiteralPath $moved -Destination $again
        $null = Run status $again
        Require ((Get-Content -Raw -LiteralPath "$again/server-config.json" | ConvertFrom-Json).InstallRoot -eq $again) 'Interrupted rename not finished.'

        # Uninstall refuses links, foreign tasks, a program still running and a wrong phrase.
        $outside = Join-Path $work 'outside'
        New-Item -ItemType Directory -Path $outside | Out-Null
        Set-Content -LiteralPath "$outside/precious.txt" -Value 'keep'
        New-Item -ItemType $linkType -Path "$alpha/game/Bundles" -Target $outside | Out-Null
        Say @('UNINSTALL alpha',''); Reject { Run uninstall $alpha }
        Require (Test-Path -LiteralPath "$outside/precious.txt") 'Deleted through a link.'
        if ($isWindowsHost) { [IO.Directory]::Delete("$alpha/game/Bundles") } else { Remove-Item -LiteralPath "$alpha/game/Bundles" }
        New-TaskFile $alpha '-File something-else.ps1'
        Say @('UNINSTALL alpha',''); Reject { Run uninstall $alpha }
        $env:CARE_TASKS = ''
        $env:CARE_RUNNING = Join-Path $alpha 'steamcmd/steamcmd.exe'
        Say @('UNINSTALL alpha',''); Reject { Run uninstall $alpha }
        $env:CARE_RUNNING = ''
        Say @('UNINSTALL other',''); Reject { Run uninstall $alpha }
        Require ((Test-Path -LiteralPath "$alpha/server-config.json") -and (Test-Path -LiteralPath "$alpha/game/RustDedicated.exe")) 'A refused uninstall removed files.'

        # Archive: verified copy outside, never inside an installation or through a link.
        Say @('ARCHIVE alpha','n'); Reject { Run archive $alpha @{Destination=$other} }
        New-Item -ItemType $linkType -Path "$work/shortcut" -Target $alpha | Out-Null
        Say @('ARCHIVE alpha','n'); Reject { Run archive $alpha @{Destination="$work/shortcut"} }
        if ($isWindowsHost) { [IO.Directory]::Delete("$work/shortcut") } else { Remove-Item -LiteralPath "$work/shortcut" }
        Say @('ARCHIVE alpha','n')
        $null = Run archive $alpha @{Destination=$away}
        $export = @(Get-ChildItem -LiteralPath $away -Directory)[0].FullName
        Require ((Test-Path -LiteralPath "$export/data/proceduralmap.3500.1337.291.sav") -and
            (Test-Path -LiteralPath "$export/mods/oxide/plugins/Mine.cs") -and
            (Test-Path -LiteralPath "$export/mods/oxide/data/bank.json") -and
            (Test-Path -LiteralPath "$export/mods/extensions/Oxide.Ext.Mine.dll")) 'Archive incomplete.'
        Require (Test-Path -LiteralPath "$alpha/game/RustDedicated.exe") 'Archive removed the server.'

        # Uninstall keeps the world, backups and plugins, removes its own task and frees the ports.
        # It can be run again after stopping part way, here with the program already gone.
        New-TaskFile $alpha ''
        Remove-Item -LiteralPath "$alpha/game/RustDedicated.exe"
        # The menu still opens, so the uninstall can be finished from there.
        Say @(''); $null = Run menu $alpha
        New-Item -ItemType Directory -Path "$alpha/previous/game/server/alpha" | Out-Null
        Set-Content -LiteralPath "$alpha/previous/game/server/alpha/old.sav" -Value 'older world'
        Set-Content -LiteralPath "$alpha/previous/game/RustDedicated.exe" -Value 'older program'
        Say @('UNINSTALL alpha','')
        $said = Run uninstall $alpha
        foreach ($gone in 'game/RustDedicated_Data','steamcmd','management','StartServer.bat','previous/game/RustDedicated.exe','server-config.json','reservation.json') {
            Require (-not (Test-Path -LiteralPath "$alpha/$gone")) "Left behind: $gone"
        }
        foreach ($kept in 'game/server/alpha/proceduralmap.3500.1337.291.sav','game/server/alpha/cfg/users.cfg','game/oxide/plugins/Mine.cs','kept-extensions/Oxide.Ext.Mine.dll','previous/game/server/alpha/old.sav','server.log','uninstalled-server.json','backups') {
            Require (Test-Path -LiteralPath "$alpha/$kept") "Removed: $kept"
        }
        Require ($said.Contains('were kept') -and @(Get-Content -LiteralPath "$work/tasks.json.removed") -ccontains 'WildCat Rust S-1-5-21-1 Alpha backup') "Task or summary wrong: $said"
        $env:CARE_TASKS = ''
        foreach ($text in 'world seed 1337 and world size 3500','installed with framework','save folder name alpha','uninstall -InstallRoot','choose 2') {
            Require ($said.Contains($text)) "Uninstall summary lacks $text : $said"
        }
        & { . "$repo/windows/Common.ps1"; Require (@(Get-Installations $base | Where-Object Root -EQ $alpha).Count -eq 0) 'Uninstalled server still holds ports.' }
        Require ((Run doctor $alpha).Contains('was uninstalled')) 'Doctor misses the uninstall.'
        Reject { Run start $alpha }

        # Another identity refuses the export; a new server with the same save folder takes a kept backup.
        Reject { Run import "$base/Gamma" @{Destination=$export} }
        $stamp = @(Get-ChildItem -LiteralPath "$alpha/backups" -Directory | Sort-Object Name)[-1].FullName
        $fresh = New-Server 'Fresh' 'alpha' 28055
        Start-Sleep -Milliseconds 5
        $null = Run import $fresh @{Destination=$stamp}
        Require (@(Get-ChildItem -LiteralPath "$fresh/backups" -Directory).Count -eq 1) 'Kept backup not imported.'

        # Restoring that archive on the new server brings the plugins and their data back.
        Remove-Item -LiteralPath "$fresh/game/oxide/data/bank.json"
        Set-Content -LiteralPath "$fresh/game/oxide/plugins/Newer.cs" -Value 'added later'
        Set-Content -LiteralPath "$fresh/game/RustDedicated_Data/Managed/Oxide.Rust.dll" -Value 'oxide'
        Start-Sleep -Milliseconds 5
        $null = Run import $fresh @{Destination=$export}
        $name = @(Get-ChildItem -LiteralPath "$fresh/backups" -Directory | Sort-Object Name)[-1].Name
        Say @('RESTORE alpha')
        $null = Run restore $fresh @{Snapshot=$name}
        Require ((Get-Content -LiteralPath "$fresh/game/oxide/data/bank.json") -ceq 'data' -and
            (Test-Path -LiteralPath "$fresh/game/oxide/plugins/Mine.cs") -and -not (Test-Path -LiteralPath "$fresh/game/oxide/plugins/Newer.cs") -and
            (Test-Path -LiteralPath "$fresh/game/RustDedicated_Data/Managed/Oxide.Ext.Mine.dll")) 'Plugins not restored.'
        Require (@(Get-ChildItem -LiteralPath "$fresh/backups" -Recurse -Filter 'Newer.cs').Count -ge 1) 'The replaced plugin was not kept.'
        # The plugin command through the manager: listed, disabled with its phrase, then enabled.
        Say @(''); $said = Run plugins $fresh
        Require ($said.Contains('enabled') -and $said.Contains('Mine') -and $said.Contains('Framework: oxide')) "Plugin list: $said"
        Say @('DISABLE Mine'); $null = Run plugins $fresh @{Disable='mine'}
        Require ((Test-Path -LiteralPath "$fresh/game/oxide/disabled-plugins/Mine.cs") -and -not (Test-Path -LiteralPath "$fresh/game/oxide/plugins/Mine.cs")) 'Not disabled.'
        Say @('enable Mine','ENABLE Mine'); $null = Run plugins $fresh
        Require (Test-Path -LiteralPath "$fresh/game/oxide/plugins/Mine.cs") 'Not enabled again.'
        Require (-not (Test-Path -LiteralPath "$fresh/restore-pending.json")) 'A finished restore left its marker.'
        @{Snapshot=$name; Safety='x'; Work="$fresh/backups/w"; Moves=@()} | ConvertTo-Json | Set-Content -LiteralPath "$fresh/restore-pending.json"
        foreach ($action in 'status','start','backup','uninstall') {
            $message = ''
            try { $null = Run $action $fresh } catch { $message = $_.Exception.Message }
            Require ($message.Contains('was interrupted')) "$action ignored an interrupted restore: $message"
        }
        Require ((Run doctor $fresh).Contains('A restore did not finish')) 'Doctor misses the interrupted restore.'
        Remove-Item -LiteralPath "$fresh/restore-pending.json"

        # restore undo puts back what a cut-off restore moved, sets the rest aside and deletes nothing.
        $cutWork = "$fresh/backups/cut-restore"
        New-Item -ItemType Directory -Path "$cutWork/previous","$fresh/undo-live","$fresh/undo-made" | Out-Null
        Set-Content -LiteralPath "$cutWork/previous/world.txt" -Value 'before'
        Set-Content -LiteralPath "$fresh/undo-live/world.txt" -Value 'half restored'
        Set-Content -LiteralPath "$fresh/undo-made/new.txt" -Value 'put there by the restore'
        function Write-CutNote($Moves) {
            @{Snapshot=$name; Safety='x'; Work=$cutWork; Moves=$Moves} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$fresh/restore-pending.json"
        }
        Write-CutNote @(@{Live="$fresh/undo-live"; Old="$cutWork/previous"; Existed=$true},
            @{Live="$fresh/undo-made"; Old="$cutWork/previous-none"; Existed=$false})
        Say @('wrong phrase'); $message = ''
        try { $null = Run restore $fresh @{Words=@('undo')} } catch { $message = $_.Exception.Message }
        Require ($message -eq 'Cancelled.' -and (Test-Path -LiteralPath "$fresh/restore-pending.json")) "A wrong phrase was accepted: $message"
        Require ((Get-Content -LiteralPath "$fresh/undo-live/world.txt") -ceq 'half restored') 'The cancelled undo moved files.'
        Say @('UNDO RESTORE alpha')
        $said = Run restore $fresh @{Words=@('undo')}
        Require ($said.Contains('are back')) "Undo said: $said"
        Require (-not (Test-Path -LiteralPath "$fresh/restore-pending.json")) 'The undo left its note.'
        Require ((Get-Content -LiteralPath "$fresh/undo-live/world.txt") -ceq 'before') 'The earlier files are not back.'
        Require (-not (Test-Path -LiteralPath "$fresh/undo-made")) 'What the restore made was left in place.'
        Require ((@(Get-ChildItem -LiteralPath "$cutWork/undone" -Recurse -File | Where-Object Name -EQ 'world.txt') | Get-Content) -ceq 'half restored') 'The half-restored files were deleted.'
        # Running it again after an interruption changes nothing more.
        Write-CutNote @(@{Live="$fresh/undo-live"; Old="$cutWork/previous"; Existed=$true},
            @{Live="$fresh/undo-made"; Old="$cutWork/previous-none"; Existed=$false})
        Say @('UNDO RESTORE alpha'); $null = Run restore $fresh @{Words=@('undo')}
        Require ((Get-Content -LiteralPath "$fresh/undo-live/world.txt") -ceq 'before' -and -not (Test-Path -LiteralPath "$fresh/restore-pending.json")) 'A second undo changed the files.'
        # A note that points outside the server folder is refused.
        Write-CutNote @(@{Live="$base/outside"; Old="$cutWork/previous"; Existed=$true})
        Say @('UNDO RESTORE alpha'); $message = ''
        try { $null = Run restore $fresh @{Words=@('undo')} } catch { $message = $_.Exception.Message }
        Require ($message.Contains('cannot be read')) "A note pointing outside was accepted: $message"
        Remove-Item -LiteralPath "$fresh/restore-pending.json"
        $message = ''
        try { $null = Run restore $fresh @{Words=@('undo')} } catch { $message = $_.Exception.Message }
        Require ($message.Contains('No restore is waiting')) "Undo without a note: $message"

        # A power cut between the two moves of an update leaves no game folder. rollback puts it back.
        $cut = New-Server 'Cut' 'cut' 28045
        $record = Get-Tree "$cut/game"
        New-Item -ItemType Directory -Path "$cut/previous/candidate" | Out-Null
        Set-Content -LiteralPath "$cut/previous/candidate/new.txt" -Value 'new build'
        [IO.Directory]::Move("$cut/game","$cut/previous/game")
        Set-Content -LiteralPath "$cut/previous/manifest.json" -Value $record
        foreach ($action in 'status','start','backup','update','uninstall','wipe','players') {
            $message = ''
            try { $null = Run $action $cut } catch { $message = $_.Exception.Message }
            Require ($message.Contains('Run rollback')) "$action on an interrupted switch: $message"
        }
        Require ((Run doctor $cut).Contains('[FAIL] Version switch')) 'Doctor misses the interrupted switch.'
        Say @('no'); Reject { Run rollback $cut }
        Require (-not (Test-Path -LiteralPath "$cut/game")) 'Recovered without the phrase.'
        Set-Content -LiteralPath "$cut/previous/game/extra.txt" -Value 'changed'
        Say @('RECOVER cut'); Reject { Run rollback $cut }
        Remove-Item -LiteralPath "$cut/previous/game/extra.txt"
        Say @('RECOVER cut'); $null = Run rollback $cut
        Require ((Get-Tree "$cut/game") -ceq $record -and -not (Test-Path -LiteralPath "$cut/previous")) 'Not recovered exactly.'
        Require (@(Get-ChildItem -LiteralPath $cut -Recurse -Filter 'new.txt').Count -eq 1) 'The unfinished download was lost.'
        $null = Run status $cut
        Remove-Item -LiteralPath $cut -Recurse -Force

        # The unattended rollback only renames folders, and keeps what it replaces.
        $back = New-Server 'Back' 'back' 28065
        $record = Get-Tree "$back/game"
        New-Item -ItemType Directory -Path "$back/previous" | Out-Null
        Copy-Item -LiteralPath "$back/game" -Destination "$back/previous/game" -Recurse
        Set-Content -LiteralPath "$back/previous/manifest.json" -Value $record
        Set-Content -LiteralPath "$back/game/new.txt" -Value 'new build'
        & {
            . "$repo/windows/Common.ps1"; . "$repo/windows/Update.ps1"
            function Assert-Private($Path) { $null = Get-Item -LiteralPath $Path -Force -ErrorAction Stop }
            Restore-PreviousGame $back
        }
        Require ((Get-Tree "$back/game") -ceq $record -and -not (Test-Path -LiteralPath "$back/previous") -and
            @(Get-ChildItem -LiteralPath $back -Recurse -Filter 'new.txt').Count -eq 1) 'Rename rollback.'
        Remove-Item -LiteralPath $back -Recurse -Force

        # A due run stopped by anything, here an interrupted switch, announces the missed wipe.
        $late = New-Server 'Late' 'late' 28075
        Say @('https://example.com/hook/x'); $null = Run notify $late @{Words=@('set')}
        [ordered]@{First=(Get-Date -Format 'yyyy-MM-dd'); Days=7; Last=''; Enabled=$true} | ConvertTo-Json | Set-Content -LiteralPath "$late/wipe.json"
        $held = [IO.File]::Open("$late/manager.lock",'OpenOrCreate','ReadWrite','None')
        try { Reject { Run due $late } } finally { $held.Dispose() }
        Require (Test-Path -LiteralPath "$late/notify-last-wipe-failed.txt") 'A missed wipe was silent.'
        Remove-Item -LiteralPath $late -Recurse -Force

        # A power cut between the two moves of a wipe leaves no world folder. wipe puts it back.
        $bare = New-Server 'Bare' 'bare' 28085
        $live = "$bare/game/server/bare"
        $record = Get-Tree $live
        $aside = [guid]::NewGuid().ToString()
        New-Item -ItemType Directory -Path "$bare/$aside" | Out-Null
        [IO.Directory]::Move($live,"$bare/$aside/previous")
        [ordered]@{Identity='bare'; Work=$aside} | ConvertTo-Json | Set-Content -LiteralPath "$bare/wipe-pending.json"
        foreach ($action in 'status','start','backup','update','uninstall','players') {
            $message = ''
            try { $null = Run $action $bare } catch { $message = $_.Exception.Message }
            Require ($message.Contains('Run wipe')) "$action on an interrupted wipe: $message"
        }
        Require ((Run doctor $bare).Contains('[FAIL] Wipe')) 'Doctor misses the interrupted wipe.'
        Say @('no'); Reject { Run wipe $bare }
        Require (-not (Test-Path -LiteralPath $live)) 'Recovered without the phrase.'
        Say @('RECOVER bare'); $null = Run wipe $bare
        Require ((Get-Tree $live) -ceq $record -and -not (Test-Path -LiteralPath "$bare/wipe-pending.json")) 'World not put back.'

        # A command that acts on the server takes over from an unfinished update; reading does not,
        # and nothing is touched while the server is busy.
        $unfinished = "$bare/auto-update-pending.json"
        function Set-Unfinished { [ordered]@{From='x'; Key='1'; Phase='stop'; Attempts=0; Written=[datetime]::UtcNow.Ticks} | ConvertTo-Json | Set-Content -LiteralPath $unfinished }
        Set-Unfinished
        $null = Run status $bare; $null = Run config $bare @{Words=@('show')}
        Require (Test-Path -LiteralPath $unfinished) 'Reading took over.'
        $held = [IO.File]::Open("$bare/manager.lock",'OpenOrCreate','ReadWrite','None')
        try { Reject { Run confirm $bare } } finally { $held.Dispose() }
        Require (Test-Path -LiteralPath $unfinished) 'Settled while busy.'
        foreach ($action in 'confirm','wipe') {
            Set-Unfinished
            Say @('no','no')
            try { $null = Run $action $bare @{Scope='map'} } catch {}
            Require (-not (Test-Path -LiteralPath $unfinished)) "$action did not take over."
        }
        Remove-Item -LiteralPath $bare -Recurse -Force

        # History and notifications through the manager, and nothing of them left after uninstall.
        $delta = New-Server 'Delta' 'delta' 28055
        $null = Run history $delta @{Words=@('on')}
        Require ((Run history $delta).Contains('History recording is on')) 'history'
        Say @('https://example.com/hook/abc'); $null = Run notify $delta @{Words=@('set')}
        $said = Run notify $delta; Require ($said.Contains('Notifications are on')) "notify: $said"
        Say @('UNINSTALL delta',''); $null = Run uninstall $delta
        Require (-not (Test-Path -LiteralPath "$delta/notify.json") -and -not (Test-Path -LiteralPath "$delta/history.on")) 'Opt-ins left after uninstall.'
        Remove-Item -LiteralPath $delta -Recurse -Force

        # Data removal is a separate step: a copy elsewhere first, then its own phrase.
        Say @(''); $said = Run uninstall $alpha
        Require ($said.Contains('uninstall -InstallRoot') -and $said.Contains($alpha)) "No way back offered: $said"
        # The printed command is the one that works: paste it, and it reaches the same question.
        $command = @($said -split "`r?`n" | Where-Object { $_.StartsWith('& ') })[0]
        Require ($command.Contains($manager.Replace("'","''"))) "Wrong command: $command"
        if ($isWindowsHost) {
            # The wizard reaches the same step.
            Say @('2',''); $said = & "$package/Install-RustServer.ps1" -InstallRoot $alpha 6>&1 | Out-String -Width 4096
            Require ($said.Contains('Everything is kept')) "The wizard does not reach data removal: $said"
            Say @('1'); Reject { & "$package/Install-RustServer.ps1" -InstallRoot $alpha 6>$null }
            # Option 6 hands over to the remote client's menu and changes nothing here.
            Set-Content -LiteralPath "$package/Remote-RustServer.ps1" -Encoding ASCII -Value 'param([string]$Command); Write-Host "REMOTE $Command"'
            Say @('6'); $said = & "$package/Install-RustServer.ps1" -InstallRoot $alpha 6>&1 | Out-String -Width 4096
            Require ($said.Contains('[6] Manage a remote server') -and $said.Contains('REMOTE menu')) "Option 6 does not open the remote menu: $said"
            Say @('7'); Reject { & "$package/Install-RustServer.ps1" -InstallRoot $alpha 6>$null }
        }
        Say @('no'); Reject { Run uninstall $alpha @{Destination=$away} }
        Require (Test-Path -LiteralPath "$alpha/game/server/alpha") 'Deleted without the phrase.'
        Start-Sleep -Milliseconds 5
        Say @('DELETE DATA alpha')
        $null = Run uninstall $alpha @{Destination=$away}
        Require (-not (Test-Path -LiteralPath $alpha)) 'Data not deleted.'
        Require (@(Get-ChildItem -LiteralPath $away -Directory).Count -eq 3) 'No copy before deleting.'
        $last = @(Get-ChildItem -LiteralPath $away -Directory | Sort-Object Name)[-1].FullName
        foreach ($name in 'data/proceduralmap.3500.1337.291.sav','mods/kept-extensions/Oxide.Ext.Mine.dll','mods/oxide/plugins/Mine.cs') {
            Require (Test-Path -LiteralPath "$last/$name") "The last copy before deleting lacks $name"
        }
        Require ((Get-Tree $other) -ceq $untouched) 'Another server changed.'
    } finally {
        $env:CARE_RUNNING = ''; $env:CARE_TASKS = ''; $env:CARE_WINDOW = ''
        $env:WILDCAT_PLAIN = $previousPlain
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
Write-Host 'Uninstall, rename, clone, archive, doctor and support report checks passed with stand-in Windows queries.'

# The menu leaves when its folder stops being a server, instead of looping on the old name.
& {
    . "$PSScriptRoot/../windows/Common.ps1"
    . "$PSScriptRoot/../windows/Interface.ps1"
    function Show-Banner {}
    function Test-UiHold { $false }
    $base = Join-Path ([IO.Path]::GetTempPath()) ('Menu ' + [guid]::NewGuid())
    $names = @(Get-MenuItems | ForEach-Object Name)
    try {
        foreach ($action in 'rename','uninstall','archive') {
            $root = Join-Path $base $action
            New-Item -ItemType Directory -Path $root | Out-Null
            Set-Content -LiteralPath "$root/server-config.json" -Value '{}'
            $manager = Join-Path $base "$action.ps1"
            Set-Content -LiteralPath $manager -Value 'param($Action,$InstallRoot) if ($Action -ne "dashboard") { Remove-Item -LiteralPath (Join-Path $InstallRoot "server-config.json") }'
            $asked = @{Count=0}
            $pick = [string](1 + $names.IndexOf($action))
            function Read-Host { param($Prompt) $asked.Count++; if ($asked.Count -le 3) { $pick } }
            $said = Show-Management $root $manager 6>&1 | Out-String
            Require ($asked.Count -eq 1 -and $said.Contains('no longer a server')) "Menu stayed after $action ($($asked.Count) prompts)."
        }
    } finally { Remove-Item -LiteralPath $base -Recurse -Force }
}
Write-Host 'Menu leaving check passed.'

# With a person at the console each result and each help text is held, and every action shows its path.
& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    function Show-Banner {}
    function Test-UiHold { $true }
    $names = @(Get-MenuItems | ForEach-Object Name)
    $items = @(Get-MenuItems)
    $shown = @(Get-MenuSelection $items 'beginner' '')
    $hidden = $items[@(0..($items.Count-1) | Where-Object { $_ -notin $shown })[0]].Name
    $replies = [Collections.Queue]::new()
    foreach ($entry in @('?','','?1','',[string](1 + $names.IndexOf('Help')),'','')) { $replies.Enqueue($entry) }
    function Read-Host { param($Prompt) $replies.Dequeue() }
    $said = Show-Management 'Example' 'unused' 6>&1 | Out-String
    Require ($replies.Count -eq 0) "Results were not held ($($replies.Count) replies unused)."
    Require ($said.Contains('Main menu > Help')) 'The menu path is missing.'
    Require ($said.Contains("] ${hidden}: ")) "Help did not list the hidden entry $hidden."
}
Write-Host 'Menu holding check passed.'

& {
    . "$PSScriptRoot/../windows/Theme.ps1"
    $text = 'Crash restart is on but nothing is watching. Restart the server, or turn crash-restart off and on.'
    $lines = @(Split-UiText $text 40)
    Require ($lines.Count -gt 1 -and -not @($lines | Where-Object Length -gt 40).Count) 'Text was not wrapped to the width.'
    Require (($lines -join ' ') -ceq $text) 'Wrapping changed the words.'
    Require ((@(Split-UiText ('x' * 45) 20) -join '') -ceq ('x' * 45)) 'A long word was lost.'
    Require (@(Split-UiText '' 20).Count -eq 1) 'An empty value printed no row.'
}
Write-Host 'Narrow terminal wrapping check passed.'

# Notifications: the address is never readable in files, output or the support report, and sending never fails.
& {
    . "$PSScriptRoot/../windows/Common.ps1"
    function Assert-Private($Path) {}
    $root = Join-Path ([IO.Path]::GetTempPath()) ('Notify ' + [guid]::NewGuid())
    $secretPart = 'Zz' + [guid]::NewGuid().ToString('N')
    $address = "https://discord.example/api/webhooks/123/$secretPart"
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        Set-Content -LiteralPath "$root/server-config.json" -Value '{"Hostname":"My Server"}'
        $script:posts = [Collections.Generic.List[object]]::new()
        $script:status = 204
        function Invoke-WebRequest { param($Uri,$Method,$ContentType,$Body,[switch]$UseBasicParsing,$TimeoutSec,$MaximumRedirection,$ErrorAction)
            if (-not $script:status) { throw "Could not reach $Uri" }
            $script:posts.Add([pscustomobject]@{Uri=$Uri; Body=[Text.Encoding]::UTF8.GetString($Body); Timeout=$TimeoutSec; Redirects=$MaximumRedirection})
            [pscustomobject]@{StatusCode=$script:status} }
        function Read-Host { param($Prompt,[switch]$AsSecureString) $script:answer }
        Send-Notice $root 'crash'
        Require ($script:posts.Count -eq 0) 'Sent while off.'
        foreach ($bad in 'http://discord.example/x','https://user:pw@discord.example/x','https://discord.example/a b','discord.example') {
            $script:answer = $bad
            Reject { Invoke-NotifyCommand $root @('set') 6>$null }
        }
        Reject { Invoke-NotifyCommand $root @('set',$address) 6>$null }
        Require (-not (Test-NotifyEnabled $root)) 'A refused address was stored.'
        $script:answer = $address
        $said = Invoke-NotifyCommand $root @('set') 6>&1 | Out-String
        $script:answer = "$address/second"
        $said += Invoke-NotifyCommand $root @('set') 6>&1 | Out-String
        $said += Invoke-NotifyCommand $root @('test') 6>&1 | Out-String
        $said += Invoke-NotifyCommand $root @() 6>&1 | Out-String
        Require ($script:posts.Count -eq 1 -and $script:posts[0].Uri -ceq "$address/second" -and $script:posts[0].Timeout -eq 10 -and $script:posts[0].Redirects -eq 0) 'Test message not sent as expected.'
        $body = $script:posts[0].Body | ConvertFrom-Json
        Require ($body.content -ceq 'Rust server My Server: Test message. Notifications work.' -and @($body.allowed_mentions.parse).Count -eq 0) "Not Discord style: $($script:posts[0].Body)"
        Require (-not $said.Contains($secretPart)) "The address was printed: $said"
        foreach ($file in Get-ChildItem -LiteralPath $root -File) {
            Require (-not (Get-Content -Raw -LiteralPath $file.FullName).Contains($secretPart)) "The address is readable in $($file.Name)."
        }
        Require (@(Get-ChildItem -LiteralPath $root -Filter 'notify.json*').Count -eq 1) 'An earlier address was kept.'
        Send-Notice $root 'crash'; Send-Notice $root 'crash'; Send-Notice $root 'wipe-done'
        Require ($script:posts.Count -eq 3) 'The same notice must be limited, others not.'
        foreach ($state in 500,0) {
            $script:status = $state
            $said = & { Send-Notice $root $(if ($state) { 'update-done' } else { 'update-failed' }) } 3>&1 | Out-String
            Require ($said.Contains('could not be sent') -and -not $said.Contains($secretPart)) "Failure text: $said"
            $message = ''
            try { Invoke-NotifyCommand $root @('test') 6>$null } catch { $message = $_.Exception.Message }
            Require ($message -and -not $message.Contains($secretPart)) "Test failure: $message"
        }
        Set-Content -LiteralPath "$root/notify.json" -Value '{broken'
        Send-Notice $root 'restart-limit' 3>$null
        Invoke-NotifyCommand $root @('off') 6>$null
        Require (-not (Test-NotifyEnabled $root)) 'Not switched off.'

        # A failed backup is reported and still fails; its notice cannot replace the error.
        & {
            $script:notices = @()
            function Send-Notice($Root,$Kind) { $script:notices += $Kind }
            function Save-Snapshot { throw 'Storage full' }
            $message = ''
            try { New-IdentityBackup $root $root } catch { $message = $_.Exception.Message }
            Require ($message -ceq 'Storage full' -and ($script:notices -join ',') -ceq 'backup-failed') "Backup failure: $message $($script:notices)"
        }
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Notification checks passed.'

# Players, announcements, moderation and the console lines that are refused.
& {
    foreach ($name in 'Common','Interface','Lifecycle','Players') { . "$PSScriptRoot/../windows/$name.ps1" }
    function Assert-Private($Path) {}
    foreach ($bad in 'quit','  QUIT','"quit"','global.quit','restart 0','server.stop','rcon.password x','status; quit',"status`nquit",('a'*401),'') {
        Reject { Assert-ConsoleLine $bad }
    }
    foreach ($good in 'status','server.fps','say "hello there"',"say `"S$([char]0xe3)o Paulo`"") { Assert-ConsoleLine $good }

    $playerJson = @('[CHAT] someone[1/76561198000000001] : [{"SteamID":"fake"}]','[','  {','    "SteamID": "76561198000000001",','    "DisplayName": "Ann [x]",','    "Ping": 12,','    "ConnectedSeconds": 120','  }',']','(Filename: x Line: 1)') -join "`r`n"
    $found = Find-ConsoleJson $playerJson 'playerlist'
    Require ($found -and @($found.Items).Count -eq 1 -and $found.Items[0].SteamID -ceq '76561198000000001') 'Player list not read.'
    $found = Find-ConsoleJson "> playerlist`n[]`n" 'playerlist'
    Require ($null -eq $found -and $null -eq (Find-ConsoleJson "> playerlist`n[`n]`n" 'playerlist')) 'A bare [] in the log counted as a reply.'
    Require ($null -eq (Find-ConsoleJson "[CHAT] a : []`nSaved 5 ents`n[ 1, 2 ]" 'playerlist')) 'Read a player list from other text.'
    $info = Find-ConsoleJson "{`n  `"Hostname`": `"x`",`n  `"Framerate`": 57.5`n}" 'serverinfo'
    Require ($info.Items[0].Framerate -eq 57.5) 'serverinfo not read.'
    Require ($null -eq (Find-ConsoleJson "{`n  `"Hostname`": `"x`"`n}" 'serverinfo')) 'Accepted serverinfo without a frame rate.'

    $root = Join-Path ([IO.Path]::GetTempPath()) ('Players ' + [guid]::NewGuid())
    $InstallRoot = $root
    $identityDir = Join-Path $root 'identity'
    $cfg = Join-Path $identityDir 'cfg'
    $logFile = Join-Path $root 'server.log'
    $exe = 'example.exe'
    $conf = [pscustomobject]@{Bind='127.0.0.1'; QueryPort=28017}
    try {
        New-Item -ItemType Directory -Path $cfg | Out-Null
        $script:process = $null
        $script:sent = [Collections.Generic.List[string]]::new()
        $script:answers = [Collections.Queue]::new()
        $script:effect = {}
        function Get-ServerProcess { $script:process }
        function Start-Sleep { param($Milliseconds,$Seconds) }
        function Get-PlayerCount { '2/50' }
        function New-IdentityBackup { param($Root,$Source) $script:backups++ }
        function Read-Host { param($Prompt) if ($script:answers.Count) { $script:answers.Dequeue() } }
        function Send-ConsoleLine($Process,[string]$Line) { Assert-ConsoleLine $Line; $script:sent.Add($Line); & $script:effect $Line }
        function Say([string[]]$Values) { $script:answers.Clear(); foreach ($value in $Values) { $script:answers.Enqueue($value) } }
        $id = '76561198000000009'
        $owner = '76561198000000002'
        $bans = Join-Path $cfg 'bans.cfg'
        Set-Content -LiteralPath "$cfg/users.cfg" -Value "ownerid $owner `"`" `"`""

        # Stopped: the ban list file is edited, other lines stay byte for byte, unban backs up first.
        $script:backups = 0
        Require ((Show-Players $conf 6>&1 | Out-String).Contains('not running')) 'Stopped players.'
        Reject { Invoke-Moderation 'kick' $cfg @($id) }
        Reject { Send-Announcement @('hello') }
        [IO.File]::WriteAllText($bans,"// kept`r`nbanid 76561198000000005 `"a`" `"b`"`r`n")
        Say @('no'); Reject { Invoke-Moderation 'ban' $cfg @($id) 6>$null }
        Say @("BAN $id"); Invoke-Moderation 'ban' $cfg @($id,'cheating','again') 6>$null
        Require ([IO.File]::ReadAllText($bans) -ceq "// kept`r`nbanid 76561198000000005 `"a`" `"b`"`r`nbanid $id `"banned`" `"cheating again`"`r`n") 'Wrong ban file.'
        Say @("BAN $id"); Invoke-Moderation 'ban' $cfg @($id) 6>$null
        Require (@(Select-String -LiteralPath $bans -SimpleMatch $id).Count -eq 1) 'Banned twice.'
        Say @("BAN $owner"); Reject { Invoke-Moderation 'ban' $cfg @($owner) 6>$null }
        Require ($script:backups -eq 0) 'A ban needs no backup.'
        Say @("UNBAN $id"); Invoke-Moderation 'unban' $cfg @($id) 6>$null
        Require ($script:backups -eq 1 -and [IO.File]::ReadAllText($bans) -ceq "// kept`r`nbanid 76561198000000005 `"a`" `"b`"`r`n") 'Wrong unban.'
        Say @("UNBAN $id"); Reject { Invoke-Moderation 'unban' $cfg @($id) 6>$null }
        foreach ($bad in @(@('123'),@($id,'say "x"'),@($id,'a;quit'),@($id,'a\b'))) { Reject { Invoke-Moderation 'ban' $cfg $bad 6>$null } }
        Require ($script:sent.Count -eq 0) 'Typed into a stopped server.'

        # Running: success is claimed only when the saved ban list shows it.
        $script:process = [pscustomobject]@{Id=1}
        Set-Content -LiteralPath $logFile -Value 'start'
        $said = & { Say @("BAN $id"); Invoke-Moderation 'ban' $cfg @($id) } 6>&1 3>&1 | Out-String
        Require ($said.Contains('Sent, not confirmed') -and -not $said.Contains('Confirmed in')) "Claimed an unseen ban: $said"
        Require (($script:sent -join '|') -ceq "banid $id `"banned`" `"No reason given`"|kick $id `"No reason given`"|server.writecfg") "Ban lines: $($script:sent -join '|')"
        $script:effect = { param($Line) if ($Line -eq 'server.writecfg') { Add-Content -LiteralPath $bans -Value "banid $id `"x`" `"y`" -1" } }
        $said = & { Say @("BAN $id"); Invoke-Moderation 'ban' $cfg @($id) } 6>&1 3>&1 | Out-String
        Require ($said.Contains('Confirmed in the saved ban list') -and $said.Contains('disconnected is not confirmed')) "Ban: $said"
        $script:effect = { param($Line) if ($Line -eq 'server.writecfg') { Set-Content -LiteralPath $bans -Value '// none' } }
        $said = & { Say @("UNBAN $id"); Invoke-Moderation 'unban' $cfg @($id) } 6>&1 3>&1 | Out-String
        Require ($said.Contains('no longer holds')) "Unban: $said"
        $script:sent.Clear()
        $script:effect = { param($Line) Add-Content -LiteralPath $logFile -Value "> $Line$([char]27)[31m","password 1234" }
        $said = & { Say @('y'); Send-Announcement @('Restart','soon') } 6>&1 3>&1 | Out-String
        Require ($script:sent[0] -ceq 'say "Restart soon"' -and $said.Contains('Sent, not confirmed') -and -not $said.Contains('password') -and -not $said.Contains([string][char]27)) "Say: $said"
        Say @('n'); Reject { Send-Announcement @('x') 6>$null }
        Reject { Send-Announcement @('a"b') 6>$null }
        Reject { Invoke-ConsoleCommandLine @('quit') 6>$null }
        $script:effect = {}
        $said = & { Show-Players $conf } 6>&1 3>&1 | Out-String
        Require ($said.Contains('2/50') -and $said.Contains('Sent, not confirmed')) "Unreadable list: $said"
        function Get-PlayerCount { '0/50' }
        $script:sent.Clear()
        Require ((Show-Players $conf 6>&1 | Out-String).Contains('Nobody is connected') -and -not $script:sent.Count) 'Asked an empty server.'
        function Get-PlayerCount { '2/50' }
        $script:effect = { param($Line) Add-Content -LiteralPath $logFile -Value $playerJson }
        $said = & { Show-Players $conf } 6>&1 3>&1 | Out-String
        Require ($said.Contains('Ann [x]') -and $said -match '76561198000000001\s+12\s+2\s') "Player table: $said"

        # History: unknown stays empty, storage is bounded, and no names are stored.
        function Test-Listening($Process) { $true }
        $state = @{FpsMisses=0}
        $script:effect = { param($Line) Add-Content -LiteralPath $logFile -Value '{','  "Framerate": 42','}' }
        Save-HistorySample $root $conf $script:process $state
        $script:effect = {}
        $script:sent.Clear()
        1..5 | ForEach-Object { Save-HistorySample $root $conf $script:process $state }
        Require ($script:sent.Count -eq 3) 'Kept typing although nothing can be read back.'
        function Get-PlayerCount {}
        Save-HistorySample $root $conf $script:process $state
        $samples = @(Get-HistorySamples $root)
        Require ($samples.Count -eq 6 -and $samples[0].Players -eq 2 -and $samples[0].Fps -eq 42 -and $null -eq $samples[1].Fps) "Samples: $($samples.Count)"
        Require ((Get-Content -Raw -LiteralPath "$root/history.csv") -cnotmatch '7656|Ann') 'Names or IDs in history.'
        $said = Show-History $root 6>&1 | Out-String
        Require ($said -match '2/2' -and $said -match '42/42' -and $said.Contains('FPS -')) "History view: $said"
        $HistoryLimit = 4
        Add-HistorySample $root 1 $null
        Require (@(Get-Content -LiteralPath "$root/history.csv").Count -eq 4) 'History not bounded.'
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Player, moderation and history checks passed.'

# A frozen server: when it counts, when it may be closed, and what the crash restart watch then does.
& {
    foreach ($name in 'Common','Interface','Lifecycle') { . "$PSScriptRoot/../windows/$name.ps1" }
    function Assert-Private($Path) {}
    $state = @{Answered=$false; Misses=0; LogLength=-1L}
    foreach ($i in 1..20) { Require (-not (Test-ServerHung $state $false 10)) 'A loading server counted as frozen.' }
    $null = Test-ServerHung $state $true 10
    foreach ($i in 1..($HangChecks-1)) { Require (-not (Test-ServerHung $state $false 10)) 'Too soon.' }
    Require (-not (Test-ServerHung $state $false 11)) 'A server still writing its log counted as frozen.'
    foreach ($i in 1..($HangChecks-1)) { Require (-not (Test-ServerHung $state $false 11)) 'Too soon after activity.' }
    Require (Test-ServerHung $state $false 11) 'Frozen server missed.'
    Require (Test-ServerHung $state $false 11) 'Only one chance to close a frozen server.'

    $root = Join-Path ([IO.Path]::GetTempPath()) ('Hang ' + [guid]::NewGuid())
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        $settings = $c.Clone(); $settings.InstallRoot = $root; $settings.CrashRestart = $true
        $file = Join-Path $root 'server-config.json'
        Write-JsonFile $file $settings
        $script:watching = $true
        function Test-CrashWatching($Root) { $script:watching }
        function New-Frozen {
            $fake = [pscustomobject]@{Id=77; HasExited=$false; Killed=$false}
            $fake | Add-Member ScriptMethod Kill { $this.Killed = $true }
            return $fake
        }
        $p = New-Frozen
        Require (-not (Stop-HungServer $root $p) -and -not $p.Killed) 'Closed without opting in.'
        $settings.HangRestart = $true; Write-JsonFile $file $settings
        Require (Test-ObserverWanted $root) 'Nothing would watch for a freeze.'
        $script:watching = $false
        Require (-not (Stop-HungServer $root $p)) 'Closed with no watch to start it again.'
        $script:watching = $true
        $held = [IO.File]::Open("$root/manager.lock",'OpenOrCreate','ReadWrite','None')
        try { Require (-not (Stop-HungServer $root $p)) 'Closed during maintenance.' } finally { $held.Dispose() }
        Set-Content -LiteralPath "$root/crash-restart.history" -Value @(1..3 | ForEach-Object { [datetime]::UtcNow.Ticks })
        Require (-not (Stop-HungServer $root $p 6>$null) -and -not $p.Killed) 'Closed past the restart limit.'
        Remove-Item -LiteralPath "$root/crash-restart.history"
        Require ((Stop-HungServer $root $p 6>$null) -and $p.Killed -and (Get-Content -LiteralPath "$root/crash-restart.hung") -ceq '77') 'Not closed.'

        # A closed frozen server ends with the code of a quit, and is still restarted; once only.
        $CrashDelays = @(0,0,0)
        $script:launches = 0
        $script:notices = @()
        function Send-Notice($Root,$Kind) { $script:notices += $Kind }
        function Start-Observer($Root) {}
        function New-Ended([int]$Id) {
            $fake = [pscustomobject]@{Id=$Id; Handle=1; ExitCode=-1}
            $fake | Add-Member ScriptMethod WaitForExit { param($timeout) return $true }
            return $fake
        }
        function Get-ServerProcess { if (-not $script:launches) { New-Ended 77 } }
        function Invoke-CrashRestart($Root,$Token) { $script:launches++; return (New-Ended 78) }
        Set-Content -LiteralPath "$root/crash-restart.hung" -Value 77
        Enable-CrashWatch $root
        Require (-not (Test-Path -LiteralPath "$root/crash-restart.hung")) 'An old mark survived arming.'
        Set-Content -LiteralPath "$root/crash-restart.hung" -Value 77
        Invoke-CrashWatch $root 6>$null
        Require ($script:launches -eq 1 -and -not (Test-Path -LiteralPath "$root/crash-restart.hung") -and $script:notices.Count -eq 0) "Frozen restart: $($script:launches) $($script:notices)"
        # A real crash is announced, and giving up too.
        function Get-ServerProcess { if (-not $script:launches) { $p = New-Ended 77; $p.ExitCode = 3; $p } }
        function Invoke-CrashRestart($Root,$Token) { $script:launches++; $p = New-Ended 78; $p.ExitCode = 3; return $p }
        $script:launches = 0
        Enable-CrashWatch $root
        Invoke-CrashWatch $root 6>$null
        Require (($script:notices -join ',') -ceq 'crash,crash,crash,crash,restart-limit') "Notices: $($script:notices -join ',')"

        # A frozen server that cannot be closed at once is tried again at every check, and reported once.
        & {
            $HealthSeconds = 0
            $script:notices = @(); $script:tries = 0; $script:checks = 0; $script:watching = $true
            function Test-NotifyEnabled($Root) { $true }
            function Get-PlayerCount { $script:checks++; if ($script:checks -eq 1) { '0/50' } }
            function Get-LogLength { 5L }
            function Stop-HungServer($Root,$Process,[switch]$Quiet) { $script:tries++; return $false }
            function Get-ServerProcess {
                $fake = [pscustomobject]@{Id=1; Handle=1; ExitCode=0; Waits=0}
                $fake | Add-Member ScriptMethod WaitForExit { param($timeout) $this.Waits++; return $this.Waits -gt ($HangChecks + 5) }
                return $fake
            }
            Set-Content -LiteralPath "$root/observer.armed" -Value 'token'
            Invoke-Observer $root 6>$null
            Require ($script:tries -ge 4 -and ($script:notices -join ',') -ceq 'hang') "Frozen retries: $($script:tries), $($script:notices -join ',')"
        }

        # The monitor itself: an unexpected end is reported unless the watch handles it.
        function Test-NotifyEnabled($Root) { $true }
        foreach ($case in @(@(5,$false,'crash'),@(5,$true,''),@(0,$false,''),@(-1,$false,''))) {
            $script:notices = @()
            $script:watching = $case[1]
            Set-Content -LiteralPath "$root/observer.armed" -Value 'token'
            function Get-ServerProcess {
                $fake = [pscustomobject]@{Id=1; Handle=1; ExitCode=$case[0]; Waits=0}
                $fake | Add-Member ScriptMethod WaitForExit { param($timeout) $this.Waits++; return $this.Waits -gt 1 }
                return $fake
            }
            Invoke-Observer $root
            Require (($script:notices -join ',') -ceq $case[2]) "Monitor, exit $($case[0]), watched $($case[1]): $($script:notices)"
        }
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Frozen server and monitor checks passed.'

# An update started long after its task reads the settings as they are now, in the real start and stop.
& {
    foreach ($name in 'Common','Interface','Frameworks','Plugins','Lifecycle','Maintenance','Update','Instances','AutoUpdate') { . "$PSScriptRoot/../windows/$name.ps1" }
    function Assert-Private($Path) {}
    $root = Join-Path ([IO.Path]::GetTempPath()) ('Fresh ' + [guid]::NewGuid())
    try {
        $InstallRoot = $root
        $gameDir = Join-Path $root 'game'
        $identityDir = Join-Path $gameDir 'server/rustserver'
        $logFile = Join-Path $root 'server.log'
        $exe = 'example.exe'
        New-Item -ItemType Directory -Path "$identityDir/cfg" | Out-Null
        Set-Content -LiteralPath $logFile -Value 'start'
        $now = $c.Clone(); $now.InstallRoot = $root; $now.CrashRestart = $false
        $now.Seed = 4242; $now.GamePort = 29015; $now.QueryPort = 29017; $now.RconPort = 29016
        Write-JsonFile (Join-Path $root 'server-config.json') $now
        Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true})
        # What the task read when it began, before a wipe or an edit changed it.
        $c = [pscustomobject]$now.Clone(); $c.Seed = 1; $c.GamePort = 28015; $c.QueryPort = 28017; $c.RconPort = 28016
        $save = Join-Path $identityDir "proceduralmap.$($now.WorldSize).4242.250.sav"
        $world = @{Process=$null; Line=''; CloseCode=0; Undone=$false}
        function New-Running {
            $fake = [pscustomobject]@{Id=5; Handle=1; HasExited=$false; ExitCode=0; ExitTime=[datetime]::Now}
            $fake | Add-Member ScriptMethod WaitForExit { param($timeout) return $this.HasExited }
            return $fake
        }
        $world.Process = New-Running
        function Get-Date { param($Format) $at = [datetime]::new(2026,1,1,4,0,0); if ($Format) { $at.ToString($Format) } else { $at } }
        function Start-Sleep { param($Seconds,$Milliseconds)
            if ($world.CloseCode -and $Seconds -eq 5) { $world.Process.ExitCode = $world.CloseCode; $world.Process.HasExited = $true }
        }
        function Assert-TaskPolicy {}
        function Assert-ServerCredential($File) {}
        function Test-ManagementCurrent($Root,$Manager) { $true }
        function Assert-UpdateSpace($Root) {}
        function Restore-PreviousGame($Root) { $world.Undone = $true }
        function Assert-StartIsolated($Config,$Installations) {}
        function Get-Installations($Parent) {}
        function Get-UpdateNeed($Config,$Root) { [pscustomobject]@{What='game build 2'; Key='2'; Waiting=$false; Framework='none'} }
        function Switch-Game($Root,$Config,$Mode,$Framework,[switch]$Approved) {}
        function Get-ServerProcess { if ($world.Process -and -not $world.Process.HasExited) { $world.Process } }
        function Send-ServerCommand($Process,$Command) {
            if ($Command -eq 'server.save') { Add-Content -LiteralPath $logFile -Value 'Saving complete'; Set-Content -LiteralPath $save -Value 'world' }
            else { Set-Content -LiteralPath $save -Value 'world at exit'; $Process.ExitTime = [datetime]::Now; $Process.HasExited = $true }
            # A file time can read a few milliseconds earlier than the clock the request was timed with.
            (Get-Item -LiteralPath $save).LastWriteTimeUtc = [datetime]::UtcNow.AddSeconds(1)
        }
        function Disable-CarbonUpdates($Path) {}
        function Start-ServerWindow([string]$Line) { $world.Line = $Line; $world.Process = New-Running }
        function Get-NetTCPConnection { }
        function Get-NetUDPEndpoint { foreach ($port in 29015,29017) { [pscustomobject]@{OwningProcess=5; LocalPort=$port} } }
        Invoke-AutoUpdate $root 'manager' 6>$null 3>$null
        $log = Get-Content -Raw -LiteralPath (Join-Path $root 'auto-update.log')
        Require ($log.Contains('game ports are open') -and $world.Line.Contains('4242') -and $world.Line.Contains('29015') -and -not $world.Line.Contains('28015')) "Stale settings: $log $($world.Line)"
        # The real start hands over the exit code, so a window closed during startup is told apart.
        $world.Process = New-Running; $world.CloseCode = -1073741510
        Invoke-AutoUpdate $root 'manager' 6>$null 3>$null
        $log = Get-Content -Raw -LiteralPath (Join-Path $root 'auto-update.log')
        Require ($log.Contains('closed while it was starting') -and -not $world.Undone -and -not (Read-AutoUpdate $root).PSObject.Properties['Failed']) "Closed during a real start: $log"
        # Rollback refuses after such a close until confirm, so the message has to name both.
        Reject { Assert-CleanStop $root }
        Require ($log.Contains('run confirm, then rollback')) "Wrong way back named: $log"
        $world.CloseCode = 0
        # The same when a later run finishes the job.
        $world.Process = $null; $world.Line = ''
        Remove-Item -LiteralPath (Get-SessionMarker $root)
        Write-UpdatePending $root 'x' '2' 'stop' 0 ([datetime]::UtcNow.Ticks)
        Invoke-AutoUpdate $root 'manager' 6>$null 3>$null
        Require ($world.Line.Contains('29015') -and -not (Test-Path -LiteralPath (Join-Path $root 'auto-update-pending.json'))) "Stale settings in recovery: $($world.Line)"
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
}
Write-Host 'Fresh settings checks passed.'

# Automatic updates: every reason to leave the server alone, rollback, and the task.
& {
    foreach ($name in 'Common','Interface','Frameworks','Plugins','Lifecycle','Maintenance','Update','Instances','AutoUpdate') { . "$PSScriptRoot/../windows/$name.ps1" }
    function Assert-Private($Path) {}
    if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
        $booted = Get-BootTime
        Require ($booted -is [datetime] -and $booted.Kind -eq 'Utc' -and $booted -lt [datetime]::UtcNow -and $booted.Year -gt 2000) "Boot time: $booted"
    }
    $window = [pscustomobject]@{Start='23:00'; End='02:00'}
    foreach ($case in @(@('23:30',$true),@('01:59',$true),@('02:00',$false),@('12:00',$false))) {
        Require ((Test-UpdateWindow $window ([datetime]::ParseExact($case[0],'HH:mm',$null))) -eq $case[1]) "Window at $($case[0])"
    }
    $base = Join-Path ([IO.Path]::GetTempPath()) ('Auto ' + [guid]::NewGuid())
    $root = Join-Path $base 'Server'
    try {
        New-Item -ItemType Directory -Path $root | Out-Null
        $settings = $c.Clone(); $settings.InstallRoot = $root; $settings.CrashRestart = $false
        Write-JsonFile (Join-Path $root 'server-config.json') $settings
        $world = @{}
        function Reset-Case {
            $world.Running = $true; $world.Count = '0/50'; $world.Need = [pscustomobject]@{What='game build 2'; Key='2'; Waiting=$false; Framework='none'}
            $world.Interrupted = $false; $world.Installed = 'old'; $world.StopExits = $false; $world.QuitTyped = $false
            $world.ExitCode = 0; $world.Boot = [datetime]::UtcNow.AddDays(-1); $world.LateEnds = $false; $world.TakeOver = $false
            $world.Vanishes = ''; $world.Unlocked = $null; $world.StartExit = 3; $world.LateCode = -1; $world.Unconfirmed = $false
            Remove-Item -LiteralPath (Get-SessionMarker $root) -ErrorAction SilentlyContinue
            Clear-UpdatePending $root
            $world.StopFails = $false; $world.SwitchFails = $false; $world.StartFails = 0; $world.Steps = @(); $world.Hours = 0
            Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$false})
            Remove-Item -LiteralPath (Join-Path $root 'auto-update.log') -ErrorAction SilentlyContinue
        }
        function Get-Date { param($Format) $now = [datetime]::new(2026,1,1,4,0,0).AddHours($world.Hours); if ($Format) { $now.ToString($Format) } else { $now } }
        function Start-Sleep { param($Seconds,$Milliseconds) $world.Hours++ }
        function Assert-TaskPolicy {}
        function Assert-ServerCredential($File) {}
        function Get-RestoreNotice($Root) {}
        function Test-ManagementCurrent($Root,$Manager) { $true }
        function Get-ServerProcess {
            if (-not $world.Running) { return }
            $fake = [pscustomobject]@{Id=1; Handle=1}
            $fake | Add-Member ScriptProperty HasExited { -not $world.Running }
            $fake | Add-Member ScriptProperty ExitCode { $world.ExitCode }
            $fake | Add-Member ScriptMethod WaitForExit {
                param($timeout)
                # A late quit lands only during the long wait.
                if ($world.LateEnds -and $timeout -gt 300000) {
                    if ($world.TakeOver) { Resolve-UpdatePending $root }
                    $world.Running = $false
                    $world.ExitCode = $world.LateCode
                }
                return -not $world.Running
            }
            return $fake
        }
        function Get-BootTime { $world.Boot }
        function Get-PlayerCount { $world.Count }
        function Get-UpdateNeed($Config,$Root) {
            try { [IO.File]::Open((Join-Path $Root 'manager.lock'),'OpenOrCreate','ReadWrite','None').Dispose(); $world.Unlocked = $true }
            catch { $world.Unlocked = $false }
            if ($world.Vanishes -eq 'check') { $world.Running = $false }
            $world.Need
        }
        function Assert-UpdateSpace($Root) {}
        function Assert-StartIsolated($Config,$Installations) { if ($world.Vanishes -eq 'isolation') { $world.Running = $false } }
        function Send-Notice($Root,$Kind) { $world.Steps += "notice:$Kind" }
        function Stop-CrashWatch($Root) {}
        function Start-Observer($Root) {}
        function Stop-Game([switch]$UseConsole) {
            Require $UseConsole 'The automatic stop must type the save itself.'
            # Closed by hand just as the stop began: Stop-Game finds no process and returns.
            if ($world.Vanishes -eq 'stop') { $world.Running = $false; return }
            if ($world.QuitTyped) {
                $script:QuitTyped = $true
                Set-Content -LiteralPath (Get-SessionMarker $root) -Value 'rustserver quit sent'
            }
            if ($world.StopFails) { if ($world.StopExits) { $world.Running = $false }; throw 'No new save confirmed.' }
            $script:QuitTyped = $true
            Remove-Item -LiteralPath (Get-SessionMarker $root) -ErrorAction SilentlyContinue
            $world.Running = $false; $world.Steps += 'stop'
        }
        function Switch-Game($Root,$Config,$Mode,$Framework,[switch]$Approved) {
            Require $Approved 'An unattended switch cannot prompt.'
            if ($world.SwitchFails -and $Mode -eq 'UPDATE') { throw 'SteamCMD failed.' }
            $world.Steps += $Mode
        }
        function Start-Game([switch]$SkipBackup,[switch]$Unattended) {
            Require $Unattended 'An unattended start cannot prompt.'
            # Started, but the ports never opened: the process stays.
            if ($world.Unconfirmed) { $world.Unconfirmed = $false; $world.Running = $true; throw 'Startup unconfirmed.' }
            if ($world.StartFails) { $world.StartFails--; $script:StartExitCode = $world.StartExit; throw 'Exited during startup.' }
            $world.Running = $true; $world.Steps += 'start'
        }
        function Restore-PreviousGame($Root) { $world.Steps += 'ROLLBACK' }
        function Test-SwitchInterrupted($Root) { $world.Interrupted }
        function Get-InstalledState($Root) { $world.Installed }
        function Test-Listening($Process) { $true }
        function Run-Auto { Invoke-AutoUpdate $root 'manager' 6>$null; return ($world.Steps -join ',') }
        function Get-Log { Get-Content -Raw -LiteralPath (Join-Path $root 'auto-update.log') }

        Reset-Case; Require ((Run-Auto) -ceq 'stop,UPDATE,start,notice:update-done') "Update: $($world.Steps)"
        Reset-Case; $world.Hours = 12; Require ((Run-Auto) -ceq '') 'Ran outside the hours.'
        Reset-Case; $world.Running = $false; Require ((Run-Auto) -ceq '' -and (Get-Log).Contains('not running')) 'Touched a stopped server.'
        Reset-Case; $world.Need = $null; Require ((Run-Auto) -ceq '') 'Updated without anything newer.'
        Reset-Case; $world.Need.Waiting = $true; Require ((Run-Auto) -ceq '') 'Did not wait for the framework.'
        foreach ($count in '3/50','') {
            Reset-Case; $world.Count = $count
            Require ((Run-Auto) -ceq '' -and (Get-Log).Contains('Not updated today') -and $world.Running) "Updated with count '$count'."
        }
        # A scheduled wipe less than three hours away postpones the update; one further off, or already done, does not.
        function Set-WipePlan([string]$Time,[string]$Last = '') {
            Write-JsonFile (Join-Path $root 'wipe.json') ([ordered]@{Enabled=$true; First='2026-01-01'; Last=$Last; Days=1; Time=$Time})
        }
        Reset-Case; Set-WipePlan '06:30'
        Require ((Run-Auto) -ceq '' -and (Get-Log).Contains('a scheduled wipe is less than three hours away')) "Updated before a wipe: $(Get-Log)"
        Reset-Case; Set-WipePlan '08:30'; $world.Hours = 0
        Require (-not (Test-WipeClose $root ([datetime]::new(2026,1,1,4,0,0)))) 'A wipe 4.5 hours away counted as close.'
        Require (Test-WipeClose $root ([datetime]::new(2026,1,1,5,45,0))) 'A wipe 2.75 hours away did not count.'
        Require (Test-WipeClose $root ([datetime]::new(2026,1,1,8,33,0))) 'A wipe a few minutes ago did not count.'
        Require (-not (Test-WipeClose $root ([datetime]::new(2026,1,1,8,40,0)))) 'A wipe 10 minutes ago counted.'
        Remove-Item -LiteralPath (Join-Path $root 'wipe.json')
        Write-JsonFile (Join-Path $root 'wipe.json') ([ordered]@{Enabled=$false; First='2026-01-01'; Last=''; Days=1; Time='05:00'})
        Require (-not (Test-WipeClose $root ([datetime]::new(2026,1,1,4,0,0)))) 'A disabled wipe counted.'
        Set-Content -LiteralPath (Join-Path $root 'wipe.json') -Value '{damaged'
        Require (-not (Test-WipeClose $root ([datetime]::new(2026,1,1,4,0,0)))) 'A damaged plan counted.'
        Remove-Item -LiteralPath (Join-Path $root 'wipe.json')
        Reset-Case; Require ((Run-Auto) -ceq 'stop,UPDATE,start,notice:update-done') 'No wipe plan, not updated.'

        # With a warning set, players are told 5 and 1 minutes ahead (and at the start), and the update then goes ahead.
        $world.Said = @()
        function Send-ConsoleLine($Process,[string]$Line) { $world.Said += $Line }
        Reset-Case; $world.Count = '3/50'
        Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true; Warn=6})
        $world.Hours = 0
        Require ((Run-Auto) -ceq 'stop,UPDATE,start,notice:update-done') "Warned update: $($world.Steps)"
        Require (($world.Said -join '|') -ceq 'say "The server restarts for an update in 6 minutes."|say "The server restarts for an update in 5 minutes."|say "The server restarts for an update in 1 minute."') "Warnings: $($world.Said -join '|')"
        Require (-not (Test-Path -LiteralPath (Join-Path $root 'countdown-cancel'))) 'The cancel file was left.'
        # Nobody connected, or no warning set: nothing is announced.
        $world.Said = @(); Reset-Case
        Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true; Warn=5})
        Require ((Run-Auto) -ceq 'stop,UPDATE,start,notice:update-done' -and $world.Said.Count -eq 0) 'Announced to nobody.'
        $world.Said = @(); Reset-Case; $world.Count = '3/50'
        Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true})
        Require ((Run-Auto) -ceq 'stop,UPDATE,start,notice:update-done' -and $world.Said.Count -eq 0) 'An old plan announced.'
        # Cancelled during the countdown: nothing is stopped.
        $world.Said = @(); Reset-Case; $world.Count = '3/50'
        Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true; Warn=5})
        function Start-Sleep { param($Seconds,$Milliseconds) $world.Hours++; Set-Content -LiteralPath (Join-Path $root 'countdown-cancel') -Value 'x' }
        Require ((Run-Auto) -ceq '' -and $world.Running -and (Get-Log).Contains('cancelled')) "Cancelled countdown: $($world.Steps) $(Get-Log)"
        Require (-not (Test-Path -LiteralPath (Join-Path $root 'countdown-cancel'))) 'The cancel file stayed after the countdown.'
        function Start-Sleep { param($Seconds,$Milliseconds) $world.Hours++ }
        # A damaged or too large warning is refused.
        foreach ($bad in 31,-1,'x') {
            Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true; Warn=$bad})
            Reject { Read-AutoUpdate $root }
        }

        Reset-Case; $world.Count = '3/50'
        Write-JsonFile (Join-Path $root 'auto-update.json') ([ordered]@{Start='04:00'; End='06:00'; WithPlayers=$true})
        Require ((Run-Auto) -ceq 'stop,UPDATE,start,notice:update-done') 'Opted in with players, not updated.'
        Reset-Case
        $held = [IO.File]::Open("$root/manager.lock",'OpenOrCreate','ReadWrite','None')
        try { Require ((Run-Auto) -ceq '' -and (Get-Log).Contains('other maintenance')) 'Ran beside other maintenance.' } finally { $held.Dispose() }
        Reset-Case; $world.StopFails = $true; Require ((Run-Auto) -ceq 'notice:update-failed' -and $world.Running) "Stop refused: $($world.Steps)"
        Reset-Case; $world.SwitchFails = $true; Require ((Run-Auto) -ceq 'stop,notice:update-failed,start') "Download failed: $($world.Steps)"
        Reset-Case; $world.StartFails = 1
        Set-Content -LiteralPath (Get-SessionMarker $root) -Value 'new version never ran'
        Require ((Run-Auto) -ceq 'stop,UPDATE,notice:update-failed,ROLLBACK,start') "Rollback: $($world.Steps)"
        Require ((Read-AutoUpdate $root).Failed -ceq '2' -and -not (Test-Path -LiteralPath (Get-SessionMarker $root))) 'Failed release not remembered.'
        $world.Steps = @(); Require ((Run-Auto) -ceq '' -and (Get-Log).Contains('failed to start before')) 'Retried a release that failed.'
        Reset-Case; Remove-Item -LiteralPath (Join-Path $root 'auto-update.json')
        Require ((Run-Auto) -ceq '') 'Ran while off.'

        # A server the run itself took down is always started again.
        $pending = Join-Path $root 'auto-update-pending.json'
        $marker = Get-SessionMarker $root
        Reset-Case; $world.StopFails = $true; $world.StopExits = $true; $world.QuitTyped = $true; $world.ExitCode = 3
        Require ((Run-Auto) -ceq 'notice:update-failed,start' -and $world.Running) "Left stopped after a failed stop: $($world.Steps)"
        Require (-not (Test-Path -LiteralPath $pending)) 'Journal left behind.'
        Reset-Case; $world.StopFails = $true; $world.StopExits = $true; $world.ExitCode = 3
        Require ((Run-Auto) -ceq 'notice:update-failed,start') "A crash during the save: $($world.Steps)"
        # Closed by hand at any point before the update typed its own quit: left alone.
        Reset-Case; $world.StopFails = $true; $world.StopExits = $true; $world.ExitCode = -1
        Require ((Run-Auto) -ceq 'notice:update-failed' -and -not $world.Running -and -not (Test-Path -LiteralPath $pending)) "Closed during the save: $($world.Steps)"
        foreach ($when in 'check','isolation','stop') {
            Reset-Case; $world.Vanishes = $when
            Require ((Run-Auto) -ceq '' -and -not $world.Running -and -not (Test-Path -LiteralPath $pending)) "Closed at $when`: $($world.Steps)"
        }
        # A quit that lands late still ends with the server running, unless someone takes over meanwhile.
        Reset-Case; $world.StopFails = $true; $world.QuitTyped = $true; $world.LateEnds = $true; $world.ExitCode = -1
        Require ((Run-Auto) -ceq 'notice:update-failed,start,notice:update-failed' -and $world.Running) "Late quit: $($world.Steps)"
        Require (-not (Test-Path -LiteralPath $pending)) 'Journal left after a late quit.'
        Reset-Case; $world.StopFails = $true; $world.QuitTyped = $true; $world.LateEnds = $true; $world.TakeOver = $true
        Require ((Run-Auto) -ceq 'notice:update-failed' -and -not $world.Running) "Took back control: $($world.Steps)"
        # A closed window or a sign-out is never the typed quit, whether it lands early or late.
        foreach ($code in -1073741510,1073807364) {
            Reset-Case; $world.StopFails = $true; $world.QuitTyped = $true; $world.LateEnds = $true; $world.LateCode = $code
            Require ((Run-Auto) -ceq 'notice:update-failed' -and -not $world.Running -and -not (Test-Path -LiteralPath $pending)) "Late close $code`: $($world.Steps)"
            Reset-Case; $world.StopFails = $true; $world.StopExits = $true; $world.QuitTyped = $true; $world.ExitCode = $code
            Require ((Run-Auto) -ceq 'notice:update-failed' -and -not $world.Running -and -not (Test-Path -LiteralPath $pending)) "Close after the quit $code`: $($world.Steps)"
        }
        # A new version still running without open ports is left alone, with the way back named.
        Reset-Case; $world.Unconfirmed = $true
        Require ((Run-Auto) -ceq 'stop,UPDATE,notice:update-failed' -and $world.Running -and -not (Test-Path -LiteralPath $pending)) "Unconfirmed start: $($world.Steps)"
        Require ((Get-Log).Contains('run confirm before rollback')) "Way back not named: $(Get-Log)"
        # The new version closed by hand while starting: not rolled back, not marked failed.
        Reset-Case; $world.StartFails = 1; $world.StartExit = -1073741510
        Require ((Run-Auto) -ceq 'stop,UPDATE,notice:update-failed' -and -not (Test-Path -LiteralPath $pending)) "Closed while starting: $($world.Steps)"
        Require (-not (Read-AutoUpdate $root).PSObject.Properties['Failed'] -and (Get-Log).Contains('unchecked')) 'A closed version counted as broken.'
        Reset-Case; $world.Running = $false; $world.Installed = 'new'; $world.StartFails = 1; $world.StartExit = 1073807364
        Write-UpdatePending $root 'old' '2' 'stop' 0 ([datetime]::UtcNow.Ticks)
        Require ((Run-Auto) -ceq 'notice:update-failed' -and -not (Test-Path -LiteralPath $pending)) "Closed during recovery: $($world.Steps)"
        # The check for something newer does not hold the server.
        Reset-Case; $null = Run-Auto; Require ($world.Unlocked -eq $true) 'The lock was held during the update check.'
        # A rollback that also fails to start is reported and left, not retried for ever.
        Reset-Case; $world.StartFails = 2
        $null = Run-Auto
        Require (-not $world.Running -and -not (Test-Path -LiteralPath $pending) -and (Get-Log).Contains('needs attention')) 'Failed rollback not reported.'
        $world.Steps = @(); Require ((Run-Auto) -ceq '') 'Acted on a server left for the administrator.'

        # A power cut or killed task at each point is finished by the next run, whatever the hour.
        function Set-Pending([string]$Phase='stop',[int]$Attempts=0,[double]$HoursAgo=0.1) {
            Write-UpdatePending $root 'old' '2' $Phase $Attempts ([datetime]::UtcNow.AddHours(-$HoursAgo).Ticks)
        }
        function Cut-Case { Reset-Case; $world.Running = $false; $world.Hours = 12 }
        Cut-Case; Set-Pending
        Require ((Run-Auto) -ceq 'start,notice:update-failed') "Cut off before the switch: $($world.Steps)"
        Cut-Case; $world.Interrupted = $true; Set-Pending
        Require ((Run-Auto) -ceq 'ROLLBACK,start,notice:update-failed') "Cut off between the moves: $($world.Steps)"
        Cut-Case; $world.Installed = 'new'; Set-Pending
        Require ((Run-Auto) -ceq 'start,notice:update-done') "Cut off before the start: $($world.Steps)"
        Cut-Case; $world.Installed = 'new'; $world.StartFails = 1; Set-Pending
        Require ((Run-Auto) -ceq 'notice:update-failed,ROLLBACK,start') "Cut off, new version broken: $($world.Steps)"
        Reset-Case; Set-Pending
        Require ((Run-Auto) -ceq '' -and -not (Test-Path -LiteralPath $pending)) 'A running server was touched.'
        Cut-Case; Set-Pending 'stop' 3
        Require ((Run-Auto) -ceq 'notice:update-failed' -and -not (Test-Path -LiteralPath $pending)) 'Tried for ever.'
        # Old, or ended after it had run again: nothing is started or undone.
        Cut-Case; Set-Pending 'stop' 0 13
        Require ((Run-Auto) -ceq 'notice:update-failed' -and -not $world.Running -and (Get-Log).Contains('hours old')) "An old record: $($world.Steps)"
        foreach ($phase in 'start','stop') {
            Cut-Case; $world.Installed = 'new'; $world.StartFails = 1; Set-Pending $phase
            Set-Content -LiteralPath $marker -Value 'rustserver 2026-01-01T04:00:00Z'
            Require ((Run-Auto) -ceq 'notice:update-failed' -and -not $world.Running -and $world.StartFails -eq 1) "Started or undid after a later end ($phase): $($world.Steps)"
        }
        Cut-Case; Set-Pending 'start'; Set-Content -LiteralPath $marker -Value 'rustserver 2026-01-01T04:00:00Z'
        $world.Boot = [datetime]::UtcNow
        Require ((Run-Auto) -ceq 'start,notice:update-failed') "A power cut during the start: $($world.Steps)"
        Cut-Case; Set-Pending; Set-Content -LiteralPath $marker -Value 'rustserver quit sent'
        Require ((Run-Auto) -ceq 'start,notice:update-failed') "The update's own quit: $($world.Steps)"
        # A damaged or empty record is removed and reported once.
        foreach ($damage in '','{','{"From":"old"}') {
            Cut-Case; Set-Content -LiteralPath $pending -Value $damage
            Require ((Run-Auto) -ceq 'notice:update-failed' -and -not (Test-Path -LiteralPath $pending)) "Damaged record '$damage': $($world.Steps)"
            $world.Steps = @(); Require ((Run-Auto) -ceq '') 'Reported again.'
        }
        # Taking over: what counts, and that a new version left unchecked is named.
        foreach ($case in @(@('confirm',@(),$true),@('wipe',@(),$true),@('config',@(),$true),@('config',@('show'),$false),@('map',@('list'),$false),
                @('status',@(),$false),@('players',@(),$false),@('doctor',@(),$false),@('history',@(),$false))) {
            Require ((Test-TakesOver $case[0] ([string[]]$case[1])) -eq $case[2]) "Takes over: $($case[0]) $($case[1])"
        }
        Cut-Case; $world.Installed = 'new'; Set-Pending 'start'
        Resolve-UpdatePending $root 6>$null
        Require (-not (Test-Path -LiteralPath $pending) -and (Get-Log).Contains('rollback returns') -and (Get-Log).Contains('run confirm first') -and $world.Steps.Count -eq 0) 'Not left to the administrator.'
        Cut-Case; Set-Pending
        Resolve-UpdatePending $root -Notify 6>$null
        Require (($world.Steps -join ',') -ceq 'notice:update-failed') 'A timer left an update without saying so.'

        # A scheduled wipe that does not happen is announced, whatever stopped it, and only on its day.
        & {
            . "$PSScriptRoot/../windows/Maintenance.ps1"
            $world.Steps = @()
            $now = [datetime]::new(2026,3,31,4,5,0)
            Send-MissedWipeNotice $root $now
            Write-JsonFile (Join-Path $root 'wipe.json') ([ordered]@{First='2026-03-31'; Days=7; Last='2026-03-31'; Enabled=$true})
            Send-MissedWipeNotice $root $now
            Send-MissedWipeNotice $root $now.AddDays(1)
            Require (($world.Steps -join ',') -ceq 'notice:wipe-failed') "Missed wipe: $($world.Steps)"
        }

        # What counts as newer, including a framework that is older than the new game build.
        & {
            . "$PSScriptRoot/../windows/AutoUpdate.ps1"
            function Get-BuildState { [pscustomobject]@{Installed='1'; Latest=$world.Latest; Updated='1700000000'} }
            function Get-InstalledFramework { $world.Framework }
            function Get-FrameworkRelease { [pscustomobject]@{Version='2'; Hash=$world.Hash; Published=$world.Published} }
            New-Item -ItemType Directory -Path "$root/game" -Force | Out-Null
            Set-Content -LiteralPath "$root/game/$FrameworkState" -Value '{"Name":"oxide","Hash":"aa"}'
            $world.Latest = '1'; $world.Framework = 'none'; Require ($null -eq (Get-UpdateNeed $c $root)) 'Current counted as newer.'
            $world.Framework = 'oxide'; $world.Hash = 'AA'; $world.Published = '2026-01-01T00:00:00Z'
            Require ($null -eq (Get-UpdateNeed $c $root)) 'Same framework counted as newer.'
            $world.Hash = 'bb'; Require ((Get-UpdateNeed $c $root).What -ceq 'oxide 2') 'Framework release missed.'
            $world.Latest = '2'; $world.Published = '2020-01-01T00:00:00Z'; Require ((Get-UpdateNeed $c $root).Waiting) 'Old framework accepted for a new build.'
            $world.Published = '2026-01-01T00:00:00Z'; Require (-not (Get-UpdateNeed $c $root).Waiting) 'New framework refused.'
        }

        # The task: opt-in with its phrase, the exact command line, recognised as this manager's own.
        $made = @{Task=$null}
        function Get-ScheduledTask { if ($made.Task) { $made.Task } }
        function New-ScheduledTaskTrigger([switch]$Daily,[switch]$AtLogOn,$At,$User) { if ($AtLogOn) { 'sign-in' } else { $At } }
        function New-ScheduledTaskPrincipal($UserId,$LogonType,$RunLevel) { Require ($RunLevel -eq 'Limited') 'Task elevation'; 'p' }
        function New-ScheduledTaskAction($Execute,$Argument) { [pscustomobject]@{Execute=$Execute; Arguments=$Argument} }
        function New-ScheduledTaskSettingsSet($MultipleInstances,$ExecutionTimeLimit) { $MultipleInstances }
        function Register-ScheduledTask($TaskName,$Action,$Principal,$Trigger,$Settings) { Require ($Settings -eq 'IgnoreNew') 'Parallel runs'; $made.Task = [pscustomobject]@{TaskName=$TaskName; Actions=@($Action); At=$Trigger} }
        function Unregister-ScheduledTask { param($InputObject,[switch]$Confirm) $made.Task = $null }
        function Get-PolicyArgument { '' }
        function Show-TaskPolicyNotice {}
        if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
            $conf = Read-ServerConfig (Join-Path $root 'server-config.json')
            $manager = Join-Path $root 'management/Manage-RustServer.ps1'
            $script:answers = [Collections.Queue]::new()
            function Read-Host { param($Prompt) if ($script:answers.Count) { $script:answers.Dequeue() } }
            Remove-Item -LiteralPath (Join-Path $root 'auto-update.json') -ErrorAction SilentlyContinue
            foreach ($answer in '','','','no') { $script:answers.Enqueue($answer) }
            Reject { Invoke-AutoUpdateCommand $conf $manager @('on') 6>$null }
            Require (-not $made.Task -and -not (Read-AutoUpdate $root)) 'Set up without the phrase.'
            foreach ($answer in '','','',"AUTO UPDATE rustserver") { $script:answers.Enqueue($answer) }
            Invoke-AutoUpdateCommand $conf $manager @('on') 6>$null
            Require (($made.Task.At -join ',') -ceq '04:00,sign-in' -and -not (Read-AutoUpdate $root).WithPlayers) 'Wrong task settings.'
            Require (Test-OwnTask $root ([pscustomobject]@{Operation='autoupdate'; Task=$made.Task})) "Not recognised: $($made.Task.Actions[0].Arguments)"
            Require (@(Get-ServerTasks $root).Count -eq 1) 'Uninstall and rename would miss the task.'
            $script:answers.Enqueue('DISABLE'); Invoke-AutoUpdateCommand $conf $manager @('off') 6>$null
            Require (-not $made.Task -and -not (Read-AutoUpdate $root)) 'Not removed.'
        }
    } finally { Remove-Item -LiteralPath $base -Recurse -Force }
}
& {
    . "$PSScriptRoot/../windows/Interface.ps1"
    $about = Show-About $PSScriptRoot 6>&1 | Out-String
    foreach ($words in 'Copyright (C) 2023-2026 WildCat Studio','GPL-3.0-only','Original project: https://github.com/djacidfx/Rust-Server-Installer','https://wildcatstudio.us/','unlock nothing') {
        Require ($about.Contains($words)) "About shows $words"
    }
    Write-Host 'About notices checked.'
}
Write-Host 'Automatic update checks passed.'
