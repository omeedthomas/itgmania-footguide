# Removes FootGuide from Simply Love, undoing its edits to metrics.ini and en.ini.
# Easiest: double-click "Uninstall FootGuide.bat". Or, in PowerShell:
#   powershell -ExecutionPolicy Bypass -File uninstall.ps1 [-ITGmania "D:\Games\ITGmania"]
param(
    # Your ITGmania folder (the one containing Themes\). Found automatically if left out.
    [string]$ITGmania = "",
    [string]$Theme = "Simply Love"
)
$ErrorActionPreference = "Stop"
. ([IO.Path]::Combine($PSScriptRoot, "tools\theme-patch.ps1"))

$themeDir = Find-ThemeDir $ITGmania $Theme
if (-not $themeDir) { exit 1 }

try {
    Remove-FootGuideEdits $themeDir
    foreach ($f in $ModFiles) {
        $path = [IO.Path]::Combine($themeDir, $f)
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
    }
    $dir = [IO.Path]::Combine($themeDir, "Modules\FootGuide")
    if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir }
} catch {
    Write-Host "Couldn't remove FootGuide: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

Write-Host "FootGuide removed from $themeDir. Restart ITGmania."
Write-Host "(Your settings and footings, Save\FootGuide.txt and Save\FootGuide\ in ITGmania's data folder, were left alone.)"
