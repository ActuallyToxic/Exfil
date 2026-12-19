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
    # The console build prints export output to this window.
    $local = Get-ChildItem "$root\tools\godot" -Filter "Godot*_win64_console.exe" -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($local) { $Godot = $local.FullName }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    throw "Godot not found. Install Godot 4, then run: .\build.ps1 -Godot <path to Godot.exe>"
}

New-Item -ItemType Directory -Force "$root\build\windows" | Out-Null
# Keep Godot from importing or packing the build output and the local editor.
foreach ($d in "build", "tools") {
    if (Test-Path "$root\$d") { New-Item -ItemType File -Force "$root\$d\.gdignore" | Out-Null }
}
Write-Host "Using $Godot"

# First run: import assets so the export has everything.
& $Godot --headless --path $root --import | Out-Host

# Quick headless raid to catch script errors before exporting.
$smoke = & $Godot --headless --path $root -- --smoke 2>&1 | Out-String
if ($smoke -notmatch "SMOKE: OK") { Write-Host $smoke; throw "Smoke test failed." }
Write-Host "Smoke test passed."

& $Godot --headless --path $root --export-release "Windows Desktop" "$root\build\windows\Exfil.exe" | Out-Host

if (Test-Path "$root\build\windows\Exfil.exe") {
    $size = [math]::Round((Get-Item "$root\build\windows\Exfil.exe").Length / 1MB, 1)
    Write-Host "Built build\windows\Exfil.exe ($size MB)"
} else {
    throw "Export failed. Check that the export templates match your Godot version (Editor > Manage Export Templates)."
}
