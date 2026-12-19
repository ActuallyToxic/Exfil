# Builds build\windows\Exfil.exe (a single file, game data embedded).
# Needs the Godot 4 editor and its export templates for the same version.
#   .\build.ps1                         # finds Godot on PATH, in $env:GODOT, or in tools\godot\
#   .\build.ps1 -Godot C:\path\Godot.exe
param([string]$Godot = $env:GODOT)

$ErrorActionPreference = "Stop"
$root = $PSScriptRoot

if (-not $Godot) {
    $cmd = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    $local = Get-ChildItem "$root\tools\godot" -Filter "Godot*_win64.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch "console" } | Select-Object -First 1
    if ($local) { $Godot = $local.FullName }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    throw "Godot not found. Install Godot 4, then run: .\build.ps1 -Godot <path to Godot.exe>"
}

New-Item -ItemType Directory -Force "$root\build\windows" | Out-Null
Write-Host "Using $Godot"

# First run: import assets so the export has everything.
& $Godot --headless --path $root --import | Out-Host
& $Godot --headless --path $root --export-release "Windows Desktop" "$root\build\windows\Exfil.exe" | Out-Host

if (Test-Path "$root\build\windows\Exfil.exe") {
    $size = [math]::Round((Get-Item "$root\build\windows\Exfil.exe").Length / 1MB, 1)
    Write-Host "Built build\windows\Exfil.exe ($size MB)"
} else {
    throw "Export failed. Check that the export templates match your Godot version (Editor > Manage Export Templates)."
}
