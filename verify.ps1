# TabBridge verification runner (OPS-04).
#
#   .\verify.ps1                  analyze -> test
#   .\verify-full.ps1             analyze -> build windows --debug -> test
#
# Runs from any working directory: all paths resolve from this script, never
# from the caller's location.
#
# Uses `fvm flutter` only. A bare `flutter` rewrites pubspec.lock and breaks
# `pub get` for everyone (project/flutter/AGENT.md).
#
# Exit codes
#   0   all steps passed
#   2   fvm not found
#   3   Flutter workspace or .fvmrc missing
#   4   Flutter DoD cleanliness violated
#   *   otherwise the failing fvm step's own exit code, propagated

[CmdletBinding()]
param(
    # Build the Windows target before testing. Required on a clean checkout:
    # the OPS-03 boundary test loads tabbridge_native.dll from the build
    # output, and that DLL does not exist until Windows has been built.
    [switch]$IncludeWindowsBuild
)

$ErrorActionPreference = 'Stop'

$RepoRoot   = $PSScriptRoot
$FlutterDir = Join-Path $RepoRoot 'project\flutter'

function Write-Step([string]$Text) {
    Write-Host ''
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Fail([string]$Text) {
    Write-Host "FAIL: $Text" -ForegroundColor Red
}

# --- preconditions --------------------------------------------------------

if (-not (Get-Command fvm -ErrorAction SilentlyContinue)) {
    Write-Fail 'fvm is not on PATH. Install FVM, then run: fvm install'
    exit 2
}

foreach ($required in @('.fvmrc', 'pubspec.yaml')) {
    $path = Join-Path $FlutterDir $required
    if (-not (Test-Path $path)) {
        Write-Fail "missing $required at $path"
        Write-Host '      The Flutter workspace is not set up. From project\flutter run:' -ForegroundColor Yellow
        Write-Host '        fvm use 3.44.8 --force' -ForegroundColor Yellow
        Write-Host '        fvm flutter pub get' -ForegroundColor Yellow
        exit 3
    }
}

# --- Flutter DoD cleanliness: record the "before" state -------------------
# project/flutter/AGENT.md: no pubspec.lock or generated_plugin_registrant.*
# in git status. Snapshot first so we can tell a pre-existing problem from one
# this run caused. Never repaired automatically.

$DoDPattern = 'pubspec\.lock|generated_plugin_registrant\.'

function Get-DoDDirty {
    $status = & git -C $RepoRoot status --porcelain 2>$null
    if (-not $status) { return @() }
    return @($status | Where-Object { $_ -match $DoDPattern })
}

$dodBefore = Get-DoDDirty

# --- steps ----------------------------------------------------------------

function Invoke-Fvm([string]$Label, [string[]]$FvmArgs) {
    Write-Step "$Label  (fvm $($FvmArgs -join ' '))"
    Push-Location $FlutterDir
    try {
        & fvm @FvmArgs
        $code = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    if ($code -ne 0) {
        Write-Fail "$Label exited with $code"
        exit $code
    }
}

Invoke-Fvm 'analyze' @('flutter', 'analyze')

if ($IncludeWindowsBuild) {
    # Produces tabbridge_native.dll next to tabbridge.exe, which the OPS-03
    # boundary test requires. The test fails loudly when it is absent; it is
    # never skipped.
    Invoke-Fvm 'build windows (debug)' @('flutter', 'build', 'windows', '--debug')
}

# The sibling hardware_test/ suite is opt-in, including on a developer PC
# with authorised Android devices attached.
Invoke-Fvm 'tests without hardware' @('flutter', 'test', './test')

# --- Flutter DoD cleanliness: compare against "before" --------------------

$dodAfter = Get-DoDDirty

if ($dodAfter.Count -gt 0) {
    Write-Host ''
    $caused = @($dodAfter | Where-Object { $dodBefore -notcontains $_ })
    if ($caused.Count -gt 0) {
        Write-Fail 'this run left generated files dirty:'
        $caused | ForEach-Object { Write-Host "        $_" -ForegroundColor Red }
        Write-Host '      A bare `flutter` run is the usual cause. Inspect the diff;' -ForegroundColor Yellow
        Write-Host '      this script will not reset files for you.' -ForegroundColor Yellow
    } else {
        Write-Fail 'generated files were already dirty before this run:'
        $dodAfter | ForEach-Object { Write-Host "        $_" -ForegroundColor Red }
        Write-Host '      project/flutter/AGENT.md requires these to be clean.' -ForegroundColor Yellow
    }
    exit 4
}

Write-Host ''
if ($IncludeWindowsBuild) {
    Write-Host 'OK  analyze + windows build + tests passed' -ForegroundColor Green
} else {
    Write-Host 'OK  analyze + tests passed' -ForegroundColor Green
}
exit 0
