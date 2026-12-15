# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Starts the server from a process that has no console, so it gets its own window.
# Started directly, Rust moves into the caller's window and the shell there takes what is typed.
# Runs as its own process because leaving a console affects only the process that does it.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$WorkingDirectory
)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace WildCat -Name Console -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool FreeConsole();'
$null = [WildCat.Console]::FreeConsole()
# The arguments arrive in the environment so their quoting is not rewritten on the way.
$null = Start-Process -FilePath $Exe -WorkingDirectory $WorkingDirectory -ArgumentList $env:WILDCAT_LAUNCH_LINE -PassThru
exit 0
