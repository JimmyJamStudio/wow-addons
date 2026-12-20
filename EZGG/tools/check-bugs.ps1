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
    # SavedVariables writes one field per line. Match within each error so a
    # missing counter can't borrow the next record's count or timestamp.
    foreach ($block in ($text -split '(?m)^[ \t]*\},?[ \t]*\r?$')) {
        if ($block -notmatch '(?m)^[ \t]*\["message"\]\s*=\s*"((?:[^"\\]|\\.)*)"') { continue }
        $msg = $Matches[1] -replace '\\n', "`n" -replace '\\"', '"'
        if ($msg -match 'EZGG') {
            $stamp = 'unknown'
            $count = 1
            if ($block -match '(?m)^[ \t]*\["time"\]\s*=\s*"?([^",\r\n]+)') {
                $stamp = $Matches[1].Trim()
                if ($stamp -match '^\d{1,11}$') {
                    $stamp = [DateTimeOffset]::FromUnixTimeSeconds([long]$stamp).ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss')
                }
            }
            if ($block -match '(?m)^[ \t]*\["counter"\]\s*=\s*(\d+)') { $count = [int]$Matches[1] }
            $hits += [PSCustomObject]@{
                File    = $f.FullName
                Time    = $stamp
                Count   = $count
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
