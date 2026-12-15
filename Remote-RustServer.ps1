# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Maintain Rust servers on other computers or game hosts. See docs/REMOTE.md.
#   .\Remote-RustServer.ps1 add NAME ssh-linux host=H user=U [port=22] [instance=default]
#   .\Remote-RustServer.ps1 add NAME ssh-windows host=H user=U [port=22] root=C:\Users\U\AppData\Local\RustServer
#   .\Remote-RustServer.ps1 add NAME pterodactyl url=https://panel.example.com server=8CHARID
#   .\Remote-RustServer.ps1 setup (asks questions) | key NAME | list | remove NAME | NAME ACTION [WORDS]
[CmdletBinding()]
param([Parameter(Position=0)][string]$Command, [Parameter(Position=1,ValueFromRemainingArguments)][string[]]$Rest)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/windows/Remote.ps1"
$Rest = @($Rest | Where-Object { $null -ne $_ })
try {
    if (-not $Command) {
        Write-Host 'menu (pick from lists) | setup (asks questions) | add NAME TYPE KEY=VALUE ... | key NAME | list | remove NAME | NAME ACTION [WORDS]'
    } elseif ($Command -ceq 'setup' -and -not $Rest.Count) {
        exit (Start-RemoteSetup)
    } elseif ($Command -ceq 'menu' -and -not $Rest.Count) {
        exit (Show-RemoteMenu)
    } elseif ($Command -ceq 'list') {
        foreach ($entry in (Read-RemoteProfiles).GetEnumerator()) {
            $place = if ($entry.Value.Contains('url')) { $entry.Value.url } else { "$($entry.Value.user)@$($entry.Value.host)" }
            Write-Host "$($entry.Key) | $($entry.Value.type) | $place"
        }
    } elseif ($Command -ceq 'add' -and $Rest.Count -ge 2) {
        $fields = @{}
        foreach ($item in ($Rest | Select-Object -Skip 2)) { $pair = $item -split '=',2; if ($pair.Count -eq 2) { $fields[$pair[0]] = $pair[1] } }
        Add-RemoteProfile $Rest[0] $Rest[1] $fields
        Write-Host "Saved $($Rest[0]). Try it with: $($Rest[0]) status"
    } elseif ($Command -ceq 'remove' -and $Rest.Count -eq 1) {
        Assert-Remote ("$(Read-Host "Type REMOVE $($Rest[0]) to go on")".Trim() -ceq "REMOVE $($Rest[0])") 'Cancelled.'
        Remove-RemoteProfile $Rest[0]
    } elseif ($Command -ceq 'key' -and $Rest.Count -eq 1) {
        Set-RemoteKey $Rest[0] (Read-PanelKey)
        Write-Host 'Stored for this Windows account only.'
    } elseif ($Rest.Count -ge 1) {
        exit (Invoke-RemoteAction $Command $Rest[0] @($Rest | Select-Object -Skip 1))
    } else {
        Write-Host 'menu (pick from lists) | setup (asks questions) | add NAME TYPE KEY=VALUE ... | key NAME | list | remove NAME | NAME ACTION [WORDS]'
    }
} catch {
    [Console]::Error.WriteLine("Stopped: $($_.Exception.Message)")
    exit 1
}
