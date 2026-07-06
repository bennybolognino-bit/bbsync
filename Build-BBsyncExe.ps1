param(
    [string]$AppName = "BB sync"
)

$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$ps1Path = Join-Path $base "BB sync.ps1"
$branding = Join-Path $base "branding"
$icoPath = Join-Path $branding "bb-sync.ico"
$dist = Join-Path $base "dist"
$outputExe = Join-Path $dist "BB sync.exe"

New-Item -ItemType Directory -Force -Path $dist | Out-Null

if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    Install-Module -Name ps2exe -Scope CurrentUser -Force
}

Import-Module ps2exe

$params = @{
    inputFile = $ps1Path
    outputFile = $outputExe
    noConsole = $true
    title = $AppName
    product = $AppName
    company = "BB"
    description = "BB sync desktop application"
    copyright = "BB"
}

if (Test-Path $icoPath) {
    $params.iconFile = $icoPath
}

Invoke-ps2exe @params

Write-Host "Creato EXE: $outputExe"
