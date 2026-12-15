# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2023-2026 WildCat Studio
function Test-Runtime {
    $system = [Environment]::SystemDirectory
    foreach ($file in @('vcruntime140.dll','vcruntime140_1.dll','msvcp140.dll')) {
        if (-not (Test-Path -LiteralPath (Join-Path $system $file) -PathType Leaf)) { return $false }
    }
    return $true
}

function Assert-RuntimeInstaller([string]$File) {
    $expected = '7aca0477c32519e54d888102ecf02495c8c05f83d61858a73bf75958ddc29835'
    Require ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -eq $expected) 'Runtime checksum failed.'
    $signature = Get-AuthenticodeSignature -LiteralPath $File
    Require ($signature.Status -eq 'Valid' -and
        $signature.SignerCertificate.Subject -match '^CN=Microsoft Corporation,') 'Microsoft signature verification failed.'
}

function Install-Runtime {
    if (Test-Runtime) { return }
    Require (AskYes 'Install missing Microsoft Visual C++ x64 runtime? Only the Microsoft installer requests elevation.') 'Runtime required.'
    $temp = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) ([guid]::NewGuid().ToString())
    New-PrivateRoot $temp
    $file = Join-Path $temp 'VC_redist.x64.exe'
    try {
        $url = 'https://download.visualstudio.microsoft.com/download/pr/abe25094-a33b-4d5d-8ada-f9e2e1bdd7a0/7ACA0477C32519E54D888102ECF02495C8C05F83D61858A73BF75958DDC29835/VC_redist.x64.exe'
        Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 180
        Assert-RuntimeInstaller $file
        Write-Host 'Windows asks for permission, then a Microsoft window opens. Read its license terms, and if you agree tick the box and choose Install.'
        Write-Host 'If you do not see the window, select it on the taskbar. Setup waits here until it closes.'
        try {
            $proc = Start-Process -FilePath $file -ArgumentList '/install /norestart' -Verb RunAs -PassThru -Wait
        } catch {
            throw 'Microsoft setup was cancelled or could not start. No server files were installed. Retry setup when ready.'
        }
        Require ($proc.ExitCode -ne 3010) 'Restart Windows and rerun setup.'
        Require ($proc.ExitCode -eq 0 -and (Test-Runtime)) 'Runtime installation failed. Check Microsoft setup.'
    } finally {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
        [IO.Directory]::Delete($temp)
    }
}
