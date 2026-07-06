$ErrorActionPreference = "Stop"

$buildDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$issPath = Join-Path $buildDir "BB-sync-setup.iss"

$possibleIscc = @(
    "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
    "C:\Program Files\Inno Setup 6\ISCC.exe"
)

$iscc = $possibleIscc | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) {
    throw "Inno Setup Compiler non trovato. Installa Inno Setup 6."
}

& $iscc $issPath
if ($LASTEXITCODE -ne 0) {
    throw "Compilazione installer fallita."
}

Write-Host "Installer creato in ..\dist"
