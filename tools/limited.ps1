# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Helpers for tools/checks.ps1: keep the computer awake, and run a program with a time limit and progress lines.

if (-not ('RustCheckHelpers.LineCollector' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Runtime.InteropServices;
namespace RustCheckHelpers {
    public class LineCollector {
        public ConcurrentQueue<string> Lines = new ConcurrentQueue<string>();
        public int Closed;
        void Add(object sender, DataReceivedEventArgs e) {
            if (e.Data != null) Lines.Enqueue(e.Data); else System.Threading.Interlocked.Increment(ref Closed);
        }
        public DataReceivedEventHandler Handler { get { return Add; } }
    }
    public static class Power {
        [DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);
    }
}
'@
}

# Windows suspends a computer that nobody uses, which froze a run for hours. Call on the thread that runs the checks.
function Enable-KeepAwake { $null = [RustCheckHelpers.Power]::SetThreadExecutionState([uint32]2147483649) }  # CONTINUOUS | SYSTEM_REQUIRED
function Disable-KeepAwake { $null = [RustCheckHelpers.Power]::SetThreadExecutionState([uint32]2147483648) }

function ConvertTo-CommandLine([string[]]$Arguments) {
    return (@($Arguments | ForEach-Object { if ($_ -eq '' -or $_ -match '[\s"]') { '"' + $_.Replace('"','\"') + '"' } else { $_ } }) -join ' ')
}

# Runs a program, shows each output line as it arrives, and ends its whole process tree when the time is up.
# Returns ExitCode (-1 if it never started or was ended), TimedOut and Lines. A line says when nothing has
# been printed for HeartbeatSeconds, so a silent step can be told from a stopped one.
function Invoke-Limited([string]$Program,[string[]]$Arguments,[int]$TimeoutSeconds,[int]$HeartbeatSeconds = 300) {
    $lines = [Collections.Generic.List[string]]::new()
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $collector = New-Object RustCheckHelpers.LineCollector
    $process = New-Object Diagnostics.Process
    try {
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = (Get-Command $Program -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
        $info.Arguments = ConvertTo-CommandLine $Arguments
        $info.WorkingDirectory = (Get-Location).ProviderPath
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Console]::OutputEncoding
        $info.StandardErrorEncoding = [Console]::OutputEncoding
        $process.StartInfo = $info
        $process.add_OutputDataReceived($collector.Handler)
        $process.add_ErrorDataReceived($collector.Handler)
        $null = $process.Start()
        $process.BeginOutputReadLine()
        $process.BeginErrorReadLine()
    } catch {
        # A program that cannot start is a failed step, never a skipped one.
        $process.Dispose()
        Write-Host "The program could not be started: $($_.Exception.Message)"
        return [pscustomobject]@{ExitCode = -1; TimedOut = $false; Lines = @("The program could not be started: $($_.Exception.Message)"); Seconds = 0}
    }
    $quiet = [Diagnostics.Stopwatch]::StartNew()
    $timedOut = $false
    $drain = {
        $line = $null
        while ($collector.Lines.TryDequeue([ref]$line)) { $lines.Add($line); Write-Host $line; $quiet.Restart() }
    }
    try {
        # Done when the program has ended and both of its output pipes are closed. A child that keeps a pipe open
        # counts against the same limit as the program itself.
        while (-not ($process.HasExited -and $collector.Closed -ge 2)) {
            Start-Sleep -Milliseconds 250
            & $drain
            if ($clock.Elapsed.TotalSeconds -gt $TimeoutSeconds) { $timedOut = $true; break }
            if ($quiet.Elapsed.TotalSeconds -ge $HeartbeatSeconds) {
                Write-Host ("[{0}] still running after {1} min; no output for {2} min" -f (Get-Date -Format 'HH:mm:ss'), [int]$clock.Elapsed.TotalMinutes, [int]$quiet.Elapsed.TotalMinutes)
                $quiet.Restart()
            }
        }
        if ($timedOut) {
            # taskkill complains when the program has just ended, which is no reason to stop the run.
            $saved = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try { & taskkill.exe /PID $process.Id /T /F *> $null } finally { $ErrorActionPreference = $saved }
            $null = $process.WaitForExit(10000)
            Write-Host ("[{0}] ended after the {1} minute limit" -f (Get-Date -Format 'HH:mm:ss'), [int]($TimeoutSeconds / 60))
        }
        & $drain
        $code = if ($timedOut) { -1 } else { $process.ExitCode }
        return [pscustomobject]@{ExitCode = $code; TimedOut = $timedOut; Lines = $lines.ToArray(); Seconds = [int]$clock.Elapsed.TotalSeconds}
    } finally { $process.Dispose() }
}
