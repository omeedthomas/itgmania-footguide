# Shared by install.ps1 / uninstall.ps1.

# Files FootGuide adds to the Simply Love folder (paths relative to mod/ and to the theme).
$ModFiles = @(
    "Modules\FootGuide.lua",
    "Modules\FootGuide\Solver.lua",
    "Modules\FootGuide\Trainer.lua",
    "Modules\FootGuide\Recorder.lua",
    "Scripts\FootGuide-Settings.lua"
)

# The edits FootGuide makes to Simply Love's own files.
#   metrics.ini      - the "Foot Guide" row on Player Options, and the trainer screen
#   Languages/en.ini - the row's title and help text
# Each edit inserts $Add directly after the (unique) text $Find. Remove-FootGuideEdits
# takes out these edits *and* those made by older FootGuide versions, so installing
# over an old version, re-installing, and uninstalling are all exact.

$nl = "`n"   # replaced with the file's own line ending
$ThemeEdits = @(
    # Row on the first Player Options page, just before "what's next".
    @{ File = "metrics.ini"; Find = 'MusicRate,Stepchart'; Add = ',FootGuide' },
    @{ File = "metrics.ini"; Find = "LineStepchart=""lua,CustomOptionRow('Stepchart')"""; Add = "${nl}LineFootGuide=""lua,FootGuideSettings.OptionRow()""" },
    # The step-by-step trainer screen (its actors live in Modules/FootGuide/Trainer.lua).
    @{ File = "metrics.ini"; Find = 'EditMode="EditMode_Practice"'; Add = (@(
        "", "",
        "# --- FootGuide trainer (added by FootGuide install.ps1) ---",
        "[ScreenFootGuideTrainer]",
        'Fallback="ScreenWithMenuElements"',
        'PrevScreen="ScreenPlayerOptions"',
        'NextScreen="ScreenPlayerOptions"',
        "HeaderOnCommand=visible,false",
        "FooterOnCommand=visible,false",
        "ShowCreditDisplay=false",
        "TimerSeconds=-1",
        "# --- end FootGuide trainer ---") -join $nl) },
    # Row title and the help text shown at the bottom of Player Options.
    @{ File = "Languages\en.ini"; Find = "${nl}Stepchart=Stepchart"; Add = "${nl}FootGuide=Foot Guide" },
    @{ File = "Languages\en.ini"; Find = "${nl}Stepchart=Choose the stepchart you wish to play."; Add = "${nl}FootGuide=On Notes: L/R on every arrow. Tricky Only: just around crossovers, footswitches and brackets. Side Panel: pad diagram beside the notes. Trainer: practise the hard parts with the music pausing until you step, instead of playing." }
)

# Patterns that find every FootGuide edit, current or older.
$RemovePatterns = @(
    @{ File = "metrics.ini"; Pattern = 'MusicRate,Stepchart,FootGuide'; Replace = 'MusicRate,Stepchart' },
    @{ File = "metrics.ini"; Pattern = '\r?\nLineFootGuide=[^\r\n]*'; Replace = '' },
    @{ File = "metrics.ini"; Pattern = '(\r?\n){2}# --- FootGuide trainer[\s\S]*?# --- end FootGuide trainer ---'; Replace = '' },
    @{ File = "Languages\en.ini"; Pattern = '\r?\nFootGuide=[^\r\n]*'; Replace = '' }
)

function Test-ThemeDir([string]$Dir) {
    foreach ($name in @("metrics.ini", "Languages\en.ini", "Modules")) {
        if (-not (Test-Path -LiteralPath ([IO.Path]::Combine($Dir, $name)))) { return $false }
    }
    return $true
}

