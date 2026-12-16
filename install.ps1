# Installs FootGuide into Simply Love for ITGmania.
# Easiest: double-click "Install FootGuide.bat". Or, in PowerShell:
#   powershell -ExecutionPolicy Bypass -File install.ps1
#   powershell -ExecutionPolicy Bypass -File install.ps1 -ITGmania "D:\Games\ITGmania"
# See INSTALL.md for details and for manual installation.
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
    # 1. Copy the mod's files (new files only; nothing of Simply Love's is replaced).
    foreach ($f in $ModFiles) {
        $dest = [IO.Path]::Combine($themeDir, $f)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        Copy-Item -LiteralPath ([IO.Path]::Combine($PSScriptRoot, "mod", $f)) -Destination $dest -Force
    }

    # 2. Small edits to metrics.ini and Languages\en.ini: back up the originals,
    #    clear out any edits from an older FootGuide, then apply.
    Backup-ThemeFiles $themeDir
    Remove-FootGuideEdits $themeDir
    $skipped = Add-FootGuideEdits $themeDir
} catch {
    Write-Host "Couldn't install FootGuide: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

if ($skipped) {
    Write-Host "FootGuide's files were copied to $themeDir, but $skipped edit(s) couldn't be made (see the warnings above)." -ForegroundColor Yellow
    Write-Host "Make them by hand: see 'Install by hand' in INSTALL.md."
    exit 1
}
Write-Host "FootGuide installed into $themeDir" -ForegroundColor Green
Write-Host "Restart ITGmania, then set 'Foot Guide' on the Player Options screen."
