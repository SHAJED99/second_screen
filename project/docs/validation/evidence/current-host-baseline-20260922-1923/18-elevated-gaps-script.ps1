# The four elevated read-only captures missing from the 19:23 baseline.
# Reads only: no install, service, driver, registry, BCD or device change.
param([Parameter(Mandatory)] [string] $OutFile)

$lines = New-Object Collections.Generic.List[string]
function Log($t) { foreach ($x in @($t)) { $lines.Add([string]$x) } }

Log "captured : $(Get-Date -Format o)"
Log "elevated : $(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators'))"
Log ''

Log '=== 1. Confirm-SecureBootUEFI'
try { Log "Confirm-SecureBootUEFI : $(Confirm-SecureBootUEFI)" } catch { Log "failed: $($_.Exception.Message)" }
try {
    $pk = Get-SecureBootUEFI -Name PK -ErrorAction Stop
    Log "PK variable present    : yes (bytes $($pk.Bytes.Length))"
} catch { Log "PK variable            : $($_.Exception.Message)" }
Log ''

Log '=== 2. bcdedit /enum all'
Log (bcdedit /enum all)
Log ''
Log '--- bcdedit /enum all /v (full identifiers)'
Log (bcdedit /enum all /v)
Log ''
Log '--- signing/debug flags anywhere in the store (empty output = none set)'
Log (bcdedit /enum all /v | Select-String -Pattern 'testsigning|nointegritychecks|flightsigning|debug|bootdebug|integrityservices|disableelamdrivers')
Log ''

Log '=== 3. Defender exclusions and policy'
try {
    $p = Get-MpPreference -ErrorAction Stop
    Log "ExclusionPath      : $(if ($p.ExclusionPath) { $p.ExclusionPath -join ' ; ' } else { '(none)' })"
    Log "ExclusionProcess   : $(if ($p.ExclusionProcess) { $p.ExclusionProcess -join ' ; ' } else { '(none)' })"
    Log "ExclusionExtension : $(if ($p.ExclusionExtension) { $p.ExclusionExtension -join ' ; ' } else { '(none)' })"
    Log "ExclusionIpAddress : $(if ($p.ExclusionIpAddress) { $p.ExclusionIpAddress -join ' ; ' } else { '(none)' })"
    Log "DisableRealtimeMonitoring=$($p.DisableRealtimeMonitoring) DisableBehaviorMonitoring=$($p.DisableBehaviorMonitoring) DisableScriptScanning=$($p.DisableScriptScanning)"
    Log "ScanScheduleDay=$($p.ScanScheduleDay) QuickScanTime=$($p.ScanScheduleQuickScanTime) ScanOnlyIfIdle=$($p.ScanOnlyIfIdleEnabled) AvgCPULoadFactor=$($p.ScanAvgCPULoadFactor)"
    Log "SubmitSamplesConsent=$($p.SubmitSamplesConsent) MAPSReporting=$($p.MAPSReporting)"
} catch { Log "Get-MpPreference failed: $($_.Exception.Message)" }
try {
    $s = Get-MpComputerStatus -ErrorAction Stop
    Log "RealTimeProtection=$($s.RealTimeProtectionEnabled) Tamper=$($s.IsTamperProtected) Engine=$($s.AMEngineVersion) Platform=$($s.AMServiceVersion) Signatures=$($s.AntivirusSignatureVersion) QuickScanAge=$($s.QuickScanAge) FullScanAge=$($s.FullScanAge)"
} catch { Log "Get-MpComputerStatus failed: $($_.Exception.Message)" }
Log ''

Log '=== 4. WUDFHost hosted-driver mapping (which UMDF drivers share which host process)'
$hosts = Get-CimInstance Win32_Process -Filter "Name='WUDFHost.exe'"
if (-not $hosts) { Log 'no WUDFHost process running' }
foreach ($h in $hosts) {
    Log "--- pid $($h.ProcessId)  started $($h.CreationDate)"
    Log "    command line: $($h.CommandLine)"
    try {
        $mods = (Get-Process -Id $h.ProcessId -Module -ErrorAction Stop)
        $umdf = $mods | Where-Object { $_.FileName -match '(?i)\\UMDF\\|iddcx|spacedesk|WUDF' }
        foreach ($m in $umdf) { Log "    module: $($m.ModuleName)  ($($m.FileName))" }
        Log "    total modules: $($mods.Count)"
    } catch { Log "    modules unreadable: $($_.Exception.Message)" }
}
Log ''
Log '--- devices whose driver runs in UMDF (DEVPKEY_Device_Service against UMDF services)'
Get-PnpDevice -PresentOnly | ForEach-Object {
    $svc = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_Service' -ErrorAction SilentlyContinue).Data
    if ($svc -and (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Services\$svc")) {
        $img = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$svc" -ErrorAction SilentlyContinue).ImagePath
        if ($img -match '(?i)WUDFRd|umdf') { Log ("    {0,-44} service={1} class={2}" -f $_.FriendlyName, $svc, $_.Class) }
    }
}
Log ''
Log '--- UMDF device group ids (drivers sharing a group id share a host process)'
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum' -Recurse -Depth 3 -ErrorAction SilentlyContinue |
    Where-Object { $_.PSChildName -eq 'WUDF' } | ForEach-Object {
        $g = (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).DeviceGroupId
        if ($g) { Log ("    {0} = {1}" -f ($_.PSPath -replace '.*CurrentControlSet\\Enum\\', ''), $g) }
    }

$lines | Set-Content -Encoding utf8 $OutFile
Write-Host "wrote $OutFile"
