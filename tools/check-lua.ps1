# Syntax-check every add-on Lua file with LuaJIT (Lua 5.1 syntax, like WoW).
# Embedded libraries under libs\ are skipped; they come from upstream.
#
# Usage:  pwsh tools/check-lua.ps1 [paths...]   (default: every project in the repo)
# Exit 0 when everything parses, 1 when a file has a syntax error.
# Install LuaJIT once with:  winget install DEVCOM.LuaJIT
param([string[]]$Paths)
$root = Split-Path $PSScriptRoot -Parent
$luajit = (Get-Command luajit -ErrorAction SilentlyContinue).Source
if (-not $luajit) {
    $guess = Join-Path $env:LOCALAPPDATA "Programs\LuaJIT\bin\luajit.exe"
    if (Test-Path $guess) { $luajit = $guess }
}
if (-not $luajit) {
    Write-Host "LuaJIT isn't installed, so Lua files weren't checked. Install it with: winget install DEVCOM.LuaJIT"
    # On a build server an unchecked release must fail, not pass quietly.
    if ($env:CI) { exit 1 }
    exit 0
}
if (-not $Paths) { $Paths = @($root) }

$files = foreach ($p in $Paths) {
    Get-ChildItem -Path $p -Recurse -Filter *.lua -File |
        Where-Object { $_.FullName -notmatch '\\libs\\' -and $_.FullName -notmatch '\\\.git\\' }
}
$bad = 0
foreach ($f in $files) {
    # Parse only (loadfile compiles without running). The path goes in an
    # environment variable: a trailing argument would be run as a script.
    $env:CHECK_LUA_FILE = $f.FullName
    $out = & $luajit -e "local f, e = loadfile(os.getenv('CHECK_LUA_FILE')) if not f then io.stderr:write(e, '\n') os.exit(1) end" 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Host "syntax error: $out"; $bad++ }
}
if ($bad -gt 0) { Write-Host "$bad of $($files.Count) Lua files have syntax errors."; exit 1 }
Write-Host "$($files.Count) Lua files parse cleanly."
exit 0
