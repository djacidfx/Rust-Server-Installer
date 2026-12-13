$StudioSite = 'https://wildcatstudio.us/'
$SupportSite = $StudioSite + 'support/'
$Product = 'WildCat Studio | Rust Server Installer | Development preview 1'

function Open-StudioPage([switch]$Website) {
    $url = if ($Website) { $StudioSite } else { $SupportSite }
    Write-Host $url
    try {
        if ([Environment]::UserInteractive -and [Environment]::OSVersion.Platform -eq 'Win32NT') {
            Start-Process -FilePath $url -ErrorAction Stop
        }
    } catch {
        Write-Host 'Open the link above from another browser or device.'
    }
}

function Show-Support([bool]$Success,[bool]$Interactive) {
    if (-not ($Success -and $Interactive)) { return }
    Write-Host 'Thank you for installing Rust Server Installer by WildCat Studio.'
    Write-Host 'All features are free. Voluntary contributions support maintenance and compatibility.'
    Write-Host '[1] Support WildCat Studio  [2] Visit website  [3] Continue without donating'
    try {
        switch (Read-Host 'Select [3]') {
            '1' { Open-StudioPage }
            '2' { Open-StudioPage -Website }
        }
    } catch { Write-Host 'Continuing.' }
}

function Show-Management([string]$Root,[string]$Manager) {
    $options = @('start','stop','restart','status','logs','backup','snapshots','verify','restore',
                 'update','rollback','admins','admin','remove','wipe','check','Support WildCat Studio','Help','schedule','startup','edit')
    while ($true) {
        Write-Host "$Product | $Root"
        for ($i=0; $i -lt $options.Count; $i+=3) {
            Write-Host ('[{0}] {1}   [{2}] {3}   [{4}] {5}' -f ($i+1),$options[$i],($i+2),$options[$i+1],($i+3),$options[$i+2])
        }
        $pick = Read-Host 'Number or Enter to exit'
        if ([string]::IsNullOrWhiteSpace($pick)) { return }
        if ($pick -notmatch '^[1-9][0-9]?$' -or [int]$pick -gt $options.Count) { continue }
        $op = $options[[int]$pick-1]
        $params = @{InstallRoot=$Root; Action=$op}
        try {
            if ($op -eq 'Support WildCat Studio') { Open-StudioPage; continue }
            if ($op -eq 'Help') {
                Write-Host 'Stop before maintenance. See windows/README.md. Check your backups regularly.'
                continue
            }
            if ($op -in @('verify','restore')) {
                & $Manager snapshots -InstallRoot $Root
                $params.Snapshot = Read-Host 'Backup timestamp'
            }
            if ($op -eq 'admin') { $params.Role = Read-Host 'Full control (ownerid) or limited (moderatorid)' }
            if ($op -in @('admin','remove')) { $params.SteamId = Read-Host 'Steam64 ID' }
            if ($op -eq 'wipe') { $params.Scope = Read-Host 'Reset map, blueprints or both' }
            & $Manager @params
        } catch { Write-Warning $_.Exception.Message }
    }
}
