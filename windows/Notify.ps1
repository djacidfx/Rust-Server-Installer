# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Opt-in notices to an HTTPS webhook that accepts Discord-style JSON. The address is a secret: it is
# stored protected for this Windows account, typed only at a hidden prompt, and never printed or logged.
# Sending never changes the outcome of the operation that sent it.

$NoticeTexts = @{
    'crash' = 'The server stopped unexpectedly.'
    'hang' = 'The server stopped answering.'
    'restart-limit' = 'Crash restart gave up. The server stays stopped.'
    'update-done' = 'An update finished.'
    'update-failed' = 'An update failed. Check the server.'
    'backup-failed' = 'A backup failed.'
    'wipe-done' = 'A wipe finished.'
    'start-failed' = 'The server could not be started automatically. Check the server.'
    'wipe-failed' = 'A scheduled wipe did not happen. Check the server.'
    'manager-update' = 'A newer version of the server management scripts is available. Open update-center.'
    'manager-update-done' = 'The server management scripts were updated. The game server was not stopped.'
    'manager-update-failed' = 'An update of the server management scripts failed. Open update-center history.'
    'manager-update-restarted' = 'The server management scripts were updated and the server was restarted, as approved.'
    'manager-update-stopped' = 'The server management scripts were updated, but the server did not start again and is stopped. Start it and check it.'
    'manager-update-restarted-unchanged' = 'The server was restarted for an approved update of its management scripts, but the update was not installed. Open update-center history.'
    'manager-update-failed-stopped' = 'An update of the server management scripts failed and the server did not start again. It is stopped. Start it and check it.'
    'test' = 'Test message. Notifications work.'
}
$NoticeGapSeconds = 300

function Test-NotifyEnabled([string]$Root) { return Test-Path -LiteralPath (Join-Path $Root 'notify.json') }

function Assert-WebhookUrl([string]$Url) {
    Require ($Url.Length -le 500 -and $Url -cmatch '\Ahttps://[A-Za-z0-9.-]+(:[0-9]{2,5})?/[A-Za-z0-9._~%/-]*(\?[A-Za-z0-9=&_.-]*)?\z') 'Use the https webhook address exactly as your chat service shows it.'
}

# On Windows this is DPAPI: only the same Windows account on the same PC can read it back.
function Protect-Secret([string]$Text) { return ConvertFrom-SecureString (ConvertTo-SecureString $Text -AsPlainText -Force) }
function Get-PlainText([Security.SecureString]$Secure) { return (New-Object Net.NetworkCredential('',$Secure)).Password }

# True only when the address answered with success. The error text is dropped because it can hold the address.
function Send-Webhook([string]$Url,[string]$Text) {
    $body = @{content=$Text; allowed_mentions=@{parse=@()}} | ConvertTo-Json -Depth 3 -Compress
    $ProgressPreference = 'SilentlyContinue'
    try {
        $reply = Invoke-WebRequest -Uri $Url -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -UseBasicParsing -TimeoutSec 10 -MaximumRedirection 0 -ErrorAction Stop
        return ($reply.StatusCode -ge 200 -and $reply.StatusCode -lt 300)
    } catch { return $false }
}

function Get-NoticeText([string]$Root,[string]$Kind) {
    $name = 'Rust server'
    try {
        $data = Get-Content -Raw -LiteralPath (Join-Path $Root 'server-config.json') | ConvertFrom-Json
        if ([string]$data.Hostname -cmatch '\A[\w][\w .,!()-]{0,79}\z') { $name = "Rust server $($data.Hostname)" }
    } catch {}
    return "$name`: $($NoticeTexts[$Kind])"
}

function Send-SavedNotice([string]$Root,[string]$Kind) {
    $saved = Get-Content -Raw -LiteralPath (Join-Path $Root 'notify.json') | ConvertFrom-Json
    $url = Get-PlainText (ConvertTo-SecureString ([string]$saved.Url))
    Assert-WebhookUrl $url
    return (Send-Webhook $url (Get-NoticeText $Root $Kind))
}

# Never throws. The same kind of notice is sent at most once in five minutes.
function Send-Notice([string]$Root,[string]$Kind) {
    try {
        if (-not (Test-NotifyEnabled $Root)) { return }
        $stamp = Join-Path $Root "notify-last-$Kind.txt"
        if ((Test-Path -LiteralPath $stamp) -and ((Get-Date) - (Get-Item -LiteralPath $stamp).LastWriteTime).TotalSeconds -lt $NoticeGapSeconds) { return }
        Set-Content -LiteralPath $stamp -Value $Kind -Encoding ASCII
        if (-not (Send-SavedNotice $Root $Kind)) { Write-Warning 'A notification could not be sent. Nothing else is affected. Try notify test.' }
    } catch {
        try { Write-Warning 'A notification could not be sent. Nothing else is affected. Try notify test.' } catch {}
    }
}

function Invoke-NotifyCommand([string]$Root,[string[]]$Words) {
    Require (-not ($Words.Count -gt 1)) 'Use notify, then set, test or off. The address is asked for at a hidden prompt, never on the command line.'
    $file = Join-Path $Root 'notify.json'
    $word = if ($Words.Count) { $Words[0] } else { '' }
    if (-not $word -or $word -eq 'status') {
        Write-Host "Notifications are $(if (Test-NotifyEnabled $Root) { 'on' } else { 'off' })."
        Write-Host 'Sent for: unexpected stop, a server that stops answering, crash restart giving up, update done or failed, failed backup, wipe done, scheduled wipe missed, failed automatic start.'
        Write-Host 'An unexpected stop is noticed only for a server started by this manager, while you stay signed in.'
        if (-not $word -and $env:WILDCAT_FROM_MENU) { $word = "$(Read-Host 'set, test, off, or Enter to cancel')".Trim() }
        if (-not $word -or $word -eq 'status') { return }
    }
    Require ($word -in @('set','test','off')) 'Use notify set, notify test or notify off. Never put the address on the command line.'
    if ($word -eq 'off') {
        foreach ($old in Get-ChildItem -LiteralPath $Root -File | Where-Object Name -Like 'notify.*') { Remove-Item -LiteralPath $old.FullName -Force }
        Write-Host 'Notifications are off and the stored address is deleted.'
        return
    }
    if ($word -eq 'set') {
        Write-Host 'Paste the https webhook address. It is hidden, and stored so that only your Windows account can read it.'
        $typed = Read-Host 'Webhook address (Enter cancels)' -AsSecureString
        $url = if ($typed -is [Security.SecureString]) { Get-PlainText $typed } else { "$typed" }
        $url = $url.Trim()
        if (-not $url) { Write-Host 'Nothing changed.'; return }
        Assert-WebhookUrl $url
        Write-JsonFile $file ([ordered]@{Url=(Protect-Secret $url)})
        # Write-JsonFile keeps the replaced file, which would keep an earlier address. Not -Filter,
        # where the pattern would also match notify.json itself.
        foreach ($old in Get-ChildItem -LiteralPath $Root -File | Where-Object Name -Like 'notify.json.*') { Remove-Item -LiteralPath $old.FullName -Force }
        Write-Host 'Notifications are on. Send notify test to check them.'
        return
    }
    Require (Test-NotifyEnabled $Root) 'Notifications are off. Use notify set first.'
    $sent = $false
    try { $sent = Send-SavedNotice $Root 'test' } catch {}
    Require $sent 'The test message was not accepted. Check the address and your connection, then use notify set.'
    Write-Host 'Test message accepted by the webhook address.'
}
