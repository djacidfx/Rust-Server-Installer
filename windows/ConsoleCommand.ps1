# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
# Types one command into the console of a server owned by the current user.
# Runs as its own process because attaching to a console detaches the current one.
# Delivery is not proof of effect. Callers verify the save separately.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][int]$ProcessId,
    # Only the confirmed stop names these. Any other line arrives in WILDCAT_CONSOLE_LINE and is checked.
    [ValidateSet('server.save','quit')][string]$Command,
    [Parameter(Mandatory)][string]$ExpectedPath
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Common.ps1"
. "$PSScriptRoot/Console.ps1"
$line = $Command
if (-not $line) {
    $line = [string]$env:WILDCAT_CONSOLE_LINE
    Assert-ConsoleLine $line
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ServerConsoleInput
{
    [StructLayout(LayoutKind.Explicit, CharSet = CharSet.Unicode)]
    struct InputRecord
    {
        [FieldOffset(0)] public ushort EventType;
        [FieldOffset(4)] public int KeyDown;
        [FieldOffset(8)] public ushort RepeatCount;
        [FieldOffset(10)] public ushort VirtualKeyCode;
        [FieldOffset(12)] public ushort VirtualScanCode;
        [FieldOffset(14)] public char UnicodeChar;
        [FieldOffset(16)] public uint ControlKeyState;
    }

    [DllImport("kernel32.dll", SetLastError = true)] static extern bool FreeConsole();
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AttachConsole(uint processId);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint GetConsoleProcessList(uint[] list, uint count);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateFile(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, EntryPoint = "WriteConsoleInputW")]
    static extern bool WriteConsoleInput(IntPtr input, InputRecord[] records, uint count, out uint written);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern short VkKeyScan(char character);

    public static int Send(uint processId, string command)
    {
        FreeConsole();
        if (!AttachConsole(processId)) return 2;
        try
        {
            // Only the server and this helper may share the console, so a shell never receives the text.
            if (GetConsoleProcessList(new uint[8], 8) != 2) return 3;
            IntPtr input = CreateFile("CONIN$", 0xC0000000u, 3u, IntPtr.Zero, 3u, 0u, IntPtr.Zero);
            if (input == new IntPtr(-1)) return 4;
            try
            {
                string line = command + "\r";
                InputRecord[] records = new InputRecord[line.Length * 2];
                for (int i = 0; i < records.Length; i++)
                {
                    char character = line[i / 2];
                    records[i].EventType = 1;
                    records[i].KeyDown = i % 2 == 0 ? 1 : 0;
                    records[i].RepeatCount = 1;
                    records[i].UnicodeChar = character;
                    short key = VkKeyScan(character);
                    records[i].VirtualKeyCode = character == '\r' ? (ushort)13 : key == -1 ? (ushort)0 : (ushort)(key & 0xFF);
                }
                uint written;
                if (!WriteConsoleInput(input, records, (uint)records.Length, out written) || written != records.Length) return 5;
                return 0;
            }
            finally { CloseHandle(input); }
        }
        finally { FreeConsole(); }
    }
}
'@
$target = Get-Process -Id $ProcessId
if ($target.Path -ne $ExpectedPath) { exit 6 }
exit [ServerConsoleInput]::Send([uint32]$ProcessId, $line)
