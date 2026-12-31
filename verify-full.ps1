# TabBridge full verification (OPS-04).
#
#   analyze -> build windows --debug -> test
#
# Use this on a clean checkout. The OPS-03 boundary test loads
# tabbridge_native.dll from the Windows build output; until Windows has been
# built that DLL does not exist and the test fails — by design, so a broken
# native boundary cannot pass silently.
#
# Thin wrapper over verify.ps1 so the preconditions and the Flutter DoD
# cleanliness check live in exactly one place.

[CmdletBinding()]
param()

& (Join-Path $PSScriptRoot 'verify.ps1') -IncludeWindowsBuild
exit $LASTEXITCODE
