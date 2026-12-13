# Presentation only. Nothing here decides what the manager does or claims a result it did not get.
# ASCII only, so Windows PowerShell 5.1 and legacy consoles show it correctly.

function Test-UiPlain {
    try { return [bool]$env:WILDCAT_PLAIN -or [Console]::IsOutputRedirected } catch { return $true }
}

function Get-UiWidth {
    try { $width = [Console]::WindowWidth } catch { $width = 0 }
    if ($width -lt 20) { return 80 }
    return $width
}

# Colour is extra: every message also carries a text tag. NO_COLOR or plain mode turns it off.
function Write-Ui([string]$Text,[string]$Colour) {
    if ($Colour -and -not $env:NO_COLOR -and -not (Test-UiPlain)) { Write-Host $Text -ForegroundColor $Colour }
    else { Write-Host $Text }
}

function Write-Info([string]$Text) { Write-Ui "[INFO] $Text" 'Cyan' }
function Write-Good([string]$Text) { Write-Ui "[ OK ] $Text" 'Green' }
function Write-Danger([string]$Text) { Write-Ui "[DANGER] $Text" 'Red' }

function Show-Banner {
    if ((Test-UiPlain) -or (Get-UiWidth) -lt 64) { return }
    foreach ($line in @(
        ' _____________________________________________________________',
        '|#|                                                       |#|',
        '|#|    /\_/\      W I L D C A T   S T U D I O            |#|',
        '|#|   ( x.o )     R U S T   S E R V E R   C R E W        |#|',
        '|#|    > ^ <      salvaged, bolted down, kept running    |#|',
        '|#|_______________________________________________________|#|'
    )) { Write-Ui $line 'DarkYellow' }
}

function Show-Screen([string]$Title,[switch]$Danger) {
    $colour = if ($Danger) { 'Red' } else { 'DarkYellow' }
    if (Test-UiPlain) { Write-Host "== $Title =="; return }
    $rule = '=' * [Math]::Min(63,(Get-UiWidth) - 1)
    Write-Ui $rule $colour
    Write-Ui "  $Title" $colour
    Write-Ui $rule $colour
}

# Flavour text for long waits. It never states progress or success.
function Show-Quip {
    if (Test-UiPlain) { return }
    $lines = @(
        'Somewhere a naked survivor is already planning to raid this box.',
        'Large download ahead. Good time to argue about which monument is best.',
        'No helicopters were provoked in the making of this step.',
        'If this were a furnace you would have metal fragments by now.',
        'Your future players have not yet lost a single door. Enjoy it.',
        'Rocks first, sulfur later, patience always.'
    )
    Write-Ui ('  ' + ($lines | Get-Random)) 'DarkGray'
}

# SteamCMD reports its own percentage. Nothing is shown until it does.
function Get-SteamPercent([string]$Line) {
    if ($Line -match 'Update state \(0x[0-9a-fA-F]+\) ([a-z ]+), progress: ([0-9]{1,3})(\.[0-9]+)?') {
        $percent = [int]$Matches[2]
        if ($percent -le 100) { return [pscustomobject]@{Stage=$Matches[1].Trim(); Percent=$percent} }
    }
}
