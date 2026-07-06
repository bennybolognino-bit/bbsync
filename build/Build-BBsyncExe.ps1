param(
    [string]$Version = "1.0.0"
)

$base = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ps1Path = Join-Path $base "BB sync.ps1"
$brandingDir = Join-Path $base "branding"
$icoPath = Join-Path $brandingDir "bb-sync.ico"
$distDir = Join-Path $base "dist"
$outputExe = Join-Path $distDir "BB sync.exe"

if (-not (Test-Path $ps1Path)) {
    throw "Script principale non trovato: $ps1Path"
}

New-Item -ItemType Directory -Force -Path $distDir | Out-Null

if (-not (Get-Module -ListAvailable -Name ps2exe)) {
    Install-Module -Name ps2exe -Scope CurrentUser -Force
}

Import-Module ps2exe

$params = @{
    inputFile = $ps1Path
    outputFile = $outputExe
    noConsole = $true
    title = "BB sync"
    product = "BB sync"
    company = "BB"
    description = "BB sync desktop application"
    version = $Version
    copyright = "BB"
}

if (Test-Path $icoPath) {
    $params.iconFile = $icoPath
}

Invoke-ps2exe @params

Write-Host "EXE creato: $outputExe"
