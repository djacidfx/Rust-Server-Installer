# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# The running server's own console window is the only channel: one line is typed into it, and a reply
# is looked for in server.log. No network port and no password are involved; RCON stays off.

# These end or restart the game without the confirmed save that stop waits for.
$EndingCommands = @('quit','restart','exit','shutdown','server.stop','server.restart')

function Assert-ConsoleLine([string]$Line) {
    Require ($Line.Trim().Length -gt 0 -and $Line.Length -le 400 -and $Line -notmatch '\p{C}|\p{Zl}|\p{Zp}') 'Type one command of up to 400 ordinary characters.'
    Require (-not $Line.Contains(';')) 'Send one command at a time, without semicolons.'
    $word = ($Line.Trim() -split '\s+')[0].Trim([char[]]@('"',"'")).ToLowerInvariant() -replace '^global\.',''
    Require ($word -notin $EndingCommands) 'Use stop or restart. They save the world first.'
    Require (-not $word.StartsWith('rcon.')) 'Remote administration (RCON) stays off.'
}

# One typist at a time, or two helpers would share the console and both would refuse.
function Use-ConsoleLock([string]$Root,[scriptblock]$Use) {
    $held = $null
    for ($attempt=1; -not $held; $attempt++) {
        try { $held = [IO.File]::Open((Join-Path $Root 'console.lock'),'OpenOrCreate','ReadWrite','None') }
        catch [IO.IOException] { if ($attempt -ge 60) { throw 'The server console is busy. Try again.' }; [Threading.Thread]::Sleep(250) }
    }
    try { & $Use } finally { $held.Dispose() }
}

# Delivery only: it does not show that the game acted on the line.
function Send-ConsoleLine($Process,[string]$Line) {
    Assert-ConsoleLine $Line
    Use-ConsoleLock $InstallRoot {
        $shell = (Get-Process -Id $PID).Path
        # In the environment, so the text is not rewritten by argument quoting on the way.
        $env:WILDCAT_CONSOLE_LINE = $Line
        try {
            & $shell -NoProfile -NonInteractive -File (Join-Path $PSScriptRoot 'ConsoleCommand.ps1') -ProcessId $Process.Id -ExpectedPath $exe
            Require ($LASTEXITCODE -eq 0) 'The command could not be typed into the server window. Nothing was forced.'
        } finally { $env:WILDCAT_CONSOLE_LINE = $null }
    }
}

function Get-LogLength {
    if (-not (Test-Path -LiteralPath $logFile)) { return 0L }
    $stream = [IO.File]::Open($logFile,'Open','Read','ReadWrite, Delete')
    try { return $stream.Length } finally { $stream.Dispose() }
}

function Read-LogFrom([long]$Offset) {
    if (-not (Test-Path -LiteralPath $logFile)) { return '' }
    $stream = [IO.File]::Open($logFile,'Open','Read','ReadWrite, Delete')
    try {
        if ($stream.Length -lt $Offset) { return '' }
        $null = $stream.Seek([Math]::Max($Offset,$stream.Length - 1MB),'Begin')
        return [IO.StreamReader]::new($stream).ReadToEnd()
    } finally { $stream.Dispose() }
}

# Types the line, then watches what the log gains. Value stays empty when nothing readable appeared.
function Invoke-ConsoleQuery($Process,[string]$Line,[scriptblock]$Find,[int]$Seconds = 6) {
    $offset = Get-LogLength
    Send-ConsoleLine $Process $Line
    $text = ''
    $value = $null
    for ($attempt=0; $attempt -lt ($Seconds * 2) -and $null -eq $value; $attempt++) {
        Start-Sleep -Milliseconds 500
        $text = Read-LogFrom $offset
        if ($Find) { $value = & $Find $text }
    }
    return [pscustomobject]@{Value=$value; Text=$text}
}

# The playerlist or serverinfo reply among other log lines, as an object with Items, or nothing.
function Find-ConsoleJson([string]$Text,[ValidateSet('playerlist','serverinfo')][string]$Wanted) {
    $lines = $Text -split '\r?\n'
    for ($first=0; $first -lt $lines.Count; $first++) {
        # A chat line also starts with a bracket, so only the shapes JSON takes are tried.
        if (($lines[$first] -replace '^> ','') -cnotmatch '\A(\[|\{|\[\{.*|\{".*)\s*\z') { continue }
        $json = ''
        for ($last=$first; $last -lt $lines.Count -and $last -lt $first + 5000; $last++) {
            $line = if ($last -eq $first) { $lines[$last] -replace '^> ','' } else { $lines[$last] }
            $json += $line + "`n"
            if ($line -cnotmatch '\A([\]\}]|[\[\{].*[\]\}])\s*\z') { continue }
            try { $parsed = ConvertFrom-Json $json } catch { continue }
            $items = @($parsed | ForEach-Object { $_ } | Where-Object { $null -ne $_ })
            $names = { param($Item) @($Item.PSObject.Properties | ForEach-Object Name) }
            if ($Wanted -eq 'playerlist' -and $items.Count -and $json.TrimStart().StartsWith('[') -and
                -not @($items | Where-Object { 'SteamID' -notin (& $names $_) }).Count) { return [pscustomobject]@{Items=$items} }
            if ($Wanted -eq 'serverinfo' -and $items.Count -eq 1 -and 'Framerate' -in (& $names $items[0])) { return [pscustomobject]@{Items=$items} }
            break
        }
    }
}

# Text a player controls must not carry control codes to this window.
function ConvertTo-Printable([string]$Text) { return ($Text -replace '\x1b\[[0-?]*[ -/]*[@-~]','' -replace '\p{C}','') }

function Get-ReplyLines([string]$Text) {
    $last = $null
    foreach ($raw in @($Text -split '[\r\n]+')) {
        $line = (ConvertTo-Printable $raw).TrimEnd()
        if (-not $line -or $line -eq $last -or $line -match 'password|token|[a-f0-9]{64}' -or $line.StartsWith('(Filename:')) { continue }
        $last = $line
        $line
    }
}

function Show-ReplyLines([string]$Text) {
    $lines = @(Get-ReplyLines $Text | Select-Object -Last 40)
    if (-not $lines.Count) { Write-Host 'The server log gained nothing that could be read back.'; return }
    Write-Host 'New lines in the server log since the command (other messages may be among them):'
    foreach ($line in $lines) { Write-Host "  $line" }
}
