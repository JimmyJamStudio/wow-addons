# Forever Planner installer for WoW: Forever (Windows PowerShell 5.1+ compatible)
$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceDir = Join-Path $scriptDir "ForeverPlanner"

Write-Host ""
Write-Host "  =============================================" -ForegroundColor Cyan
Write-Host "      Forever Planner Installer (WoW: Forever)" -ForegroundColor Cyan
Write-Host "  =============================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path (Join-Path $sourceDir "ForeverPlanner.toc"))) {
    Write-Host "  ERROR: Could not find the 'ForeverPlanner' folder next to this installer." -ForegroundColor Red
    Write-Host "  Make sure you EXTRACTED the whole zip file first (don't run from inside the zip)." -ForegroundColor Yellow
    Write-Host ""
    Read-Host "  Press Enter to close"
    exit 1
}

# Read version from TOC
$version = "0.1.0"
$tocLine = Get-Content (Join-Path $sourceDir "ForeverPlanner.toc") | Where-Object { $_ -match "^##\s*Version:\s*(.+)$" } | Select-Object -First 1
if ($tocLine -match "^##\s*Version:\s*(.+)$") { $version = $Matches[1].Trim() }
Write-Host "  Addon version: $version" -ForegroundColor Gray
Write-Host ""

# Resolve a user-supplied or detected folder down to the _forever_\Interface\AddOns path
function Resolve-AddOnsDir($path) {
    if (-not $path) { return $null }
    $p = $path.Trim().Trim('"').TrimEnd('\')
    if (-not (Test-Path $p)) { return $null }

    # Direct AddOns folder
    if ((Split-Path -Leaf $p) -ieq "AddOns") { return $p }
    # Interface folder
    if ((Split-Path -Leaf $p) -ieq "Interface") {
        $a = Join-Path $p "AddOns"
        if (-not (Test-Path $a)) { New-Item -ItemType Directory -Path $a -Force | Out-Null }
        return $a
    }
    # _forever_ folder directly
    if ((Split-Path -Leaf $p) -ieq "_forever_") {
        $a = Join-Path $p "Interface\AddOns"
        if (-not (Test-Path $a)) { New-Item -ItemType Directory -Path $a -Force | Out-Null }
        return $a
    }
    # Parent "World of Warcraft" folder containing _forever_
    $foreverSub = Join-Path $p "_forever_"
    if (Test-Path $foreverSub) {
        $a = Join-Path $foreverSub "Interface\AddOns"
        if (-not (Test-Path $a)) { New-Item -ItemType Directory -Path $a -Force | Out-Null }
        return $a
    }
    return $null
}

function Find-ForeverAddOns {
    $candidates = New-Object System.Collections.Generic.List[string]

    # 1. Windows Registry (Battle.net / WoW install keys)
    $regPaths = @(
        "HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft",
        "HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft",
        "HKCU:\SOFTWARE\Blizzard Entertainment\World of Warcraft"
    )
    foreach ($rp in $regPaths) {
        if (Test-Path $rp) {
            try {
                $props = Get-ItemProperty -Path $rp -ErrorAction SilentlyContinue
                if ($props.InstallPath) {
                    $candidates.Add($props.InstallPath)
                    $parent = Split-Path -Parent ($props.InstallPath.TrimEnd('\'))
                    if ($parent) { $candidates.Add($parent) }
                }
            } catch {}
        }
    }

    # 2. Common install paths across all local fixed drives
    $drives = Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | Where-Object { $_.Root -match "^[A-Z]:\\$" }
    $relPaths = @(
        "Program Files (x86)\World of Warcraft",
        "Program Files\World of Warcraft",
        "World of Warcraft",
        "Games\World of Warcraft",
        "Warcraft\World of Warcraft",
        "Blizzard\World of Warcraft",
        "Battle.net\World of Warcraft"
    )
    foreach ($d in $drives) {
        foreach ($rel in $relPaths) {
            $candidates.Add((Join-Path $d.Root $rel))
        }
    }

    foreach ($c in $candidates) {
        $resolved = Resolve-AddOnsDir $c
        if ($resolved) { return $resolved }
    }
    return $null
}

function Pick-FolderDialog {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Select your 'World of Warcraft' or '_forever_' folder"
        $dlg.ShowNewFolderButton = $false
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.SelectedPath
        }
    } catch {}
    return $null
}

$addonsDir = Find-ForeverAddOns

if ($addonsDir) {
    Write-Host "  Found WoW: Forever AddOns folder:" -ForegroundColor Green
    Write-Host "    $addonsDir" -ForegroundColor White
    Write-Host ""
    $override = Read-Host "  Press ENTER to install here (or paste a different path)"
    if ($override -and $override.Trim() -ne "") {
        $custom = Resolve-AddOnsDir $override
        if (-not $custom) {
            Write-Host ""
            Write-Host "  Could not find a WoW: Forever folder at: $override" -ForegroundColor Red
            Write-Host "  Expected a 'World of Warcraft', '_forever_', or 'AddOns' folder." -ForegroundColor Yellow
            Read-Host "  Press Enter to close"
            exit 1
        }
        $addonsDir = $custom
    }
} else {
    Write-Host "  Could not auto-detect your WoW: Forever folder." -ForegroundColor Yellow
    Write-Host "  Opening folder picker -- select your 'World of Warcraft' or '_forever_' folder..." -ForegroundColor White
    Write-Host ""
    $picked = Pick-FolderDialog
    if (-not $picked) {
        $picked = Read-Host "  Paste the path to your 'World of Warcraft' or '_forever_' folder"
    }
    $addonsDir = Resolve-AddOnsDir $picked
    if (-not $addonsDir) {
        Write-Host ""
        Write-Host "  Could not find a WoW: Forever AddOns folder there." -ForegroundColor Red
        Write-Host "  Look for the folder containing '_forever_' (e.g. C:\Program Files (x86)\World of Warcraft)." -ForegroundColor Yellow
        Read-Host "  Press Enter to close"
        exit 1
    }
}

$destDir = Join-Path $addonsDir "ForeverPlanner"

Write-Host ""
Write-Host "  Installing ForeverPlanner to:" -ForegroundColor Cyan
Write-Host "    $destDir" -ForegroundColor White

# Remove previous copy cleanly (SavedVariables live in WTF\, so settings are kept!)
if (Test-Path $destDir) {
    $item = Get-Item $destDir -Force
    if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        Write-Host ""
        Write-Host "  NOTE: $destDir is a dev directory junction -- skipping overwrite so your dev repo isn't touched!" -ForegroundColor Yellow
        Read-Host "  Press Enter to close"
        exit 0
    }
    Remove-Item -Path $destDir -Recurse -Force
}

