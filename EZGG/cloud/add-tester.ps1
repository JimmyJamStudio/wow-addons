# Add someone who may upload EZGG data, and print their upload code.
# The code is shown once; only its SHA-256 is stored.
#
# Usage:
#   pwsh EZGG/cloud/add-tester.ps1 -Name Bob
#   pwsh EZGG/cloud/add-tester.ps1 -Name James -Role owner
#   pwsh EZGG/cloud/add-tester.ps1 -Name Bob -Disable      (turns a code off)
#   running it again for an existing name replaces their code
#   add -Local to work on the local test database instead of Cloudflare
param(
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9_-]{2,40}$')] [string]$Name,
    [ValidateSet("tester", "owner")] [string]$Role = "tester",
    [switch]$Disable,
    [switch]$Local
)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$where = if ($Local) { "--local" } else { "--remote" }

if ($Disable) {
    npx --yes wrangler@4 d1 execute ezgg-data $where --command "UPDATE testers SET active = 0 WHERE name = '$Name'"
    exit $LASTEXITCODE
}

$bytes = New-Object byte[] 24
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$code = "ezgg_" + (($bytes | ForEach-Object { $_.ToString("x2") }) -join "")
$sha = [System.Security.Cryptography.SHA256]::Create()
$hash = ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($code)) | ForEach-Object { $_.ToString("x2") }) -join ""

npx --yes wrangler@4 d1 execute ezgg-data $where --command "INSERT INTO testers (name, code_hash, role) VALUES ('$Name', '$hash', '$Role') ON CONFLICT(name) DO UPDATE SET code_hash = excluded.code_hash, role = excluded.role, active = 1"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ""
Write-Host "Upload code for $Name ($Role):" -ForegroundColor Cyan
Write-Host "  $code" -ForegroundColor Yellow
Write-Host "Send it privately. It is not stored anywhere and can't be shown again; run this script again to replace it."
