function Get-Roles([string]$Directory,[string]$Remove) {
    $users = Join-Path $Directory 'users.cfg'
    if (-not (Test-Path -LiteralPath $users)) { Write-Host 'No role file yet.'; return }
    Assert-Private $users
    $encoding = [Text.UTF8Encoding]::new($false,$true)
    $lines = [regex]::Split($encoding.GetString([IO.File]::ReadAllBytes($users)), '(?<=\n)')
    $found = $false
    $remaining = foreach ($line in $lines) {
        if ($line.TrimStart([char]0xfeff) -match '^\s*(ownerid|moderatorid)\s+"?([0-9]{17})"?(\s|$)') {
            Write-Host "$($Matches[1]) $($Matches[2])"
            if ($Matches[2] -eq $Remove) { $found = $true; continue }
        }
        $line
    }
    if (-not $Remove) { return }
    Require $found 'No matching role.'
    Require ((Read-Host "Type REMOVE $Remove") -ceq "REMOVE $Remove") 'Cancelled.'
    New-IdentityBackup $InstallRoot $identityDir
    $tmp = Join-Path $Directory ([guid]::NewGuid().ToString())
    [IO.File]::WriteAllText($tmp,($remaining -join ''),$encoding)
    [IO.File]::Replace($tmp,$users,($tmp+'.previous'))
}

function Reset-World($Config,[string]$Live,[string]$Root,[string]$Kind) {
    Assert-Settings $Config
    Require ($Kind -cin @('map','blueprints','both')) 'Choose map, blueprints or both.'
    $id = $Config.Identity
    Require ($Live -eq (Join-Path $Root "game/server/$id")) 'Wrong identity.'
    $before = Get-SnapshotManifest $Live
    $map = '^proceduralmap\.' + $Config.WorldSize + '\.' + $Config.Seed + '\.[0-9]+\.sav(\.[0-9]+)?\z'
    $bp = '^player\.blueprints\.[0-9]+\.db(-wal|-shm|-journal)?\z'
    $names = @($before.Keys | Where-Object {
        $before[$_] -is [string] -and (($Kind -ne 'blueprints' -and $_ -cmatch $map) -or
            ($Kind -ne 'map' -and $_ -cmatch $bp))
    })
    Require ($names.Count -gt 0) 'No matching saves.'
    Write-Host 'Reset world entities and/or learned blueprints. Terrain, other data and roles stay.'
    foreach ($name in $names) { Write-Host (Join-Path $Live $name) }
    Require ((Read-Host "Type WIPE $Kind $id") -ceq "WIPE $Kind $id") 'Cancelled.'
    New-IdentityBackup $Root $Live
    $work = Join-Path $Root ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $work | Out-Null
    $stage = Join-Path $work 'staged'
    $old = Join-Path $work 'previous'
    Copy-Item -LiteralPath $Live -Destination $stage -Recurse -Force
    $original = $before | ConvertTo-Json -Depth 100 -Compress
    Require ((Get-SnapshotManifest $stage | ConvertTo-Json -Depth 100 -Compress) -ceq $original) 'Staging failed.'
    foreach ($name in $names) {
        Remove-Item -LiteralPath (Join-Path $stage $name) -Force
        $before.Remove($name)
    }
    $expected = $before | ConvertTo-Json -Depth 100 -Compress
    Require ((Get-SnapshotManifest $stage | ConvertTo-Json -Depth 100 -Compress) -ceq $expected) 'Reset failed.'
    Require ((Get-SnapshotManifest $Live | ConvertTo-Json -Depth 100 -Compress) -ceq $original) 'Live data changed.'
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    [IO.Directory]::Move($Live,$old)
    try { [IO.Directory]::Move($stage,$Live) }
    catch { [IO.Directory]::Move($old,$Live); throw }
    Write-Host "Reset verified. Prior data retained at $old"
}

