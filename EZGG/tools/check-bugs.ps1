# Inspect WoW: Forever's live !BugGrabber SavedVariables for any EZGG errors or taints.
# Usage: pwsh -NoProfile -File EZGG\tools\check-bugs.ps1 [-WowRoot "D:\Warcraft\World of Warcraft\_forever_"]
param(
    [string]$WowRoot = "D:\Warcraft\World of Warcraft\_forever_"
)

$ErrorActionPreference = "Stop"
$wtf = Join-Path $WowRoot "WTF\Account"
if (-not (Test-Path $wtf)) {
    Write-Host "WTF folder not found at $wtf (pass -WowRoot to point at your WoW folder)." -ForegroundColor Yellow
    exit 0
}

$files = Get-ChildItem -Path $wtf -Recurse -Filter "!BugGrabber.lua" -File -ErrorAction SilentlyContinue
if (-not $files) {
    Write-Host "No !BugGrabber.lua files found under $wtf." -ForegroundColor Yellow
    exit 0
}

$hits = @()
foreach ($f in $files) {
    $text = Get-Content -Path $f.FullName -Raw -ErrorAction SilentlyContinue
    if (-not $text) { continue }
    $blocks = [regex]::Matches($text, '\{\s*\["message"\]\s*=\s*"((?:[^"\\]|\\.)*)"[\s\S]*?\["time"\]\s*=\s*"([^"]*)"[\s\S]*?\["counter"\]\s*=\s*(\d+)')
    foreach ($m in $blocks) {
        $msg = $m.Groups[1].Value -replace '\\n', "`n" -replace '\\"', '"'
        if ($msg -match 'EZGG') {
            $hits += [PSCustomObject]@{
                File    = $f.FullName
                Time    = $m.Groups[2].Value
                Count   = [int]$m.Groups[3].Value
                Message = ($msg -split "`n" | Select-Object -First 4) -join "`n"
            }
        }
    }
}

if ($hits.Count -eq 0) {
    Write-Host "Clean! Zero EZGG errors or taints found in !BugGrabber." -ForegroundColor Green
    exit 0
}

Write-Host ("Found {0} EZGG error/taint entry(ies) in !BugGrabber:" -f $hits.Count) -ForegroundColor Red
foreach ($h in ($hits | Sort-Object Time -Descending)) {
    Write-Host ("  [{0}] x{1}" -f $h.Time, $h.Count) -ForegroundColor Yellow
    foreach ($line in ($h.Message -split "`n")) {
        Write-Host ("    {0}" -f $line)
    }
}
exit 1
