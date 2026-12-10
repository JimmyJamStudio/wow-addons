# EZGG installer & setup screen for WoW: Forever (Windows PowerShell 5.1+ compatible)
param(
    [switch]$Console
)
$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceDir = Join-Path $scriptDir "EZGG"

# Read version from TOC
$version = "0.1.0"
$tocPath = Join-Path $sourceDir "EZGG.toc"
if (Test-Path $tocPath) {
    $tocLine = Get-Content $tocPath | Where-Object { $_ -match "^##\s*Version:\s*(.+)$" } | Select-Object -First 1
    if ($tocLine -match "^##\s*Version:\s*(.+)$") { $version = $Matches[1].Trim() }
}

# Recommended optional companion addons (until we remove external dependencies)
$companions = @(
    @{
        Name   = "TomTom"
        Folder = "TomTom"
        Desc   = "On-screen directional arrows to dungeon quest givers, writs & attunements"
        Url    = "https://www.curseforge.com/wow/addons/tomtom"
        ExtraLabel = $null
        ExtraUrl   = $null
    },
    @{
        Name   = "QuestieDB (via Questie)"
        Folder = "QuestieDB"
        Desc   = "Quest-drop mob marks, item/vendor sources, pet food list & inn detection"
        Url    = "https://www.curseforge.com/wow/addons/questiedb"
        ExtraLabel = "Questie"
        ExtraUrl   = "https://www.curseforge.com/wow/addons/questie"
    },
    @{
        Name   = "Auctionator"
        Folder = "Auctionator"
        Desc   = "Live AH prices on craft goals & one-click goal/writ auction house searches"
        Url    = "https://www.curseforge.com/wow/addons/auctionator"
        ExtraLabel = $null
        ExtraUrl   = $null
    }
)