Copy-Item -Path $sourceDir -Destination $destDir -Recurse -Force

Write-Host ""
Write-Host "  =============================================" -ForegroundColor Green
Write-Host "   Installed Forever Planner v$version!" -ForegroundColor Green
Write-Host "  =============================================" -ForegroundColor Green
Write-Host ""

# Check optional companion add-ons
$optionals = @(
    @{ Name = "QuestieDB";   Hint = "unlocks quest-drop mob marks, item sources, pet food & inns" },
    @{ Name = "Auctionator"; Hint = "unlocks AH prices & one-click goal/writ AH searches" },
    @{ Name = "TomTom";      Hint = "unlocks on-screen arrows to writs & attunement steps" }
)
Write-Host "  Optional companion add-ons (not required):" -ForegroundColor Gray
foreach ($opt in $optionals) {
    if (Test-Path (Join-Path $addonsDir $opt.Name)) {
        Write-Host "    [OK] $($opt.Name) detected" -ForegroundColor Green
    } else {
        Write-Host "    [--] $($opt.Name) not installed ($($opt.Hint))" -ForegroundColor DarkGray
    }
}

Write-Host ""
Write-Host "  Next steps:" -ForegroundColor White
Write-Host "    1. Start WoW: Forever (if it's already open, quit and relaunch for first-time install)."
Write-Host "    2. Type /fp to open options, /fp craft for crafting, or /fp tweaks for visual tweaks."
Write-Host "    3. Press V in game so enemy nameplates are on for automatic quest-mob raid icons!"
Write-Host ""
Read-Host "  Press Enter to close"