function Show-Build([string]$Branch,[string]$Game,[string]$Steam) {
    $manifest = Join-Path $Game 'steamapps/appmanifest_258550.acf'
    Assert-Private $manifest
    $local = [regex]::Match((Get-Content -Raw -LiteralPath $manifest),'"buildid"\s+"([0-9]+)"').Groups[1].Value
    Require ($local.Length -gt 0) 'Cannot identify the installed Steam build.'
    Assert-Private $Steam
    $program = Join-Path $Steam 'steamcmd.exe'
    Assert-Private $program
    Push-Location -LiteralPath $Steam
    try {
        $data = & $program '+login' 'anonymous' '+app_info_update' '1' '+app_info_print' '258550' '+quit' | Out-String
        Require ($LASTEXITCODE -eq 0) 'Steam metadata unavailable.'
    } finally { Pop-Location }
    $key = if ($Branch -eq 'stable') { 'public' } else { 'staging' }
    $remote = [regex]::Match($data,('"' + $key + '"\s*\{[^{}]*?"buildid"\s*"([0-9]+)"')).Groups[1].Value
    Require ($remote.Length -gt 0) 'No published build information for this branch.'
    Write-Host "Installed build $local. Steam $Branch build $remote."
    if ($local -eq $remote) { Write-Host 'Build IDs match.' } else { Write-Host 'Builds differ. Review before updating.' }
}

function Edit-Settings($Current,[string]$File) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    foreach ($name in @('Hostname','Description','MaxPlayers','Bind')) {
        $answer = Read-Host "$name [$($Current.$name)]"
        if (-not [string]::IsNullOrWhiteSpace($answer)) { $Current.$name = $answer.Trim() }
    }
    Assert-Settings $Current
    Write-Host "Name $($Current.Hostname), description $($Current.Description), players $($Current.MaxPlayers), address $($Current.Bind)"
    Require ((Read-Host 'Type APPLY to save') -ceq 'APPLY') 'Cancelled.'
    $tmp = $File + '.' + [guid]::NewGuid().ToString()
    $before = (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash
    Copy-Item -LiteralPath $File -Destination "$tmp.previous"
    Require ((Get-FileHash -LiteralPath "$tmp.previous" -Algorithm SHA256).Hash -eq $before) 'Config backup failed.'
    $Current | ConvertTo-Json | Set-Content -LiteralPath $tmp -Encoding UTF8
    Assert-Settings (Get-Content -LiteralPath $tmp -Raw | ConvertFrom-Json)
    [IO.File]::Replace($tmp,$File,"$tmp.old")
    Write-Host "Previous settings retained in $tmp.previous"
}

function Set-Maintenance([string]$Root,[string]$Script,[string]$Operation) {
    Require ($Operation -cin @('backup','start')) 'Unknown task.'
    Require ($Script -notmatch '["\r\n%]') 'Move the manager to a local path without quotes or percent signs.'
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $task = 'WildCat Rust ' + $identity.User.Value + ' ' + [IO.Path]::GetFileName($Root) + ' ' + $Operation
    $program = (Get-Process -Id $PID).Path
    $arguments = '-NoProfile -NonInteractive -File "' + $Script + '" ' + $Operation + ' -InstallRoot "' + $Root + '"'
    $existing = @(Get-ScheduledTask | Where-Object { $_.TaskName -eq $task })
    if ($existing.Count) {
        Require ($existing.Count -eq 1 -and $existing[0].Actions.Count -eq 1 -and
            $existing[0].Actions[0].Execute -eq $program -and $existing[0].Actions[0].Arguments -ceq $arguments) 'A different task already uses that name.'
        if ((Read-Host "Type REMOVE to unregister $task") -ceq 'REMOVE') {
            Unregister-ScheduledTask -InputObject $existing[0] -Confirm:$false
        }
        return
    }
    if ($Operation -eq 'backup') {
        Write-Host 'Daily at 04:00 while signed in. A running server blocks the backup. Copies accumulate.'
        $trigger = New-ScheduledTaskTrigger -Daily -At '04:00'
    } else {
        Write-Host 'Start Rust when this Windows account signs in.'
        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $identity.Name
    }
    Write-Host "Keep your trusted installer folder in place. Task $task"
    if ((Read-Host 'Type ENABLE to register this task') -cne 'ENABLE') { return }
    $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited
    $action = New-ScheduledTaskAction -Execute $program -Argument $arguments
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero)
    Register-ScheduledTask -TaskName $task -Action $action -Principal $principal -Trigger $trigger -Settings $settings | Out-Null
}
