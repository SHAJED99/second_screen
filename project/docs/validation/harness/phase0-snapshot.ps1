# Phase 0 harness - READ ONLY.
# Captures PnP/driver/SetupAPI evidence for the TabBridge validation sweep.
# Throwaway: not product code, no dependencies, no state changes.
#
#   - does NOT switch the device into accessory mode
#   - does NOT run scrcpy
#   - does NOT modify drivers, INFs, registry or PnP bindings
#
# Usage:  powershell -ExecutionPolicy Bypass -File phase0-snapshot.ps1 -OutDir <path>

param(
    [string]$OutDir = "$PSScriptRoot\..\evidence",
    [string]$Vid    = "18D1"
)

$ErrorActionPreference = 'SilentlyContinue'
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$stamp = Get-Date -Format 'yyyy-MM-ddTHH:mm:ssK'

function Write-Ev([string]$Name, [string[]]$Lines) {
    $p = Join-Path $OutDir $Name
    $header = @("# $Name", "# captured: $stamp", "# host: $env:COMPUTERNAME", "# READ-ONLY capture", "")
    ($header + $Lines) | Out-File -FilePath $p -Encoding utf8
    Write-Output "wrote $p"
}

# --- E-01 host state -----------------------------------------------------
$os = Get-CimInstance Win32_OperatingSystem
Write-Ev 'E-01-host.txt' @(
    "Caption      : $($os.Caption)",
    "Version      : $($os.Version)",
    "BuildNumber  : $($os.BuildNumber)",
    "Architecture : $($os.OSArchitecture)",
    "TestSigning/SecureBoot and BCD state are NOT queried (would need elevation)"
)

# --- E-02 full PnP snapshot ---------------------------------------------
Write-Ev 'E-02-pnp-all.txt' (
    Get-PnpDevice -PresentOnly |
        Sort-Object Class, FriendlyName |
        Format-Table -AutoSize Status, Class, FriendlyName, InstanceId |
        Out-String -Width 400
)

# --- E-03 target-VID nodes, with driver binding + IDs --------------------
$lines = @()
foreach ($d in (Get-PnpDevice -PresentOnly | Where-Object InstanceId -like "*VID_$Vid*")) {
    $lines += "=== $($d.FriendlyName)"
    $lines += "    Status      : $($d.Status)"
    $lines += "    Class       : $($d.Class)"
    $lines += "    InstanceId  : $($d.InstanceId)"
    foreach ($k in @('DEVPKEY_Device_HardwareIds','DEVPKEY_Device_CompatibleIds',
                     'DEVPKEY_Device_Service','DEVPKEY_Device_DriverInfSection',
                     'DEVPKEY_Device_DriverProvider','DEVPKEY_Device_DriverVersion',
                     'DEVPKEY_Device_DriverDate','DEVPKEY_Device_Parent',
                     'DEVPKEY_Device_BusReportedDeviceDesc')) {
        $v = (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName $k).Data
        if ($null -ne $v) { $lines += "    $($k -replace '^DEVPKEY_Device_','') = $($v -join ' | ')" }
    }
    $lines += ""
}
Write-Ev 'E-03-target-vid-nodes.txt' $lines

# --- E-04 pnputil enumeration -------------------------------------------
Write-Ev 'E-04-pnputil-devices.txt' (pnputil /enum-devices /connected | Out-String -Width 400)
Write-Ev 'E-05-pnputil-drivers.txt' (pnputil /enum-drivers            | Out-String -Width 400)

# --- E-06 P1.3: cached MS OS descriptor result (usbflags osvc) ----------
# Windows caches the result of its MS OS descriptor query per VID+PID+BCD.
# osvc byte0 = 0x01 -> device answered; byte1 = vendor request code.
# Reading this does NOT re-query the device.
$lines = @("usbflags cache - HKLM\SYSTEM\CurrentControlSet\Control\usbflags", "")
$uf = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\usbflags'
foreach ($k in $uf) {
    if ($k.PSChildName -like "$Vid*") {
        $lines += "--- $($k.PSChildName)"
        foreach ($v in $k.GetValueNames()) {
            $raw = $k.GetValue($v)
            if ($raw -is [byte[]]) { $lines += "    $v = [$(($raw | ForEach-Object { '0x{0:X2}' -f $_ }) -join ' ')]" }
            else                   { $lines += "    $v = $raw" }
        }
        $lines += ""
    }
}
if ($lines.Count -le 2) { $lines += "NOT FOUND - no usbflags entry for VID $Vid" }
Write-Ev 'E-06-msos-usbflags.txt' $lines

# --- E-07 P1.3: WCID-derived compatible IDs already in the enum tree ----
$lines = @("Searching enumerated IDs for MS_COMP_* (compatible-ID descriptors Windows already honoured)", "")
$hits = Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'MS_COMP_' }
if ($hits) {
    foreach ($h in $hits) { $lines += "$($h.InstanceId)   [$($h.FriendlyName)]" }
} else { $lines += "NOT FOUND - no MS_COMP_* instance ids present" }
$lines += ""
$lines += "WINUSB compatible-id specifically:"
$wu = Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'MS_COMP_WINUSB' }
if ($wu) { foreach ($h in $wu) { $lines += "  $($h.InstanceId)" } } else { $lines += "  NOT FOUND" }
Write-Ev 'E-07-wcid-compatible-ids.txt' $lines

# --- E-08 Device Parameters for the target nodes ------------------------
$lines = @()
foreach ($k in (Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Enum\USB" | Where-Object PSChildName -like "VID_$Vid*")) {
    foreach ($inst in (Get-ChildItem $k.PSPath)) {
        $lines += "=== $($k.PSChildName)\$($inst.PSChildName)"
        $dp = Join-Path $inst.PSPath 'Device Parameters'
        if (Test-Path $dp) {
            $dpk = Get-Item $dp
            foreach ($v in $dpk.GetValueNames()) {
                $raw = $dpk.GetValue($v)
                if ($raw -is [byte[]]) { $lines += "    $v = [$(($raw | ForEach-Object { '0x{0:X2}' -f $_ }) -join ' ')]" }
                else                   { $lines += "    $v = $raw" }
            }
        } else { $lines += "    (no Device Parameters key)" }
        $lines += ""
    }
}
if (-not $lines) { $lines = @("NOT FOUND - no enum entries for VID $Vid") }
Write-Ev 'E-08-device-parameters.txt' $lines

# --- E-09 SetupAPI log excerpt ------------------------------------------
$log = "$env:SystemRoot\INF\setupapi.dev.log"
if (Test-Path $log) {
    $hit = Select-String -Path $log -Pattern "VID_$Vid" -SimpleMatch -ErrorAction SilentlyContinue
    if ($hit) {
        Write-Ev 'E-09-setupapi-excerpt.txt' ($hit | Select-Object -Last 200 | ForEach-Object { "$($_.LineNumber): $($_.Line)" })
    } else {
        Write-Ev 'E-09-setupapi-excerpt.txt' @("Log readable but NO lines matched VID_$Vid")
    }
} else {
    Write-Ev 'E-09-setupapi-excerpt.txt' @("BLOCKED - $log not readable from this context (likely needs elevation)")
}

Write-Output "Phase 0 complete. Read-only. No device or driver state was modified."
