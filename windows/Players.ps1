# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Players, announcements and moderation. A reply that cannot be read back is reported as
# "sent, not confirmed"; success is claimed only for something observed.

function Assert-RunningServer($Process) { Require ($null -ne $Process) 'The server is not running.' }

function Assert-QuotedText([string]$Value,[string]$What) {
    Require ($Value.Length -gt 0 -and $Value.Length -le 200 -and $Value -notmatch '["\\;]|\p{C}|\p{Zl}|\p{Zp}') "$What`: up to 200 ordinary characters, without double quotes, backslashes or semicolons."
}

function Show-Players($Config) {
    $process = Get-ServerProcess
    if (-not $process) { Write-Host 'The server is not running, so nobody is connected.'; return }
    $count = Get-PlayerCount $Config.Bind $Config.QueryPort
    if ($count) { Write-Host "The server reports $count players." } else { Write-Host 'The player count is not available yet.' }
    # An empty list in the log could come from anything, so only the server's own count says nobody is there.
    if ($count -cmatch '\A0/') { Write-Host 'Nobody is connected.'; return }
    Write-Host 'Typing playerlist into the server window and reading the reply from server.log.'
    $reply = Invoke-ConsoleQuery $process 'playerlist' { param($Text) Find-ConsoleJson $Text 'playerlist' }
    if ($null -eq $reply.Value) {
        Write-Caution 'Sent, not confirmed: no player list could be read back. Type playerlist in the server window to see names and Steam64 IDs.'
        return
    }
    $players = @($reply.Value.Items)
    Write-Host ('{0,-19}{1,6}{2,9}  Name' -f 'Steam64 ID','Ping','Minutes')
    foreach ($player in $players) {
        $field = @{}
        foreach ($property in $player.PSObject.Properties) { $field[$property.Name] = ConvertTo-Printable ([string]$property.Value) }
        $seconds = 0.0
        $minutes = if ([double]::TryParse("$($field['ConnectedSeconds'])",[ref]$seconds)) { [Math]::Floor($seconds/60) } else { '?' }
        $name = "$($field['DisplayName'])"
        if ($name.Length -gt 40) { $name = $name.Substring(0,40) }
        Write-Host ('{0,-19}{1,6}{2,9}  {3}' -f $field['SteamID'],$field['Ping'],$minutes,$name)
    }
}

function Send-Announcement([string[]]$Words) {
    $process = Get-ServerProcess
    Assert-RunningServer $process
    $message = ($Words -join ' ').Trim()
    if (-not $message) { $message = "$(Read-Host 'Message to everyone on the server (Enter cancels)')".Trim() }
    if (-not $message) { return }
    Assert-QuotedText $message 'Message'
    Write-Host "Everyone on the server will see: $message"
    Require ("$(Read-Host 'Send it? [y/N]')" -match '\A(y|yes)\z') 'Cancelled. Nothing was sent.'
    $reply = Invoke-ConsoleQuery $process "say `"$message`"" $null 2
    Show-ReplyLines $reply.Text
    Write-Caution 'Sent, not confirmed. Check the server window or ask a player.'
}

# Run unchanged by the game at its next start, so lines this manager did not write are kept byte for byte.
function Get-BanFile([string]$Directory) { return Join-Path $Directory 'bans.cfg' }

function Read-CfgText([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return '' }
    Assert-Private $File
    return [Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($File))
}

function Get-BanPattern([string]$SteamId) { return '^\uFEFF?\s*banid\s+"?' + $SteamId + '"?(\s|$)' }

function Test-Banned([string]$Directory,[string]$SteamId) {
    return [bool]@((Read-CfgText (Get-BanFile $Directory)) -split '\r?\n' | Where-Object { $_ -match (Get-BanPattern $SteamId) }).Count
}

function Write-CfgText([string]$File,[string]$Text) {
    $temp = Join-Path (Split-Path $File) ([guid]::NewGuid().ToString())
    [IO.File]::WriteAllText($temp,$Text,[Text.UTF8Encoding]::new($false))
    if (Test-Path -LiteralPath $File) { [IO.File]::Replace($temp,$File,"$File.previous") }
    else { [IO.File]::Move($temp,$File) }
    Assert-Private $File
}

# Only for a stopped server: a running one would overwrite the file from memory.
function Set-StoppedBan([string]$Directory,[string]$Action,[string]$SteamId,[string]$Reason) {
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    $file = Get-BanFile $Directory
    $text = Read-CfgText $file
    $banned = Test-Banned $Directory $SteamId
    if ($Action -eq 'ban') {
        if ($banned) { Write-Host 'That ID is already in the ban list file. Nothing changed.'; return }
        if ($text.Length -and -not $text.EndsWith("`n")) { $text += "`r`n" }
        $text += "banid $SteamId `"banned`" `"$Reason`"`r`n"
    } else {
        Require $banned 'That ID is not in the ban list file.'
        New-IdentityBackup $InstallRoot $identityDir
        $pattern = Get-BanPattern $SteamId
        $text = -join @([regex]::Split($text,'(?<=\n)') | Where-Object { $_.TrimEnd() -notmatch $pattern })
    }
    Require ($null -eq (Get-ServerProcess)) 'Stop the server first.'
    Write-CfgText $file $text
    Require ((Test-Banned $Directory $SteamId) -eq ($Action -eq 'ban')) 'The ban list file does not show the change.'
    Write-Good "Saved: bans.cfg $(if ($Action -eq 'ban') { 'now holds' } else { 'no longer holds' }) this ID. The game reads the file at its next start."
}

