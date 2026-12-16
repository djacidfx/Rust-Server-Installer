# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 WildCat Studio
# The journal behind an Update Center change to one server's management scripts and launchers.
# Self-contained on purpose: a copy of this file is placed beside the journal before anything changes,
# and the manager runs that copy first when it finds a journal. At that moment the other scripts may be
# a mix of two versions, so nothing here may use them.
param([string]$WildcatRecoverRoot)

# Tests replace this to end the process between two steps.
if (-not (Get-Command Invoke-UpdateCheckpoint -ErrorAction SilentlyContinue)) {
    function Invoke-UpdateCheckpoint([string]$Name) {}
}

function Get-UpdateWorkFolder([string]$Root) { return Join-Path $Root 'management\update' }
function Get-UpdateJournalFile([string]$Root) { return Join-Path $Root 'management\update\journal.json' }

# A scanner or an editor holds a file only for a moment. Anything longer is reported.
function Invoke-UpdateRetry([scriptblock]$Use) {
    for ($attempt = 1; ; $attempt++) {
        try { return (& $Use) }
        catch {
            $cause = $_.Exception
            while ($cause.InnerException -and $cause -isnot [IO.IOException] -and $cause -isnot [UnauthorizedAccessException]) { $cause = $cause.InnerException }
            if (($cause -isnot [IO.IOException] -and $cause -isnot [UnauthorizedAccessException]) -or $attempt -ge 20) { throw }
            [Threading.Thread]::Sleep(250)
        }
    }
}

function Get-UpdateFileHash([string]$Path) {
    $stream = [IO.File]::Open($Path,'Open','Read','ReadWrite, Delete')
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}

# Flushed to disk before it returns.
function Write-UpdateBytes([string]$Path,[byte[]]$Bytes) {
    $stream = [IO.File]::Open($Path,'Create','Write','None')
    try { $stream.Write($Bytes,0,$Bytes.Length); $stream.Flush($true) } finally { $stream.Dispose() }
}

# Puts complete content in place with one rename, so a kill leaves the old file or the new one.
function Set-UpdateContent([string]$Path,[byte[]]$Bytes) {
    $folder = Split-Path $Path
    if (-not [IO.Directory]::Exists($folder)) { $null = [IO.Directory]::CreateDirectory($folder) }
    $temp = $Path + '.update-new'
    Invoke-UpdateRetry {
        Write-UpdateBytes $temp $Bytes
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp,$Path,[NullString]::Value) }
        else { [IO.File]::Move($temp,$Path) }
    }
}

function Write-UpdateJson([string]$Path,$Value) {
    Set-UpdateContent $Path ([Text.UTF8Encoding]::new($false).GetBytes((ConvertTo-Json -InputObject $Value -Depth 10)))
}

function Read-UpdateJson([string]$Path) {
    return ([IO.File]::ReadAllText($Path) | ConvertFrom-Json)
}

function Remove-UpdateItem([string]$Path) {
    Invoke-UpdateRetry {
        if ([IO.File]::Exists($Path)) { [IO.File]::Delete($Path) }
        elseif ([IO.Directory]::Exists($Path)) { [IO.Directory]::Delete($Path,$true) }
    }
}

# Only paths this updater writes may appear in a journal.
function Assert-UpdateJournalPath([string]$Path) {
    if ($Path -cnotmatch '\A(management/(Manage-RustServer\.ps1|windows/[A-Za-z0-9][A-Za-z0-9._-]*\.(ps1|json)|Rust_Server_Administrator_Handbook\.html|LICENSE|THIRD_PARTY\.md)|[A-Za-z]+\.bat|server-config\.json)\z') {
        throw "The update journal names an unexpected file: $Path"
    }
}