# Returns the theme folder, or nothing (after saying why) if it can't be found.
# Without -ITGmania, looks where ITGmania's installer says it is and in the usual
# places, and asks if that finds none, or more than one.
function Find-ThemeDir([string]$ITGmania, [string]$Theme) {
    if ($ITGmania) {
        $dir = [IO.Path]::Combine([IO.Path]::GetFullPath($ITGmania), "Themes", $Theme)
        if (Test-ThemeDir $dir) { return $dir }
        Write-Host "Couldn't find Simply Love at $dir" -ForegroundColor Red
        Write-Host "Pass -ITGmania <the folder that contains Themes>, and -Theme if your Simply Love folder has another name."
        return
    }

    $places = @()
    foreach ($key in @("HKLM:\SOFTWARE\WOW6432Node\ITGmania Developers\ITGmania", "HKLM:\SOFTWARE\ITGmania Developers\ITGmania")) {
        if (Test-Path $key) { $places += (Get-Item $key).GetValue("") }
    }
    $places += "C:\Games\ITGmania"
    if ($env:APPDATA) { $places += [IO.Path]::Combine($env:APPDATA, "ITGmania") }
    $found = @($places | Where-Object { $_ } | ForEach-Object { [IO.Path]::Combine($_, "Themes", $Theme) } |
        Where-Object { Test-ThemeDir $_ } | Sort-Object -Unique)
    if ($found.Count -eq 1) { return $found[0] }

    if ($found.Count -gt 1) {
        Write-Host "Found more than one Simply Love:"
        $found | ForEach-Object { Write-Host "  $_" }
    } else {
        Write-Host "Couldn't find ITGmania automatically."
    }
    $answer = "$(Read-Host 'Type or paste your ITGmania folder (the one that contains Themes)')".Trim().Trim('"')
    if ($answer) { return Find-ThemeDir $answer $Theme }
    Write-Host "No folder given, so nothing was changed." -ForegroundColor Red
}

# Saves *.footguide-backup copies of the files FootGuide edits. A file without
# FootGuide's edits is an original (perhaps a newer one, after a theme update).
function Backup-ThemeFiles([string]$ThemeDir) {
    foreach ($name in @("metrics.ini", "Languages\en.ini")) {
        $path = [IO.Path]::Combine($ThemeDir, $name)
        $edited = [IO.File]::ReadAllText($path).Contains("FootGuide")
        if (-not $edited -or -not (Test-Path -LiteralPath "$path.footguide-backup")) {
            Copy-Item -LiteralPath $path -Destination "$path.footguide-backup" -Force
        }
    }
}

function Read-ThemeFile([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $text = [IO.File]::ReadAllText($Path)
    return @{ Text = $text; Bom = $hasBom; NL = $(if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }) }
}

function Write-ThemeFile([string]$Path, $File) {
    [IO.File]::WriteAllText($Path, $File.Text, (New-Object Text.UTF8Encoding($File.Bom)))
}

function Remove-FootGuideEdits([string]$ThemeDir) {
    foreach ($name in ($RemovePatterns | ForEach-Object { $_.File } | Select-Object -Unique)) {
        $path = [IO.Path]::Combine($ThemeDir, $name)
        $file = Read-ThemeFile $path
        $before = $file.Text
        foreach ($p in ($RemovePatterns | Where-Object { $_.File -eq $name })) {
            $file.Text = [regex]::Replace($file.Text, $p.Pattern, $p.Replace)
        }
        if ($file.Text -ne $before) { Write-ThemeFile $path $file }
    }
}

# Returns how many edits had to be skipped.
function Add-FootGuideEdits([string]$ThemeDir) {
    $skipped = 0
    foreach ($edit in $ThemeEdits) {
        $path = [IO.Path]::Combine($ThemeDir, $edit.File)
        $file = Read-ThemeFile $path
        $find = $edit.Find.Replace("`n", $file.NL)
        $add = $edit.Add.Replace("`n", $file.NL)
        $count = ([regex]::Matches($file.Text, [regex]::Escape($find))).Count
        if ($count -ne 1) {
            Write-Warning "Skipped an edit to $($edit.File) (expected 1 match for '$($edit.Find.Trim())', found $count). Foot Guide may not appear in Player Options."
            $skipped++
            continue
        }
        $file.Text = $file.Text.Replace($find, $find + $add)
        Write-ThemeFile $path $file
    }
    return $skipped
}
