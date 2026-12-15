# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Read-only network report. Changes nothing and contacts no outside service.
function Get-AddressKind([string]$Address) {
    $bytes = ([Net.IPAddress]::Parse($Address)).GetAddressBytes()
    if ($bytes[0] -eq 127) { return 'this computer' }
    if ($bytes[0] -eq 10 -or ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31) -or
        ($bytes[0] -eq 192 -and $bytes[1] -eq 168)) { return 'private LAN' }
    if ($bytes[0] -eq 100 -and $bytes[1] -ge 64 -and $bytes[1] -le 127) { return 'carrier-grade NAT or VPN' }
    if ($bytes[0] -eq 169 -and $bytes[1] -eq 254) { return 'no network address assigned' }
    return 'public'
}

function Get-PortReport($Config,$Process) {
    foreach ($item in @(@{Name='Game'; Port=[int]$Config.GamePort}, @{Name='Query'; Port=[int]$Config.QueryPort})) {
        $owners = @(Get-NetUDPEndpoint | Where-Object { $_.LocalPort -eq $item.Port })
        $state = if (-not $owners.Count) { if ($Process) { 'PROBLEM: the running server is not listening' } else { 'free' } }
            elseif ($Process -and @($owners | Where-Object { $_.OwningProcess -ne $Process.Id }).Count -eq 0) { "open on $($owners[0].LocalAddress)" }
            else { "PROBLEM: used by process $($owners[0].OwningProcess)" }
        "$($item.Name) UDP $($item.Port): $state"
    }
    $remote = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -eq [int]$Config.RconPort })
    $exposed = @($remote | Where-Object { $_.LocalAddress -notin @('127.0.0.1','::1') })
    $admin = if ($exposed.Count) { "PROBLEM: listening on $($exposed[0].LocalAddress). Block it and stop the server." }
        elseif ($remote.Count) { 'listening on this computer only' } else { 'closed' }
    "Administration TCP $($Config.RconPort): $admin"
}

# Windows reports "no rule names this program" as an error, which is not the same as being refused.
function Get-InboundRules([string]$Program) {
    try { $filters = @(Get-NetFirewallApplicationFilter -Program $Program -ErrorAction Stop) }
    catch { if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { return }; throw }
    $filters | Get-NetFirewallRule -ErrorAction Stop | Where-Object { $_.Enabled -eq 'True' -and $_.Direction -eq 'Inbound' }
}

function Show-Diagnostics($Config,$Process,[string]$Program) {
    Write-Host 'Network report. Nothing is changed.'
    Get-PortReport $Config $Process | ForEach-Object { Write-Host $_ }
    if ($Config.Bind -eq '127.0.0.1') {
        Write-Host "Only this computer can join: client.connect 127.0.0.1:$($Config.GamePort). Choose edit and set Bind to 0.0.0.0 for LAN or internet play."
        return
    }
    $addresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike '127.*' })
    foreach ($entry in $addresses) { Write-Host "Local address $($entry.IPAddress): $(Get-AddressKind $entry.IPAddress)" }
    try {
        $rules = @(Get-InboundRules $Program)
        if (-not $rules.Count) { Write-Host 'No inbound firewall rule names this server.' }
        foreach ($rule in $rules) { Write-Host "Firewall rule '$($rule.DisplayName)': $($rule.Action), profile $($rule.Profile)" }
    } catch { Write-Host 'Firewall rules could not be read from this account.' }
    Write-Host 'If players cannot connect, an administrator can allow only these ports on trusted network profiles:'
    Write-Host "  New-NetFirewallRule -DisplayName 'Rust game' -Direction Inbound -Protocol UDP -LocalPort $($Config.GamePort),$($Config.QueryPort) -Program '$Program' -Action Allow -Profile Private"
    Write-Host "Internet play also needs UDP $($Config.GamePort) and $($Config.QueryPort) forwarded on your router. Never forward TCP $($Config.RconPort)."
    Write-Host 'If the router internet address is private or in 100.64.0.0 to 100.127.255.255, your provider uses shared NAT and forwarding alone will not work.'
    Write-Host 'Test from a device outside your network. A local test cannot prove internet reachability.'
}
