# EZGG data uploader for testers.
#
# After WoW: Forever closes, sends the parts of EZGG's saved data that help
# build EZGG's quest, NPC, drop, vendor, price and raid data. Never sends
# character names, gold, bags or settings. The owner's code also backs up
# the full EZGG files.
#
#   EZGG-Uploader.ps1 -Setup        install: asks for your upload code, adds a background task
#   EZGG-Uploader.ps1               upload anything new now (what the task runs)
#   EZGG-Uploader.ps1 -Preview      write what would be sent to a folder, send nothing
#   EZGG-Uploader.ps1 -Status       show settings and the last uploads
#   EZGG-Uploader.ps1 -Uninstall    remove the task and settings
#
# Runs on Windows PowerShell 5.1 and PowerShell 7.
[CmdletBinding()]
param(
    [switch]$Setup,
    [switch]$Preview,
    [switch]$Status,
    [switch]$Uninstall,
    [string]$Code,
    [string]$Endpoint,
    [string]$WowDir,
    [ValidateSet("ask", "yes", "no")] [string]$Logs = "ask",
    [switch]$NoTask
)
$ErrorActionPreference = "Stop"

$DefaultEndpoint = "https://ezgg-data.immy-am-tudio.workers.dev"
$Home_      = if ($env:EZGG_UPLOADER_HOME) { $env:EZGG_UPLOADER_HOME } else { Join-Path $env:LOCALAPPDATA "EZGG-Uploader" }
$ConfigFile = Join-Path $Home_ "config.json"
$StateFile  = Join-Path $Home_ "state.json"
$LogFile    = Join-Path $Home_ "uploader.log"
$TaskName   = "EZGG Data Uploader"
$WowProcesses = @("Wow", "WowClassic", "WowT", "WowB")

# Parts of each saved table that testers send. "*" means everything, "!key" leaves a key out.
$TesterParts = @{
    EZGGCollectedDB = @("*", "!pins")                    # not "pins": your own notes
    EZGGMarketDB    = @("realms", "vendor", "version")   # not "shop" / "watch": your lists
    EZGGAccountDB   = @("talents", "items")              # talent trees and item text, no names
    EZGGCharDB      = @("gear")                          # sent under an anonymous id
}

# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------
function Write-Log([string]$msg) {
    $line = "{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $msg
    Write-Host $line
    if (-not (Test-Path $Home_)) { New-Item -ItemType Directory -Force $Home_ | Out-Null }
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

function Read-JsonFile($path) {
    if (-not (Test-Path $path)) { return $null }
    return [IO.File]::ReadAllText($path) | ConvertFrom-Json
}

function Save-JsonFile($path, $obj) {
    if (-not (Test-Path $Home_)) { New-Item -ItemType Directory -Force $Home_ | Out-Null }
    [IO.File]::WriteAllText($path, ($obj | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
}

function Get-Sha256Hex([byte[]]$bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString("x2") }) -join "") }
    finally { $sha.Dispose() }
}