function Get-FileStamp([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return '' }
    return "$((Get-Item -LiteralPath $File).LastWriteTimeUtc.Ticks) $((Get-FileHash -LiteralPath $File).Hash)"
}

function Invoke-Moderation([ValidateSet('kick','ban','unban')][string]$Action,[string]$Directory,[string[]]$Words) {
    $steam = if ($Words.Count) { $Words[0] } else { "$(Read-Host 'Steam64 ID (see players)')".Trim() }
    Require (Test-Steam64 $steam) 'Give the Steam64 ID (17 digits). Use players to list it.'
    Require ($Action -ne 'unban' -or $Words.Count -le 1) 'unban takes only the Steam64 ID.'
    $reason = (@($Words | Select-Object -Skip 1) -join ' ').Trim()
    if (-not $reason -and -not $Words.Count -and $Action -ne 'unban') { $reason = "$(Read-Host 'Reason (optional)')".Trim() }
    if (-not $reason) { $reason = 'No reason given' }
    Assert-QuotedText $reason 'Reason'
    $process = Get-ServerProcess
    Require ($Action -ne 'kick' -or $null -ne $process) 'The server is not running, so nobody can be kicked.'
    if ($Action -eq 'ban') {
        $roles = (Read-CfgText (Join-Path $Directory 'users.cfg')) -split '\r?\n'
        Require (-not @($roles | Where-Object { $_ -match ('^\uFEFF?\s*(ownerid|moderatorid)\s+"?' + $steam + '"?(\s|$)') }).Count) 'That ID is an owner or moderator. Stop the server and use remove first.'
    }
    $meaning = @{kick='disconnects the player, who can join again'; ban='blocks the player from joining'; unban='lets the player join again'}[$Action]
    $word = $Action.ToUpperInvariant()
    Write-Host "$word $steam`: $meaning."
    Require ("$(Read-Host "Type $word $steam")" -ceq "$word $steam") 'Cancelled.'
    if (-not $process) { Set-StoppedBan $Directory $Action $steam $reason; return }
    if ($Action -eq 'kick') {
        $reply = Invoke-ConsoleQuery $process "kick $steam `"$reason`"" $null 3
        Show-ReplyLines $reply.Text
        Write-Caution 'Sent, not confirmed. Use players to see who is still connected.'
        return
    }
    $file = Get-BanFile $Directory
    $before = Get-FileStamp $file
    $offset = Get-LogLength
    if ($Action -eq 'ban') {
        Send-ConsoleLine $process "banid $steam `"banned`" `"$reason`""
        Start-Sleep -Milliseconds 500
        Send-ConsoleLine $process "kick $steam `"$reason`""
    } else { Send-ConsoleLine $process "unban $steam" }
    Start-Sleep -Milliseconds 500
    # Without this the ban list is only kept in memory until the server stops.
    Send-ConsoleLine $process 'server.writecfg'
    $saved = $false
    for ($attempt=0; $attempt -lt 20 -and -not $saved; $attempt++) {
        Start-Sleep -Milliseconds 500
        # The file has to be rewritten after the command and show the result.
        try { $saved = (Get-FileStamp $file) -cne $before -and (Test-Banned $Directory $steam) -eq ($Action -eq 'ban') } catch {}
    }
    Show-ReplyLines (Read-LogFrom $offset)
    if ($saved) { Write-Good "Confirmed in the saved ban list: bans.cfg $(if ($Action -eq 'ban') { 'now holds' } else { 'no longer holds' }) this ID." }
    else { Write-Caution 'Sent, not confirmed: the saved ban list does not show the change. Check the server window.' }
    if ($Action -eq 'ban') { Write-Caution 'Whether the player was disconnected is not confirmed. Use players to check.' }
}

function Invoke-ConsoleCommandLine([string[]]$Words) {
    $process = Get-ServerProcess
    Assert-RunningServer $process
    $line = ($Words -join ' ').Trim()
    if (-not $line) { $line = "$(Read-Host 'Command, for example status (Enter cancels)')".Trim() }
    if (-not $line) { return }
    $reply = Invoke-ConsoleQuery $process $line $null 4
    Show-ReplyLines $reply.Text
    Write-Caution 'Sent, not confirmed. The reply, if any, is above or in the server window.'
}
