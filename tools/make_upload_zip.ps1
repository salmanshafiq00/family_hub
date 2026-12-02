#requires -Version 5.1
<#
.SYNOPSIS
  Builds a LEAN zip of the Family Hub source (and optionally a changes-only zip)
  to upload for review.

.DESCRIPTION
  Full zip  : every source file that matters for a code review (lib, test,
              firebase rules + rules tests, docs, tool, tools, pubspec, CLAUDE.md,
              AGENTS.md, analysis options, l10n config, Android manifest/gradle
              build files, data assets such as assets/meals and assets/ai).
  Left out  : secrets (android/key.properties, google-services.json, keystores,
              .env, service-account files), build output (.gradle, build/,
              .dart_tool/, node_modules), fonts/icons/images, iOS, golden PNGs,
              lock files of npm, logs, and (by default) the machine-generated
              l10n Dart files.
  Safety    : the script refuses to build if a private-key pattern is found in a
              file it would include (override with -Force).

  With -Changes it ALSO writes a second zip with only the files that changed
  since -Base (default HEAD = uncommitted + untracked files), a changes.patch and
  a manifest. Unzip it over the full tree.

  Zip entries always use forward slashes, so they unpack cleanly on Linux.

.PARAMETER Root
  Repository root. Default: the folder above this script (script lives in tools\).

.PARAMETER OutDir
  Where the zip files are written. Default: your Desktop.

.PARAMETER Changes
  Also build the changes-only zip.

.PARAMETER Base
  Git ref the changes are measured against. Default HEAD. Example: origin/main
  or HEAD~3.

