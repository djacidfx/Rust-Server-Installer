function Get-ServerProcess {
    $matchesHere = @(Get-CimInstance Win32_Process -Filter "Name='RustDedicated.exe'" | Where-Object {
        Require (-not [string]::IsNullOrEmpty($_.ExecutablePath)) 'Cannot verify a running server. Check Task Manager.'
        $_.ExecutablePath -eq $exe
    })
    Require ($matchesHere.Count -le 1) 'Multiple servers detected in this folder.'
    if ($matchesHere.Count) {
        $process = Get-Process -Id $matchesHere[0].ProcessId
        Require ($process.Path -eq $exe) 'Process changed. Try again.'
        return $process
    }
}

function Test-Listening($Process) {
    $tcp = @(Get-NetTCPConnection -State Listen | Where-Object {
        $_.OwningProcess -eq $Process.Id -and $_.LocalPort -eq $c.RconPort
    })
    foreach ($listener in $tcp) {
        Require ($listener.LocalAddress -eq '127.0.0.1') 'Unexpected RCON address. Shut down at the console.'
    }
    $udp = @(Get-NetUDPEndpoint | Where-Object { $_.OwningProcess -eq $Process.Id } |
        Select-Object -ExpandProperty LocalPort)
    return ($tcp.Count -eq 1 -and $c.GamePort -in $udp -and $c.QueryPort -in $udp)
}

function Start-Game {
    Require ($null -eq (Get-ServerProcess)) 'Already running.'
    if ($c.BackupBeforeStart -eq $true) { New-IdentityBackup $InstallRoot $identityDir }
    $line = Get-LaunchLine $c $logFile
    $p = Start-Process -FilePath $exe -WorkingDirectory $gameDir -ArgumentList $line -PassThru
    for ($attempt=0; $attempt -lt 180; $attempt++) {
        Start-Sleep -Seconds 5
        Require (-not $p.HasExited) 'Exited during startup. Inspect server.log privately.'
        if (Test-Listening $p) {
            Write-Host "Listening. Try client.connect 127.0.0.1:$($c.GamePort) from Rust on this PC."
            return
        }
    }
    throw 'Startup unconfirmed. Check status and logs. The process may still be running.'
}

function Stop-Game {
    $p = Get-ServerProcess
    if (-not $p) { Write-Host 'Already stopped.'; return }
    Write-Host 'In the Rust server console enter server.save, wait for confirmation, then enter quit.'
    Require ($p.WaitForExit(300000)) 'Still running. No forced shutdown attempted.'
    Require ($p.ExitCode -eq 0) 'Abnormal exit. Check the save before restarting.'
}