function Get-FileSha256Hex([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($path)
    try { return (($sha.ComputeHash($fs) | ForEach-Object { $_.ToString("x2") }) -join "") }
    finally { $fs.Dispose(); $sha.Dispose() }
}

function Get-AnonId([string]$salt, [string]$text) {
    return (Get-Sha256Hex ([Text.Encoding]::UTF8.GetBytes($salt + "|" + $text))).Substring(0, 16)
}

function Compress-Bytes([byte[]]$bytes) {
    $out = New-Object IO.MemoryStream
    $gz = New-Object IO.Compression.GZipStream($out, [IO.Compression.CompressionLevel]::Optimal)
    $gz.Write($bytes, 0, $bytes.Length)
    $gz.Dispose()
    return $out.ToArray()
}

function Compress-File([string]$src, [string]$dst) {
    $in = [IO.File]::OpenRead($src)
    $out = [IO.File]::Create($dst)
    $gz = New-Object IO.Compression.GZipStream($out, [IO.Compression.CompressionLevel]::Optimal)
    try { $in.CopyTo($gz) } finally { $gz.Dispose(); $out.Dispose(); $in.Dispose() }
}

# ---------------------------------------------------------------------------
# SavedVariables reading
#
# WoW writes "Name = { ... }" blocks with nested ["key"] = value entries, one
# per line and (on Forever) without indentation, so entries are found by
# tracking brace depth while skipping over strings.
# ---------------------------------------------------------------------------
$TokenRx = New-Object Text.RegularExpressions.Regex('"(?:[^"\\]|\\[\s\S])*"|[{}\n]', [Text.RegularExpressions.RegexOptions]::Compiled)

# Returns an ordered map: top-level name -> @{ Body = text inside the outer braces; Entries = depth-1 entry texts }
function Split-SavedVariables([string]$text) {
    $result = [ordered]@{}
    $depth = 0
    $stmtStart = 0
    $entryStart = -1
    $entries = $null
    $bodyStart = -1
    foreach ($m in $TokenRx.Matches($text)) {
        $v = $m.Value
        if ($v -eq "`n") {
            if ($depth -eq 0) { $stmtStart = $m.Index + 1 }
            elseif ($depth -eq 1) {
                if ($entryStart -ge 0) {
                    $e = $text.Substring($entryStart, $m.Index - $entryStart).TrimEnd("`r")
                    if ($e.Trim()) { $entries.Add($e) }
                }
                $entryStart = $m.Index + 1
            }
        } elseif ($v -eq "{") {
            if ($depth -eq 0) {
                $entries = New-Object Collections.Generic.List[string]
                $bodyStart = $m.Index + 1
                $entryStart = -1
            }
            $depth++
        } elseif ($v -eq "}") {
            $depth--
            if ($depth -eq 0) {
                if ($entryStart -ge 0 -and $m.Index -gt $entryStart) {
                    $e = $text.Substring($entryStart, $m.Index - $entryStart).TrimEnd("`r")
                    if ($e.Trim()) { $entries.Add($e) }
                }
                $head = $text.Substring($stmtStart, $bodyStart - 1 - $stmtStart)
                if ($head -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*$') {
                    $result[$Matches[1]] = @{ Body = $text.Substring($bodyStart, $m.Index - $bodyStart); Entries = $entries }
                }
                $entryStart = -1
            }
        }
    }
    return $result
}

# Crafted items say "<Made by Someone>" in their tooltip: drop those lines, so no player's name is sent.
$NameLineRx = New-Object Text.RegularExpressions.Regex('(?m)^[ \t]*(?:\[\d+\] = )?"(?:\|c[0-9A-Fa-f]{8}|\|cn[^:"]*:)?\s*<[^"\r\n]*>\s*(?:\|r)?",?[^\r\n]*\r?\n')
function Remove-NameLines([string]$text) { return $NameLineRx.Replace($text, "") }

function Get-EntryKey([string]$entry) {
    if ($entry -match '^\s*\["((?:[^"\\]|\\.)*)"\]\s*=') { return $Matches[1] }
    if ($entry -match '^\s*\[(-?\d+)\]\s*=') { return $Matches[1] }
    return $null
}

# Rebuilds "Name = { ... }" keeping only the listed keys ("*" keeps everything, "!key" drops one).
function Select-SavedTable($split, [string]$name, $keys) {
    if (-not $split.Contains($name)) { return $null }
    $t = $split[$name]
    $all = $keys -contains "*"
    if ($all -and $keys.Count -eq 1) { return "$name = {" + $t.Body + "}`r`n" }
    $kept = @($t.Entries | Where-Object {
        $k = Get-EntryKey $_
        if ($all) { -not ($keys -contains "!$k") } else { $keys -contains $k }
    })
    if ($kept.Count -eq 0) { return $null }
    return "$name = {`r`n" + ($kept -join "`r`n") + "`r`n}`r`n"
}

# ---------------------------------------------------------------------------
# Finding WoW: Forever
# ---------------------------------------------------------------------------
function Find-ForeverDir {
    $candidates = New-Object Collections.Generic.List[string]
    foreach ($key in @("HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft",
                       "HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft")) {
        try {
            $p = (Get-ItemProperty -Path $key -ErrorAction Stop).InstallPath
            if ($p) { $candidates.Add((Join-Path (Split-Path -Parent $p.TrimEnd('\')) "_forever_")) }
        } catch {}
    }
    foreach ($drive in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        foreach ($rel in @("World of Warcraft", "Battle.net\World of Warcraft", "Games\World of Warcraft",
                           "Program Files (x86)\World of Warcraft", "Program Files\World of Warcraft",
                           "Warcraft\World of Warcraft")) {
            $candidates.Add((Join-Path (Join-Path $drive.Root $rel) "_forever_"))
        }
    }
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "WTF\Account")) { return (Resolve-Path $c).Path }
    }
    return $null
}

function Get-AddonVersion([string]$forever) {
    $toc = Join-Path $forever "Interface\AddOns\EZGG\EZGG.toc"
    if (-not (Test-Path $toc)) { return "" }
    $line = Select-String -Path $toc -Pattern '^## Version:\s*(.+)$' | Select-Object -First 1
    if ($line) { return $line.Matches[0].Groups[1].Value.Trim() }
    return ""
}

# ---------------------------------------------------------------------------
# Building the list of things to send
# ---------------------------------------------------------------------------
# Each item: Kind, Source, Label, and either Bytes (in memory) or Path (a file sent as is)
function Get-Payloads($cfg) {
    $forever = $cfg.wowDir
    $isOwner = $cfg.role -eq "owner"
    $items = New-Object Collections.Generic.List[object]
    $utf8 = New-Object Text.UTF8Encoding $false
    $accountRoot = Join-Path $forever "WTF\Account"

    foreach ($acct in (Get-ChildItem -Path $accountRoot -Directory -ErrorAction SilentlyContinue)) {
        $acctId = Get-AnonId $cfg.salt $acct.Name

        $accFile = Join-Path $acct.FullName "SavedVariables\EZGG.lua"
        if (Test-Path $accFile) {
            $text = [IO.File]::ReadAllText($accFile, [Text.Encoding]::UTF8)
            $split = Split-SavedVariables $text
            $world = Select-SavedTable $split "EZGGCollectedDB" $TesterParts.EZGGCollectedDB
            if ($world) { $items.Add(@{ Kind = "world"; Source = $acctId; Label = "world data"; Bytes = $utf8.GetBytes($world) }) }
            $market = Select-SavedTable $split "EZGGMarketDB" $TesterParts.EZGGMarketDB
            if ($market) { $items.Add(@{ Kind = "market"; Source = $acctId; Label = "AH and vendor prices"; Bytes = $utf8.GetBytes($market) }) }
            $account = Select-SavedTable $split "EZGGAccountDB" $TesterParts.EZGGAccountDB
            if ($account) { $account = Remove-NameLines $account }
            if ($account) { $items.Add(@{ Kind = "account"; Source = $acctId; Label = "talent trees and item text"; Bytes = $utf8.GetBytes($account) }) }
            if ($isOwner) { $items.Add(@{ Kind = "full-account"; Source = $acct.Name; Label = "full account file (backup)"; Path = $accFile }) }
        }

        foreach ($charFile in (Get-ChildItem -Path $acct.FullName -Recurse -Filter "EZGG.lua" -File -ErrorAction SilentlyContinue)) {
            if ($charFile.FullName -eq $accFile) { continue }
            $charDir = $charFile.Directory.Parent        # ...\<realm>\<character>
            $realmDir = $charDir.Parent
            $charKey = "$($acct.Name)/$($realmDir.Name)/$($charDir.Name)"
            $text = [IO.File]::ReadAllText($charFile.FullName, [Text.Encoding]::UTF8)
            $gear = Select-SavedTable (Split-SavedVariables $text) "EZGGCharDB" $TesterParts.EZGGCharDB
            if ($gear) { $items.Add(@{ Kind = "gear"; Source = (Get-AnonId $cfg.salt $charKey); Label = "gear snapshot"; Bytes = $utf8.GetBytes($gear) }) }
            if ($isOwner) { $items.Add(@{ Kind = "full-char"; Source = "$($realmDir.Name)_$($charDir.Name)"; Label = "full character file (backup)"; Path = $charFile.FullName }) }
        }
    }

    if ($cfg.logs) {
        $since = [datetime]::Parse($cfg.logsSince, [Globalization.CultureInfo]::InvariantCulture)
        $logDir = Join-Path $forever "Logs"
        foreach ($log in (Get-ChildItem -Path $logDir -Filter "WoWCombatLog*.txt" -File -ErrorAction SilentlyContinue)) {
            if ($log.LastWriteTime -lt $since) { continue }
            if ($log.LastWriteTime -gt (Get-Date).AddMinutes(-5)) { continue }  # still being written
            $items.Add(@{ Kind = "combatlog"; Source = $log.Name; Label = "combat log"; Path = $log.FullName })
        }
    }
    return $items
}

# ---------------------------------------------------------------------------
# Sending
# ---------------------------------------------------------------------------
function Invoke-Api($cfg, [string]$method, [string]$path, $headers, [string]$inFile) {
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
    $h = @{ Authorization = "Bearer $($cfg.code)" }
    if ($headers) { foreach ($k in $headers.Keys) { $h[$k] = $headers[$k] } }
    $args_ = @{ Uri = ($cfg.endpoint.TrimEnd('/') + $path); Method = $method; Headers = $h; UseBasicParsing = $true; TimeoutSec = 600 }
    if ($inFile) { $args_.InFile = $inFile; $args_.ContentType = "application/gzip" }
    try {
        $r = Invoke-WebRequest @args_
        return @{ Status = [int]$r.StatusCode; Body = ($r.Content | ConvertFrom-Json) }
    } catch {
        $resp = $_.Exception.Response
        if ($resp) {
            $msg = $_.ErrorDetails.Message
            if (-not $msg) {
                try { $msg = (New-Object IO.StreamReader($resp.GetResponseStream())).ReadToEnd() } catch { $msg = "" }
            }
            $body = $null
            try { $body = $msg | ConvertFrom-Json } catch {}
            return @{ Status = [int]$resp.StatusCode; Body = $body; Error = $msg }
        }
        return @{ Status = 0; Error = $_.Exception.Message }
    }
}

function Send-Payload($cfg, $item, [string]$addonVersion, [string]$sha, [long]$rawBytes) {
    $tmp = Join-Path $Home_ ("upload-" + [guid]::NewGuid().ToString("N") + ".gz")
    try {
        if ($item.Path) { Compress-File $item.Path $tmp }
        else { [IO.File]::WriteAllBytes($tmp, (Compress-Bytes $item.Bytes)) }
        $gzSize = (Get-Item $tmp).Length
        if ($gzSize -gt 95MB) { return @{ Status = 413; Error = "too large even compressed ($([math]::Round($gzSize / 1MB)) MB)" } }
        $q = "/v1/upload?kind=" + [uri]::EscapeDataString($item.Kind) + "&source=" + [uri]::EscapeDataString($item.Source)
        $headers = @{ "X-EZGG-Sha256" = $sha; "X-EZGG-Bytes" = "$rawBytes"; "X-EZGG-Addon" = $addonVersion }
        $r = Invoke-Api $cfg "POST" $q $headers $tmp
        $r.GzBytes = $gzSize
        return $r
    } finally {
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-Upload($cfg) {
    if (-not $env:EZGG_UPLOADER_IGNORE_WOW -and (Get-Process -Name $WowProcesses -ErrorAction SilentlyContinue)) {
        Write-Verbose "WoW is running; waiting until it closes."
        return "wow-running"
    }
    if (-not (Test-Path (Join-Path $cfg.wowDir "WTF\Account"))) {
        Write-Log "WoW folder not found: $($cfg.wowDir). Run setup again."
        return
    }
    $state = Read-JsonFile $StateFile
    $sent = @{}
    if ($state -and $state.sent) { foreach ($p in $state.sent.PSObject.Properties) { $sent[$p.Name] = $p.Value } }
    $addonVersion = Get-AddonVersion $cfg.wowDir

    $n = 0
    foreach ($item in (Get-Payloads $cfg)) {
        if ($item.Path) {
            $fi = Get-Item $item.Path
            $quick = "$($fi.Length)|$($fi.LastWriteTimeUtc.Ticks)"
            $key = "$($item.Kind)|$($item.Source)"
            if ($sent[$key + "|quick"] -eq $quick) { continue }   # unchanged since last time; skip hashing big files
            $sha = Get-FileSha256Hex $item.Path
            $raw = $fi.Length
        } else {
            $quick = $null
            $key = "$($item.Kind)|$($item.Source)"
            $sha = Get-Sha256Hex $item.Bytes
            $raw = $item.Bytes.Length
        }
        if ($sent[$key] -eq $sha) {
            if ($quick) { $sent[$key + "|quick"] = $quick }
            continue
        }

        $r = Send-Payload $cfg $item $addonVersion $sha $raw
        if ($r.Status -eq 200 -or $r.Status -eq 201) {
            $sent[$key] = $sha
            if ($quick) { $sent[$key + "|quick"] = $quick }
            $what = if ($r.Status -eq 200) { "already there" } else { "{0:N0} KB" -f ($r.GzBytes / 1KB) }
            Write-Log "Sent $($item.Label) [$($item.Kind)] ($what)"
            $n++
        } elseif ($r.Status -eq 401) {
            Write-Log "The upload code was refused (turned off or mistyped). Run setup again with a new code."
            break
        } else {
            Write-Log "Couldn't send $($item.Label) [$($item.Kind)]: HTTP $($r.Status) $($r.Error)"
            if ($r.Status -eq 0 -or $r.Status -ge 500 -or $r.Status -eq 429) { break }   # offline or server trouble: try next run
        }
    }
    Save-JsonFile $StateFile @{ sent = $sent; lastRun = (Get-Date).ToString("o") }
    if ($n -gt 0) { Write-Log "Upload finished: $n new." }

    # keep the log short
    if ((Test-Path $LogFile) -and (Get-Item $LogFile).Length -gt 512KB) {
        $tail = Get-Content $LogFile -Tail 500
        Set-Content -Path $LogFile -Value $tail -Encoding UTF8
    }
}

# ---------------------------------------------------------------------------
# Setup, status, uninstall
# ---------------------------------------------------------------------------
function Register-UploaderTask([string]$scriptPath) {
    $ps = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
    $arg = "--headless `"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`""
    $action = New-ScheduledTaskAction -Execute (Join-Path $env:SystemRoot "System32\conhost.exe") -Argument $arg
    $every = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 15) -RepetitionDuration (New-TimeSpan -Days 3650)
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
        -ExecutionTimeLimit (New-TimeSpan -Hours 2) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $every -Settings $settings `
        -Description "Sends EZGG world, price and raid data after WoW: Forever closes." -Force | Out-Null
}

function Invoke-Setup {
    Write-Host "EZGG data uploader setup" -ForegroundColor Cyan
    $old = Read-JsonFile $ConfigFile

    $dir = $WowDir
    if (-not $dir -and $old) { $dir = $old.wowDir }
    if (-not $dir) { $dir = Find-ForeverDir }
    if (-not $dir -or -not (Test-Path (Join-Path $dir "WTF\Account"))) {
        $dir = Read-Host "Couldn't find WoW: Forever. Paste the path of your _forever_ folder"
        $dir = $dir.Trim('"', ' ')
        if (-not (Test-Path (Join-Path $dir "WTF\Account"))) { throw "No WTF\Account folder in '$dir'." }
    }
    Write-Host "WoW: Forever folder: $dir"

    $c = $Code
    if (-not $c) { $c = (Read-Host "Upload code (starts with ezgg_)").Trim() }
    $ep = $Endpoint
    if (-not $ep -and $old) { $ep = $old.endpoint }
    if (-not $ep) { $ep = $DefaultEndpoint }

    $cfg = [pscustomobject]@{ endpoint = $ep; code = $c; wowDir = $dir; role = "tester"; logs = $false
                             logsSince = (Get-Date).ToString("o", [Globalization.CultureInfo]::InvariantCulture)
                             salt = $(if ($old -and $old.salt) { $old.salt } else { [guid]::NewGuid().ToString("N") }) }
    $ping = Invoke-Api $cfg "GET" "/v1/ping" $null $null
    if ($ping.Status -ne 200) { throw "The server didn't accept that code (HTTP $($ping.Status)). Check it and try again." }
    $cfg.role = $ping.Body.role
    Write-Host "Code accepted: $($ping.Body.name) ($($cfg.role))" -ForegroundColor Green

    $wantLogs = $Logs
    if ($wantLogs -eq "ask") {
        Write-Host ""
        Write-Host "Combat logs help the raid log analyzer. They include the names of everyone in your group,"
        Write-Host "and a raid night can be 10-30 MB compressed. Only logs written from now on are sent."
        $ans = Read-Host "Send combat logs too? (y/N)"
        $wantLogs = if ($ans -match '^[Yy]') { "yes" } else { "no" }
    }
    $cfg.logs = ($wantLogs -eq "yes")
    if ($old -and $old.logs -and $cfg.logs -and $old.logsSince) { $cfg.logsSince = $old.logsSince }

    Save-JsonFile $ConfigFile $cfg

    # Run from a fixed copy so the task keeps working if the download folder is deleted.
    $installed = Join-Path $Home_ "EZGG-Uploader.ps1"
    if ($PSCommandPath -ne $installed) { Copy-Item -Path $PSCommandPath -Destination $installed -Force }
    if (-not $NoTask) {
        Register-UploaderTask $installed
        Write-Host "Background task '$TaskName' added: it checks every 15 minutes and sends new data once WoW is closed."
    }
    Write-Host ""
    Write-Host "Sending what's there now..." -ForegroundColor Cyan
    if ((Invoke-Upload $cfg) -eq "wow-running") {
        Write-Host "WoW is open, so nothing was sent yet. It goes up within 15 minutes of closing the game." -ForegroundColor Yellow
    }
    Write-Host "Done. See what gets sent any time with: EZGG-Uploader.ps1 -Preview" -ForegroundColor Green
}

function Show-Status {
    $cfg = Read-JsonFile $ConfigFile
    if (-not $cfg) { Write-Host "Not set up. Run with -Setup."; return }
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Write-Host "Server:       $($cfg.endpoint)"
    Write-Host "WoW folder:   $($cfg.wowDir)"
    Write-Host "Role:         $($cfg.role)"
    Write-Host "Combat logs:  $(if ($cfg.logs) { "yes, written since $($cfg.logsSince)" } else { 'no' })"
    Write-Host "Task:         $(if ($task) { $task.State } else { 'not installed' })"
    if (Test-Path $LogFile) { Write-Host ""; Get-Content $LogFile -Tail 15 }
}

function Invoke-Preview {
    $cfg = Read-JsonFile $ConfigFile
    if (-not $cfg) {
        $dir = $WowDir
        if (-not $dir) { $dir = Find-ForeverDir }
        $cfg = [pscustomobject]@{ wowDir = $dir; role = "tester"; logs = $false; salt = "preview" }
    }
    $out = Join-Path $Home_ "preview"
    if (Test-Path $out) { Remove-Item $out -Recurse -Force }
    New-Item -ItemType Directory -Force $out | Out-Null
    foreach ($item in (Get-Payloads $cfg)) {
        $name = "$($item.Kind)-$($item.Source -replace '[^A-Za-z0-9._-]', '_')"
        if ($item.Path) {
            Write-Host ("{0,-14} {1}  (file as is: {2})" -f $item.Kind, $item.Label, $item.Path)
        } else {
            [IO.File]::WriteAllBytes((Join-Path $out "$name.lua"), $item.Bytes)
            Write-Host ("{0,-14} {1}  {2:N0} KB" -f $item.Kind, $item.Label, ($item.Bytes.Length / 1KB))
        }
    }
    Write-Host "Preview files: $out"
}

function Invoke-Uninstall {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    if (Test-Path $Home_) { Remove-Item $Home_ -Recurse -Force }
    Write-Host "EZGG data uploader removed."
}

if ($env:EZGG_UPLOADER_NO_MAIN) { return }   # tests load the functions only
if ($Setup) { Invoke-Setup }
elseif ($Status) { Show-Status }
elseif ($Preview) { Invoke-Preview }
elseif ($Uninstall) { Invoke-Uninstall }
else {
    $cfg = Read-JsonFile $ConfigFile
    if (-not $cfg) { Write-Host "Not set up yet. Run: EZGG-Uploader.ps1 -Setup"; exit 1 }
    Invoke-Upload $cfg | Out-Null
}