function Read-UpdateJournal([string]$Root) {
    $file = Get-UpdateJournalFile $Root
    if (-not [IO.File]::Exists($file)) { return }
    $journal = Read-UpdateJson $file
    if ($journal.format -ne 1 -or $journal.kind -cnotin @('update','rollback') -or $journal.phase -cnotin @('applying','committed')) {
        throw "The update journal $file cannot be read. Nothing was changed."
    }
    foreach ($entry in @($journal.files)) { Assert-UpdateJournalPath ([string]$entry.path) }
    return $journal
}

# Puts every file of an unfinished change back as it was, last change first. Safe to repeat.
function Undo-UpdateJournal([string]$Root,$Journal) {
    $work = Get-UpdateWorkFolder $Root
    $files = @($Journal.files)
    for ($i = $files.Count - 1; $i -ge 0; $i--) {
        $entry = $files[$i]
        $live = Join-Path $Root $entry.path
        if ($entry.existed) {
            $saved = Join-Path (Join-Path $work 'saving') $entry.path
            if (-not [IO.File]::Exists($live) -or (Get-UpdateFileHash $live) -cne (Get-UpdateFileHash $saved)) {
                Set-UpdateContent $live ([IO.File]::ReadAllBytes($saved))
            }
        } elseif ([IO.File]::Exists($live)) { Remove-UpdateItem $live }
        if ([IO.File]::Exists($live + '.update-new')) { Remove-UpdateItem ($live + '.update-new') }
        Invoke-UpdateCheckpoint "undone:$($entry.path)"
    }
    Remove-UpdateItem (Get-UpdateJournalFile $Root)
    foreach ($name in @('incoming','saving','recover.ps1')) { Remove-UpdateItem (Join-Path $work $name) }
}

# After the commit the change stands; this only tidies up and keeps the previous copy. Safe to repeat.
function Complete-UpdateJournal([string]$Root,$Journal) {
    $work = Get-UpdateWorkFolder $Root
    $saving = Join-Path $work 'saving'
    $previous = Join-Path $work 'previous'
    $record = Join-Path $work 'previous.json'
    if ($Journal.kind -ceq 'update') {
        if ([IO.Directory]::Exists($saving)) {
            Remove-UpdateItem $record
            Remove-UpdateItem $previous
            Invoke-UpdateCheckpoint 'finalize'
            Invoke-UpdateRetry { [IO.Directory]::Move($saving,$previous) }
        }
        Write-UpdateJson $record ([ordered]@{format=1; from=$Journal.from; to=$Journal.to; files=@($Journal.files)})
    } else {
        foreach ($item in @($record,$previous,$saving)) { Remove-UpdateItem $item }
    }
    Remove-UpdateItem (Join-Path $work 'incoming')
    Remove-UpdateItem (Get-UpdateJournalFile $Root)
    Remove-UpdateItem (Join-Path $work 'recover.ps1')
}

# Called with the manager lock of the server held. Returns none, undone or completed.
function Resolve-UpdateJournal([string]$Root) {
    $journal = Read-UpdateJournal $Root
    if (-not $journal) { return 'none' }
    if ($journal.phase -ceq 'committed') { Complete-UpdateJournal $Root $journal; return 'completed' }
    Undo-UpdateJournal $Root $journal
    return 'undone'
}

if ($WildcatRecoverRoot) {
    $recoverLock = $null
    for ($attempt = 1; -not $recoverLock; $attempt++) {
        try { $recoverLock = [IO.File]::Open((Join-Path $WildcatRecoverRoot 'manager.lock'),'OpenOrCreate','ReadWrite','None') }
        catch {
            if ($attempt -ge 10) { throw 'The management scripts of this server are being updated right now, or other maintenance is running. Try again in a minute.' }
            [Threading.Thread]::Sleep(500)
        }
    }
    try {
        switch (Resolve-UpdateJournal $WildcatRecoverRoot) {
            'undone' { Write-Host 'An update of the management scripts was interrupted. The previous scripts are back.' }
            'completed' { Write-Host 'An update of the management scripts had finished and was tidied up.' }
        }
    } finally { $recoverLock.Dispose() }
}