# Resolve a user-supplied or detected folder down to the _forever_\Interface\AddOns path
function Resolve-AddOnsDir($path) {
    if (-not $path) { return $null }
    $p = $path.Trim().Trim('"').TrimEnd('\')
    if (-not (Test-Path $p)) { return $null }

    if ((Split-Path -Leaf $p) -ieq "AddOns") { return $p }
    if ((Split-Path -Leaf $p) -ieq "Interface") {
        $a = Join-Path $p "AddOns"
        if (-not (Test-Path $a)) { New-Item -ItemType Directory -Path $a -Force | Out-Null }
        return $a
    }
    if ((Split-Path -Leaf $p) -ieq "_forever_") {
        $a = Join-Path $p "Interface\AddOns"
        if (-not (Test-Path $a)) { New-Item -ItemType Directory -Path $a -Force | Out-Null }
        return $a
    }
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

function Install-AddonTo($addonsDir) {
    if (-not (Test-Path $tocPath)) {
        return @{ Ok = $false; Message = "Missing 'EZGG' folder next to this installer. Make sure you extracted the whole zip first!" }
    }
    $resolved = Resolve-AddOnsDir $addonsDir
    if (-not $resolved) {
        return @{ Ok = $false; Message = "Could not find a WoW: Forever AddOns folder there. Pick your 'World of Warcraft' or '_forever_' folder." }
    }
    $destDir = Join-Path $resolved "EZGG"
    if (Test-Path $destDir) {
        $item = Get-Item $destDir -Force
        if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            return @{ Ok = $true; Dev = $true; Dest = $destDir; AddOnsDir = $resolved; Message = "Dev junction detected at $destDir -- skipped overwrite so your dev repo isn't touched!" }
        }
        Remove-Item -Path $destDir -Recurse -Force
    }
    Copy-Item -Path $sourceDir -Destination $destDir -Recurse -Force
    return @{ Ok = $true; Dev = $false; Dest = $destDir; AddOnsDir = $resolved; Message = "Installed EZGG v$version! Launch (or restart) WoW: Forever and type /ezgg." }
}

function Open-Url($url) {
    if ($url) { Start-Process $url }
}

# ---------------------------------------------------------------------------
# Modern Dark-Slate Windows Setup GUI (falls back to console if unavailable)
# ---------------------------------------------------------------------------
function Show-SetupGui {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    # Palette matching EZGG's in-game dark-slate + emerald UI
    $cBg       = [System.Drawing.Color]::FromArgb(19, 21, 26)
    $cCard     = [System.Drawing.Color]::FromArgb(27, 31, 39)
    $cInput    = [System.Drawing.Color]::FromArgb(15, 17, 22)
    $cBorder   = [System.Drawing.Color]::FromArgb(52, 58, 72)
    $cAccent   = [System.Drawing.Color]::FromArgb(51, 242, 158)
    $cAccentDk = [System.Drawing.Color]::FromArgb(30, 145, 98)
    $cText     = [System.Drawing.Color]::FromArgb(238, 241, 247)
    $cMuted    = [System.Drawing.Color]::FromArgb(148, 156, 172)
    $cWarn     = [System.Drawing.Color]::FromArgb(255, 208, 72)
    $cLink     = [System.Drawing.Color]::FromArgb(96, 176, 255)
    $cErr      = [System.Drawing.Color]::FromArgb(255, 98, 98)

    $fTitle  = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
    $fSub    = New-Object System.Drawing.Font("Segoe UI", 9.25)
    $fSec    = New-Object System.Drawing.Font("Segoe UI", 8.5, [System.Drawing.FontStyle]::Bold)
    $fBold   = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
    $fBody   = New-Object System.Drawing.Font("Segoe UI", 8.75)
    $fSmall  = New-Object System.Drawing.Font("Segoe UI", 8.25)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "EZGG Setup (WoW: Forever)"
    $form.ClientSize = New-Object System.Drawing.Size(620, 560)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.BackColor = $cBg
    $form.ForeColor = $cText

    # Top emerald accent strip
    $accentBar = New-Object System.Windows.Forms.Panel
    $accentBar.SetBounds(0, 0, 620, 3)
    $accentBar.BackColor = $cAccent
    $form.Controls.Add($accentBar)

    # Header
    $hdr = New-Object System.Windows.Forms.Panel
    $hdr.SetBounds(0, 3, 620, 64)
    $hdr.BackColor = $cCard
    $form.Controls.Add($hdr)

    $lblTitle = New-Object System.Windows.Forms.Label
    $lblTitle.Text = "EZGG  v$version"
    $lblTitle.Font = $fTitle
    $lblTitle.ForeColor = $cText
    $lblTitle.SetBounds(20, 10, 420, 28)
    $hdr.Controls.Add($lblTitle)

    $lblSub = New-Object System.Windows.Forms.Label
    $lblSub.Text = "WoW: Forever Setup  -  Restock, Crafting, Writs, Dungeon Quests & Quest Mob Marks"
    $lblSub.Font = $fSmall
    $lblSub.ForeColor = $cMuted
    $lblSub.SetBounds(21, 38, 560, 18)
    $hdr.Controls.Add($lblSub)

    # --- Step 1: Install folder ---
    $sec1 = New-Object System.Windows.Forms.Label
    $sec1.Text = "1. WOW: FOREVER ADDONS FOLDER"
    $sec1.Font = $fSec
    $sec1.ForeColor = $cAccent
    $sec1.SetBounds(20, 82, 350, 18)
    $form.Controls.Add($sec1)

    $detected = Find-ForeverAddOns

    $txtPath = New-Object System.Windows.Forms.TextBox
    $txtPath.SetBounds(20, 104, 480, 26)
    $txtPath.Font = $fBody
    $txtPath.BackColor = $cInput
    $txtPath.ForeColor = $cText
    $txtPath.BorderStyle = "FixedSingle"
    $txtPath.Text = if ($detected) { $detected } else { "" }
    $form.Controls.Add($txtPath)

    $btnBrowse = New-Object System.Windows.Forms.Button
    $btnBrowse.Text = "Browse..."
    $btnBrowse.Font = $fBody
    $btnBrowse.SetBounds(508, 103, 92, 26)
    $btnBrowse.FlatStyle = "Flat"
    $btnBrowse.FlatAppearance.BorderColor = $cBorder
    $btnBrowse.BackColor = $cCard
    $btnBrowse.ForeColor = $cText
    $form.Controls.Add($btnBrowse)

    $btnInstall = New-Object System.Windows.Forms.Button
    $btnInstall.Text = "Install EZGG"
    $btnInstall.Font = $fBold
    $btnInstall.SetBounds(20, 138, 210, 32)
    $btnInstall.FlatStyle = "Flat"
    $btnInstall.FlatAppearance.BorderColor = $cAccent
    $btnInstall.BackColor = $cAccentDk
    $btnInstall.ForeColor = [System.Drawing.Color]::White
    $form.Controls.Add($btnInstall)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Font = $fSmall
    $lblStatus.ForeColor = if ($detected) { $cMuted } else { $cWarn }
    $lblStatus.Text = if ($detected) { "Auto-detected your WoW: Forever folder. Click Install to copy the addon." } else { "Click Browse and pick your 'World of Warcraft' or '_forever_' folder." }
    $lblStatus.SetBounds(242, 138, 358, 34)
    $form.Controls.Add($lblStatus)

    # --- Step 2: Recommended Companion Add-ons ---
    $sec2 = New-Object System.Windows.Forms.Label
    $sec2.Text = "2. RECOMMENDED COMPANION ADD-ONS (OPTIONAL)"
    $sec2.Font = $fSec
    $sec2.ForeColor = $cAccent
    $sec2.SetBounds(20, 186, 420, 18)
    $form.Controls.Add($sec2)

    $lblCompHint = New-Object System.Windows.Forms.Label
    $lblCompHint.Text = "EZGG works standalone, but these free CurseForge addons unlock arrows, AH prices & quest-drop data:"
    $lblCompHint.Font = $fSmall
    $lblCompHint.ForeColor = $cMuted
    $lblCompHint.SetBounds(20, 204, 580, 18)
    $form.Controls.Add($lblCompHint)

    $compPanel = New-Object System.Windows.Forms.Panel
    $compPanel.SetBounds(20, 226, 580, 194)
    $compPanel.BackColor = $cCard
    $form.Controls.Add($compPanel)

    $compRows = @()
    $rowY = 10
    foreach ($c in $companions) {
        $badge = New-Object System.Windows.Forms.Label
        $badge.Font = $fSec
        $badge.SetBounds(12, $rowY + 2, 92, 18)
        $compPanel.Controls.Add($badge)

        $nameLbl = New-Object System.Windows.Forms.Label
        $nameLbl.Text = $c.Name
        $nameLbl.Font = $fBold
        $nameLbl.ForeColor = $cText
        $nameLbl.SetBounds(108, $rowY, 210, 20)
        $compPanel.Controls.Add($nameLbl)

        $link1 = New-Object System.Windows.Forms.LinkLabel
        $link1.Text = "Download on CurseForge"
        $link1.Font = $fSmall
        $link1.LinkColor = $cLink
        $link1.ActiveLinkColor = $cAccent
        $link1.VisitedLinkColor = $cLink
        $link1.LinkBehavior = "HoverUnderline"
        $link1.TextAlign = "MiddleRight"
        $link1.SetBounds(420, $rowY + 1, 148, 18)
        $link1.Tag = $c.Url
        $link1.Add_LinkClicked({ param($s, $e) Open-Url $s.Tag })
        $compPanel.Controls.Add($link1)

        if ($c.ExtraLabel -and $c.ExtraUrl) {
            $link2 = New-Object System.Windows.Forms.LinkLabel
            $link2.Text = "or $($c.ExtraLabel)"
            $link2.Font = $fSmall
            $link2.LinkColor = $cLink
            $link2.ActiveLinkColor = $cAccent
            $link2.VisitedLinkColor = $cLink
            $link2.LinkBehavior = "HoverUnderline"
            $link2.TextAlign = "MiddleRight"
            $link2.SetBounds(348, $rowY + 1, 68, 18)
            $link2.Tag = $c.ExtraUrl
            $link2.Add_LinkClicked({ param($s, $e) Open-Url $s.Tag })
            $compPanel.Controls.Add($link2)
        }

        $descLbl = New-Object System.Windows.Forms.Label
        $descLbl.Text = $c.Desc
        $descLbl.Font = $fSmall
        $descLbl.ForeColor = $cMuted
        $descLbl.SetBounds(108, $rowY + 20, 460, 18)
        $compPanel.Controls.Add($descLbl)

        $compRows += @{ Spec = $c; Badge = $badge }
        $rowY += 50
    }

    $lblCfTip = New-Object System.Windows.Forms.Label
    $lblCfTip.Text = "Tip: If you use the CurseForge app, set your game to WoW: Forever and search each name (Questie installs QuestieDB automatically)."
    $lblCfTip.Font = $fSmall
    $lblCfTip.ForeColor = $cMuted
    $lblCfTip.SetBounds(12, 160, 556, 28)
    $compPanel.Controls.Add($lblCfTip)

    $btnOpenMissing = New-Object System.Windows.Forms.Button
    $btnOpenMissing.Text = "Open missing links in browser"
    $btnOpenMissing.Font = $fSmall
    $btnOpenMissing.SetBounds(20, 428, 196, 26)
    $btnOpenMissing.FlatStyle = "Flat"
    $btnOpenMissing.FlatAppearance.BorderColor = $cBorder
    $btnOpenMissing.BackColor = $cCard
    $btnOpenMissing.ForeColor = $cText
    $form.Controls.Add($btnOpenMissing)

    $btnRefresh = New-Object System.Windows.Forms.Button
    $btnRefresh.Text = "Refresh status"
    $btnRefresh.Font = $fSmall
    $btnRefresh.SetBounds(224, 428, 110, 26)
    $btnRefresh.FlatStyle = "Flat"
    $btnRefresh.FlatAppearance.BorderColor = $cBorder
    $btnRefresh.BackColor = $cCard
    $btnRefresh.ForeColor = $cText
    $form.Controls.Add($btnRefresh)

    # --- Step 3: Quick Start ---
    $sec3 = New-Object System.Windows.Forms.Label
    $sec3.Text = "3. QUICK START IN GAME"
    $sec3.Font = $fSec
    $sec3.ForeColor = $cAccent
    $sec3.SetBounds(20, 466, 300, 18)
    $form.Controls.Add($sec3)

    $lblTips = New-Object System.Windows.Forms.Label
    $lblTips.Text = "/ezgg  options   |   /ezgg dungeons (or /ezgg mara)  dungeon quests   |   /ezgg craft  crafting & writs   |   /ezgg tweaks  visual tweaks" + [Environment]::NewLine + "Press V in game so enemy nameplates are on for automatic quest-mob raid icons!"
    $lblTips.Font = $fSmall
    $lblTips.ForeColor = $cMuted
    $lblTips.SetBounds(20, 486, 480, 36)
    $form.Controls.Add($lblTips)

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = "Close"
    $btnClose.Font = $fBody
    $btnClose.SetBounds(514, 514, 86, 28)
    $btnClose.FlatStyle = "Flat"
    $btnClose.FlatAppearance.BorderColor = $cBorder
    $btnClose.BackColor = $cCard
    $btnClose.ForeColor = $cText
    $btnClose.Add_Click({ $form.Close() })
    $form.Controls.Add($btnClose)

    $refreshCompanions = {
        $resolved = Resolve-AddOnsDir $txtPath.Text
        $missing = 0
        foreach ($r in $compRows) {
            $has = $false
            if ($resolved -and (Test-Path (Join-Path $resolved $r.Spec.Folder))) {
                $has = $true
            }
            if ($has) {
                $r.Badge.Text = "[Installed]"
                $r.Badge.ForeColor = $cAccent
            } else {
                $r.Badge.Text = "[Missing]"
                $r.Badge.ForeColor = $cWarn
                $missing++
            }
        }
        $btnOpenMissing.Enabled = ($missing -gt 0)
        $btnOpenMissing.Text = if ($missing -gt 0) { "Open $missing missing in browser" } else { "All companion addons installed!" }
    }

    $btnBrowse.Add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Select your 'World of Warcraft' or '_forever_' folder"
        $dlg.ShowNewFolderButton = $false
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $res = Resolve-AddOnsDir $dlg.SelectedPath
            if ($res) {
                $txtPath.Text = $res
                $lblStatus.ForeColor = $cMuted
                $lblStatus.Text = "Folder looks good! Click Install EZGG."
            } else {
                $txtPath.Text = $dlg.SelectedPath
                $lblStatus.ForeColor = $cErr
                $lblStatus.Text = "Couldn't find '_forever_' inside that folder. Pick 'World of Warcraft' or '_forever_'."
            }
            & $refreshCompanions
        }
    })

    $btnInstall.Add_Click({
        $res = Install-AddonTo $txtPath.Text
        if ($res.Ok) {
            if ($res.AddOnsDir) { $txtPath.Text = $res.AddOnsDir }
            $lblStatus.ForeColor = if ($res.Dev) { $cWarn } else { $cAccent }
            $lblStatus.Text = $res.Message
            $btnInstall.Text = "Reinstall / Update"
        } else {
            $lblStatus.ForeColor = $cErr
            $lblStatus.Text = $res.Message
        }
        & $refreshCompanions
    })

    $btnOpenMissing.Add_Click({
        $resolved = Resolve-AddOnsDir $txtPath.Text
        foreach ($r in $compRows) {
            $has = $resolved -and (Test-Path (Join-Path $resolved $r.Spec.Folder))
            if (-not $has) {
                # For QuestieDB, opening Questie is friendlier if they also want Questie; open the main URL
                Open-Url $r.Spec.Url
            }
        }
    })

    $btnRefresh.Add_Click({ & $refreshCompanions })
    $txtPath.Add_Leave({ & $refreshCompanions })

    & $refreshCompanions
    [void]$form.ShowDialog()
}

