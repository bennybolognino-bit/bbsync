param(
    [string]$Version = "1.0.0"
)

$ErrorActionPreference = "Stop"
$buildDir = Split-Path -Parent $MyInvocation.MyCommand.Path

try {
    & (Join-Path $buildDir "Build-BBsyncExe.ps1") -Version $Version
    & (Join-Path $buildDir "Build-Installer.ps1") -Version $Version
    Write-Host "Release completata."
}
catch {
    Write-Error $_
    throw
}
