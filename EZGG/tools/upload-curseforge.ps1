# Upload EZGG-<version>.zip to CurseForge via the official CurseForge Upload API.
#
# Reads Version and Interface(s) directly from EZGG/addon/EZGG/EZGG.toc and extracts
# the matching release notes section from EZGG/CHANGELOG.md.
#
# Usage (local or GitHub Actions):
#   $env:CF_API_TOKEN  = "<your CurseForge API token>"
#   $env:CF_PROJECT_ID = "<your CurseForge project ID>"
#   pwsh -NoProfile -File EZGG\tools\upload-curseforge.ps1 [-ReleaseType release|beta|alpha] [-DryRun]
param(
    [ValidateSet("release", "beta", "alpha")]
    [string]$ReleaseType = "release",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$toolsDir   = $PSScriptRoot
$projectDir = Split-Path -Parent $toolsDir
$tocFile    = Join-Path $projectDir "addon\EZGG\EZGG.toc"
$changelog  = Join-Path $projectDir "CHANGELOG.md"
$distDir    = Join-Path $projectDir "dist"

# 1. Parse Version & Interface list from EZGG.toc
$tocLines = Get-Content $tocFile
$version = $null
$interfaces = @()
foreach ($line in $tocLines) {
    if ($line -match "^##\s*Version:\s*(.+)$") {
        $version = $Matches[1].Trim()
    } elseif ($line -match "^##\s*Interface:\s*(.+)$") {
        $interfaces = $Matches[1].Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ -match "^\d{5,6}$" }
    }
}
if (-not $version) { throw "Could not find '## Version:' in $tocFile" }
if ($interfaces.Count -eq 0) { throw "Could not find '## Interface:' in $tocFile" }

$zipPath = Join-Path $distDir "EZGG-$version.zip"
if (-not (Test-Path $zipPath)) {
    throw "Release zip not found: $zipPath (run EZGG\tools\package.ps1 first)"
}

# Convert 5- or 6-digit WoW Interface numbers (e.g. 16001 -> 1.60.1, 120107 -> 12.1.7)
function Convert-InterfaceToVersion([string]$num) {
    $n = [int]$num
    $major = [math]::Floor($n / 10000)
    $minor = [math]::Floor(($n % 10000) / 100)
    $patch = $n % 100
    return "$major.$minor.$patch"
}
$targetVersions = @($interfaces | ForEach-Object { Convert-InterfaceToVersion $_ })

# 2. Extract matching version section from CHANGELOG.md
$notes = "EZGG v$version"
if (Test-Path $changelog) {
    $raw = Get-Content $changelog -Raw
    $escapedVer = [regex]::Escape($version)
    $pattern = "(?ms)^##\s*\[$escapedVer\][^\r\n]*\r?\n(.*?)(?=^##\s*\[|\z)"
    if ($raw -match $pattern) {
        $notes = "## EZGG v$version`n`n" + $Matches[1].Trim()
    }
}

$token = $env:CF_API_TOKEN
$projectId = $env:CF_PROJECT_ID

Write-Host "Prepared CurseForge upload:" -ForegroundColor Cyan
Write-Host "  File:          $zipPath"
Write-Host "  Display Name:  EZGG-$version"
Write-Host "  Release Type:  $ReleaseType"
Write-Host "  Game Versions: $($targetVersions -join ', ')"
Write-Host "  Changelog:     $($notes.Length) chars"

if ($DryRun) {
    Write-Host "`n[DryRun] Skipping CurseForge HTTP upload." -ForegroundColor Yellow
    Write-Host $notes
    exit 0
}

if (-not $token -or -not $projectId) {
    throw "Set CF_API_TOKEN and CF_PROJECT_ID environment variables before uploading to CurseForge."
}

$headers = @{ "X-Api-Token" = $token }

# 3. Resolve CurseForge gameVersion IDs from official endpoint
Write-Host "Resolving CurseForge game version IDs..." -ForegroundColor Cyan
$cfVersions = Invoke-RestMethod -Uri "https://wow.curseforge.com/api/game/versions" -Headers $headers -Method Get
$matchedIds = @()
foreach ($tv in $targetVersions) {
    $hits = @($cfVersions | Where-Object { $_.name -eq $tv })
    if ($hits.Count -eq 0) {
        throw "CurseForge did not return a game version matching '$tv'"
    }
    foreach ($h in $hits) {
        if ($matchedIds -notcontains $h.id) { $matchedIds += [int]$h.id }
    }
}
Write-Host "  Resolved IDs:  $($matchedIds -join ', ')" -ForegroundColor Green

# 4. Upload zip + JSON metadata via multipart/form-data
$metaObj = [ordered]@{
    changelog     = $notes
    changelogType = "markdown"
    displayName   = "EZGG-$version"
    gameVersions  = $matchedIds
    releaseType   = $ReleaseType
}
$metaJson = $metaObj | ConvertTo-Json -Depth 5 -Compress

$uploadUrl = "https://wow.curseforge.com/api/projects/$projectId/upload-file"
Write-Host "Uploading EZGG-$version.zip to CurseForge project $projectId..." -ForegroundColor Cyan

$form = @{
    metadata = $metaJson
    file     = Get-Item -Path $zipPath
}
$resp = Invoke-RestMethod -Uri $uploadUrl -Headers $headers -Method Post -Form $form
Write-Host "SUCCESS! CurseForge file ID: $($resp.id)" -ForegroundColor Green
