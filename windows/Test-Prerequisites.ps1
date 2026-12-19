# Read-only Windows preflight diagnostics. No installations or configuration changes.
$ErrorActionPreference = 'Stop'
$failed = $false
function Show-Check([string]$Status,[string]$Message) {
    Write-Output ("[{0}] {1}" -f $Status,$Message)
}
try {
    if ([Environment]::Is64BitOperatingSystem -and [Environment]::Is64BitProcess) {
        Show-Check 'PASS' '64-bit operating system and PowerShell process'
    } else {
        Show-Check 'FAIL' '64-bit Windows and 64-bit PowerShell are required'
        $failed = $true
    }
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    Show-Check 'INFO' ("OS: {0}" -f $os.Caption)
    if ($os.Caption -match 'Windows 11') { Show-Check 'PASS' 'Documented Windows 11 platform detected' }
    else { Show-Check 'WARN' 'This OS is not the documented Windows 11 qualification target' }
    Show-Check 'INFO' ("PowerShell: {0}" -f $PSVersionTable.PSVersion)
    if ($PSVersionTable.PSVersion.Major -lt 5) {
        Show-Check 'FAIL' 'PowerShell 5 or later is required for this diagnostic'
        $failed = $true
    }
    $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'" -ErrorAction Stop
    if ($null -ne $disk -and $null -ne $disk.FreeSpace) {
        $free = [math]::Round([double]$disk.FreeSpace / 1GB,1)
        if ($free -ge 20) { Show-Check 'PASS' ("System drive free space: {0} GiB" -f $free) }
        else { Show-Check 'WARN' ("System drive has {0} GiB free; allow at least 20 GiB on the actual install volume plus backup space" -f $free) }
    } else { Show-Check 'WARN' 'Could not determine free disk space' }
    $ram = [math]::Round([double]$os.FreePhysicalMemory / 1MB,1)
    if ($ram -ge 12) { Show-Check 'PASS' ("Available RAM: {0} GiB" -f $ram) }
    else { Show-Check 'WARN' ("Available RAM: {0} GiB; 12 GB free is baseline planning guidance" -f $ram) }
    Show-Check 'INFO' 'SteamCMD, ports, firewall, Oxide/Carbon and real-server readiness are not validated by this script'
} catch {
    Show-Check 'FAIL' ("Preflight could not complete: {0}" -f $_.Exception.Message)
    $failed = $true
}
if ($failed) { exit 1 } else { exit 0 }
