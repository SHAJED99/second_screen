# ADB-BIN — fetch the pinned Android SDK Platform-Tools adb.exe.
#
#   .\fetch-adb.ps1              fetch into vendor\ if not already correct
#   .\fetch-adb.ps1 -Force       re-download even if vendor\ looks right
#   .\fetch-adb.ps1 -OutputDir X extract into X instead of vendor\
#
# The binary is deliberately NOT committed (ADB-BIN decision 2). This script is
# the reproducible acquisition step: everything it needs is in
# platform-tools.lock.json, so any machine gets byte-identical files.
#
# Two independent checks, because "we downloaded something" is not the same as
# "we downloaded the pinned version":
#   1. SHA-256 of the archive matches the lock file.
#   2. The extracted adb.exe reports the pinned version string.
#
# Exit codes
#   0   vendor\ holds the pinned adb.exe
#   2   the lock file is missing or malformed
#   3   download failed
#   4   checksum mismatch — refuses to extract
#   5   the extracted adb.exe reports a different version

[CmdletBinding()]
param(
    [switch]$Force,
    [string]$OutputDir
)

$ErrorActionPreference = 'Stop'

$ScriptDir = $PSScriptRoot
$LockPath = Join-Path $ScriptDir 'platform-tools.lock.json'
if (-not $OutputDir) { $OutputDir = Join-Path $ScriptDir 'vendor' }

function Write-Step([string]$Text) {
    Write-Host ''
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Fail([string]$Text) {
    Write-Host "FAIL: $Text" -ForegroundColor Red
}

# --- the pin ---------------------------------------------------------------

if (-not (Test-Path $LockPath)) {
    Write-Fail "missing $LockPath"
    exit 2
}

try {
    $lock = Get-Content $LockPath -Raw | ConvertFrom-Json
} catch {
    Write-Fail "could not parse $LockPath : $_"
    exit 2
}

foreach ($field in @('version', 'build', 'url', 'sha256', 'files')) {
    if (-not $lock.$field) {
        Write-Fail "$LockPath has no '$field'"
        exit 2
    }
}

$expectedVersion = "$($lock.version)-$($lock.build)"
$adbPath = Join-Path $OutputDir 'adb.exe'

Write-Host "Android SDK Platform-Tools $($lock.version) (build $($lock.build))"

# --- already present? ------------------------------------------------------

function Get-AdbVersion([string]$Path) {
    if (-not (Test-Path $Path)) { return $null }
    try {
        $output = & $Path version 2>&1 | Out-String
    } catch {
        return $null
    }
    # adb prints two versions:
    #   Android Debug Bridge version 1.0.41     <- the protocol version
    #   Version 36.0.0-13206524                 <- the Platform-Tools version
    # Anchor to the start of a line so the first one cannot match.
    if ($output -match '(?m)^Version\s+(\S+)') { return $Matches[1] }
    return $null
}

if (-not $Force) {
    $present = Get-AdbVersion $adbPath
    if ($present -eq $expectedVersion) {
        Write-Host "OK  already at $expectedVersion in $OutputDir" -ForegroundColor Green
        exit 0
    }
    if ($present) {
        Write-Host "     found $present, wanted $expectedVersion - refetching" -ForegroundColor Yellow
    }
}

# --- fetch -----------------------------------------------------------------

$temp = Join-Path ([System.IO.Path]::GetTempPath()) "tabbridge-adb-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path $temp -Force | Out-Null
$archive = Join-Path $temp 'platform-tools.zip'

try {
    Write-Step "downloading $($lock.url)"
    try {
        $previous = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $lock.url -OutFile $archive -UseBasicParsing
        $ProgressPreference = $previous
    } catch {
        Write-Fail "download failed: $_"
        exit 3
    }

    # --- verify the archive is the pinned one ------------------------------

    Write-Step 'verifying checksum'
    $actual = (Get-FileHash -Path $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    $expected = $lock.sha256.ToLowerInvariant()

    if ($actual -ne $expected) {
        Write-Fail 'checksum mismatch - refusing to extract'
        Write-Host "      expected $expected" -ForegroundColor Red
        Write-Host "      actual   $actual" -ForegroundColor Red
        Write-Host '      Either the pin is stale or the download was tampered with.' -ForegroundColor Yellow
        Write-Host '      Do not "fix" this by updating the hash without checking why.' -ForegroundColor Yellow
        exit 4
    }
    Write-Host "     sha256 $actual" -ForegroundColor Green

    # --- extract only what we redistribute ---------------------------------

    Write-Step "extracting to $OutputDir"
    $unpacked = Join-Path $temp 'unpacked'
    Expand-Archive -Path $archive -DestinationPath $unpacked -Force

    if (Test-Path $OutputDir) { Remove-Item $OutputDir -Recurse -Force }
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

    foreach ($file in $lock.files) {
        $source = Join-Path (Join-Path $unpacked 'platform-tools') $file
        if (-not (Test-Path $source)) {
            Write-Fail "the archive does not contain $file"
            exit 3
        }
        Copy-Item $source (Join-Path $OutputDir $file)
        Write-Host "     $file"
    }

    # Ship the notice beside the binary it covers, so the two cannot be
    # separated by a packaging step that copies only one directory.
    $notice = Join-Path $ScriptDir '..\third-party-licenses\NOTICE-android-platform-tools.txt'
    if (Test-Path $notice) {
        Copy-Item $notice (Join-Path $OutputDir 'NOTICE-android-platform-tools.txt')
        Write-Host '     NOTICE-android-platform-tools.txt'
    }
} finally {
    Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue
}

# --- verify what we extracted actually is that version ---------------------

Write-Step 'verifying the extracted adb'
$reported = Get-AdbVersion $adbPath
if ($reported -ne $expectedVersion) {
    Write-Fail "adb.exe reports '$reported', the lock file pins '$expectedVersion'"
    exit 5
}

Write-Host ''
Write-Host "OK  adb $expectedVersion in $OutputDir" -ForegroundColor Green
exit 0