# ---------------------------------------------------------------------------
# Console Fallback (if -Console is passed or WinForms is unavailable)
# ---------------------------------------------------------------------------
function Run-ConsoleInstaller {
    Write-Host ""
    Write-Host "  =============================================" -ForegroundColor Cyan
    Write-Host "      EZGG Installer (WoW: Forever)" -ForegroundColor Cyan
    Write-Host "  =============================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Addon version: $version" -ForegroundColor Gray
    Write-Host ""

    $addonsDir = Find-ForeverAddOns
    if ($addonsDir) {
        Write-Host "  Found WoW: Forever AddOns folder: $addonsDir" -ForegroundColor Green
        $override = Read-Host "  Press ENTER to install here (or paste a different path)"
        if ($override -and $override.Trim() -ne "") { $addonsDir = $override }
    } else {
        $addonsDir = Read-Host "  Paste the path to your 'World of Warcraft' or '_forever_' folder"
    }

    $res = Install-AddonTo $addonsDir
    if (-not $res.Ok) {
        Write-Host "  ERROR: $($res.Message)" -ForegroundColor Red
        Read-Host "  Press Enter to close"
        exit 1
    }
    Write-Host "  $($res.Message)" -ForegroundColor Green
    Write-Host ""
    Write-Host "  Recommended companion add-ons (optional):" -ForegroundColor Cyan
    foreach ($c in $companions) {
        $has = Test-Path (Join-Path $res.AddOnsDir $c.Folder)
        if ($has) {
            Write-Host "    [OK] $($c.Name) detected" -ForegroundColor Green
        } else {
            Write-Host "    [--] $($c.Name) - $($c.Desc)" -ForegroundColor Yellow
            Write-Host "         $($c.Url)" -ForegroundColor Gray
        }
    }
    Write-Host ""
    Read-Host "  Press Enter to close"
}

if (-not $Console) {
    try {
        Show-SetupGui
        exit 0
    } catch {
        Write-Host "  (GUI unavailable, switching to console mode: $($_.Exception.Message))" -ForegroundColor DarkGray
    }
}
Run-ConsoleInstaller