.PARAMETER IncludeGenerated
  Include lib/core/localization/generated/* (about 900 KB; derivable from the
  ARB files by `flutter gen-l10n`).

.PARAMETER NoGit
  Do not ask git which files exist; walk the folder instead (still excludes the
  build/secret folders listed above).

.PARAMETER Force
  Build even if the secret scan found a suspicious pattern.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\tools\make_upload_zip.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\tools\make_upload_zip.ps1 -Changes -Base HEAD~1
#>
[CmdletBinding()]
param(
  [string]$Root = (Split-Path -Parent $PSScriptRoot),
  [string]$OutDir = [Environment]::GetFolderPath('Desktop'),
  [switch]$Changes,
  [string]$Base = 'HEAD',
  [switch]$IncludeGenerated,
  [switch]$NoGit,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $utf8NoBom

if (-not (Test-Path -LiteralPath (Join-Path $Root 'pubspec.yaml'))) {
  $here = (Get-Location).Path
  if (Test-Path -LiteralPath (Join-Path $here 'pubspec.yaml')) { $Root = $here }
  else { throw "pubspec.yaml not found under '$Root'. Pass -Root <repo folder>." }
}
$Root = (Resolve-Path -LiteralPath $Root).Path.TrimEnd('\', '/')
if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$stamp = Get-Date -Format 'yyyyMMdd_HHmm'

# ---------------------------------------------------------------- exclusions
# Matched (case-insensitively) against the repo-relative path with '/'.
$exclude = @(
  '(^|/)node_modules/', '(^|/)\.dart_tool/', '(^|/)build/', '(^|/)\.gradle/',
  '(^|/)\.kotlin/', '(^|/)\.idea/', '(^|/)\.vscode/', '(^|/)\.fvm/',
  '(^|/)\.firebase/', '(^|/)\.git/', '(^|/)coverage/',
  '(^|/)goldens/', '(^|/)failures/',
  '^ios/', '^assets/(fonts|icon)/',
  # android: keep only the files that describe the build; no res, no secrets
  '^android/(?!app/src/main/AndroidManifest\.xml$|app/build\.gradle\.kts$|build\.gradle\.kts$|settings\.gradle\.kts$|gradle\.properties$)',
  # secrets
  '(^|/)key\.properties$', '(^|/)local\.properties$',
  '(^|/)google-services\.json$', '(^|/)GoogleService-Info\.plist$',
  '\.(jks|keystore|p12|pem|pfx)$', '(^|/)\.env($|\.)',
  'service[-_]?account.*\.json$',
  # noise
  '(^|/)package-lock\.json$', '\.(log|iml|zip|apk|aab|jar|bin)$',
  '\.(png|jpe?g|gif|webp|ico|ttf|otf|woff2?|mp3|mp4|pdf)$',
  '^\.flutter-plugins', '^\.firebaserc$'
)
if (-not $IncludeGenerated) { $exclude += '^lib/core/localization/generated/' }

function Test-Excluded([string]$rel) {
  foreach ($p in $exclude) { if ($rel -match $p) { return $true } }
  return $false
}

function Invoke-Git {
  # Windows PowerShell 5.1 turns native stderr (e.g. CRLF warnings) into
  # terminating errors under $ErrorActionPreference='Stop', so relax it here
  # and judge success by the exit code only.
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $raw = & git -c core.quotepath=off @args 2>&1
    $code = $LASTEXITCODE
  } finally { $ErrorActionPreference = $prev }
  $lines = @($raw | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } |
    ForEach-Object { "$_" })
  if ($code -ne 0) {
    $err = @($raw | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } |
      ForEach-Object { "$_" }) -join ' '
    throw "git $($args -join ' ') failed (exit $code): $err"
  }
  return $lines
}

$useGit = (-not $NoGit) -and (Get-Command git -ErrorAction SilentlyContinue) `
          -and (Test-Path -LiteralPath (Join-Path $Root '.git'))

function Get-AllRelPaths {
  if ($useGit) {
    Push-Location $Root
    try { $list = Invoke-Git ls-files --cached --others --exclude-standard } finally { Pop-Location }
    return @($list | Where-Object { $_ })
  }
  $len = $Root.Length
  return @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force |
    ForEach-Object { $_.FullName.Substring($len).TrimStart('\', '/') -replace '\\', '/' })
}

function To-Entries([string[]]$rels) {
  $seen = @{}
  $result = New-Object System.Collections.ArrayList
  foreach ($r in $rels) {
    $rel = $r.Trim() -replace '\\', '/'
    if (-not $rel -or $seen.ContainsKey($rel)) { continue }
    $seen[$rel] = $true
    if (Test-Excluded $rel) { continue }
    $full = Join-Path $Root ($rel -replace '/', '\')
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }  # deleted
    [void]$result.Add([pscustomobject]@{ Full = $full; Name = $rel; Size = (Get-Item -LiteralPath $full).Length })
  }
  return $result
}

# -------------------------------------------------------------- secret scan
$textExt = '\.(dart|json|yaml|yml|kts|gradle|properties|md|rules|mjs|js|ts|xml|ps1|cmd|txt|arb|tmpl)$'
function Find-Secrets($entries) {
  $hits = @()
  foreach ($e in $entries) {
    if ($e.Size -gt 1MB -or $e.Name -notmatch $textExt) { continue }
    $txt = [System.IO.File]::ReadAllText($e.Full)
    if ($txt -match '-----BEGIN [A-Z ]*PRIVATE KEY-----' -or $txt -match '"private_key"\s*:') {
      $hits += $e.Name
    }
  }
  return $hits
}

# -------------------------------------------------------------------- zipping
function Write-Zip([string]$zipPath, $entries, [hashtable]$extraText) {
  if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
  $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
  try {
    foreach ($e in $entries) {
      $entry = $zip.CreateEntry($e.Name, [System.IO.Compression.CompressionLevel]::Optimal)
      $es = $entry.Open()
      $fs = New-Object System.IO.FileStream($e.Full, [System.IO.FileMode]::Open,
        [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
      try { $fs.CopyTo($es) } finally { $fs.Dispose(); $es.Dispose() }
    }
    foreach ($k in $extraText.Keys) {
      $entry = $zip.CreateEntry($k, [System.IO.Compression.CompressionLevel]::Optimal)
      $sw = New-Object System.IO.StreamWriter($entry.Open(), $utf8NoBom)
      try { $sw.Write($extraText[$k]) } finally { $sw.Dispose() }
    }
  } finally { $zip.Dispose() }
}

function Show-Summary([string]$title, [string]$zipPath, $entries) {
  $mb = [math]::Round((Get-Item -LiteralPath $zipPath).Length / 1MB, 2)
  Write-Host ''
  Write-Host "$title" -ForegroundColor Green
  Write-Host "  $zipPath"
  Write-Host "  $($entries.Count) files, $mb MB"
  if ($mb -gt 8) { Write-Warning 'Larger than 8 MB: check the list below for something that should be excluded.' }
  $entries | Sort-Object Size -Descending | Select-Object -First 5 |
    ForEach-Object { Write-Host ('    {0,8:N0} KB  {1}' -f ($_.Size / 1KB), $_.Name) }
}

# --------------------------------------------------------------------- build
$info = @("Family Hub upload  $(Get-Date -Format 'yyyy-MM-dd HH:mm')", "root: $Root")
if ($useGit) {
  Push-Location $Root
  try {
    $info += "branch: $((Invoke-Git rev-parse --abbrev-ref HEAD) -join '')"
    $info += "commit: $((Invoke-Git rev-parse --short HEAD) -join '')"
    $dirty = @(Invoke-Git status --porcelain).Count
    $info += "uncommitted paths: $dirty"
  } finally { Pop-Location }
}
$info += "generated l10n included: $([bool]$IncludeGenerated)"

$all = To-Entries (Get-AllRelPaths)
if ($all.Count -eq 0) { throw 'No files selected.' }

$secrets = Find-Secrets $all
if ($secrets.Count -gt 0 -and -not $Force) {
  Write-Host 'Possible private key material in:' -ForegroundColor Red
  $secrets | ForEach-Object { Write-Host "  $_" }
  throw 'Aborted. Remove the secret, or re-run with -Force if it is a harmless test string.'
}

$fullZip = Join-Path $OutDir "family_hub_code_$stamp.zip"
Write-Zip $fullZip $all @{ '_upload_info.txt' = ($info -join "`r`n") }
Show-Summary 'Lean code zip ready' $fullZip $all

# -------------------------------------------------------------- changes zip
if ($Changes) {
  if (-not $useGit) { throw '-Changes needs git (and a .git folder).' }
  Push-Location $Root
  try {
    [void](Invoke-Git rev-parse --verify $Base)
    $changed   = @(Invoke-Git diff --name-only --diff-filter=ACMR $Base)
    $deleted   = @(Invoke-Git diff --name-only --diff-filter=D $Base)
    $untracked = @(Invoke-Git ls-files --others --exclude-standard)
    $status    = @(Invoke-Git diff --name-status $Base)
    $patchPath = Join-Path ([System.IO.Path]::GetTempPath()) "fh_changes_$stamp.patch"
    $pathspec  = @('.', ':(exclude)android/app/src/*/google-services.json')
    if (-not $IncludeGenerated) { $pathspec += ':(exclude)lib/core/localization/generated' }
    [void](Invoke-Git diff --no-color "--output=$patchPath" $Base @pathspec)
  } finally { Pop-Location }

  $chg = To-Entries ($changed + $untracked)
  $secrets2 = Find-Secrets $chg
  if ($secrets2.Count -gt 0 -and -not $Force) { throw "Possible private key in: $($secrets2 -join ', ')" }

  $manifest = @(
    "Changes since: $Base  ($(Get-Date -Format 'yyyy-MM-dd HH:mm'))",
    "Unzip this over the full tree. Files listed under DELETED must be removed.",
    '', 'STATUS (tracked):') + $status +
    @('', 'UNTRACKED (new):') + $untracked +
    @('', 'DELETED:') + $deleted
  $changeZip = Join-Path $OutDir "family_hub_changes_$stamp.zip"
  $chg = @($chg) + [pscustomobject]@{
    Full = $patchPath; Name = '_changes/changes.patch'; Size = (Get-Item -LiteralPath $patchPath).Length }
  Write-Zip $changeZip $chg @{ '_changes/manifest.txt' = ($manifest -join "`r`n") }
  Show-Summary "Changes zip ready (vs $Base)" $changeZip $chg
  Remove-Item -LiteralPath $patchPath -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host 'Upload the zip(s) above. Nothing secret is inside (key.properties, google-services.json and keystores are excluded).' -ForegroundColor DarkGray
