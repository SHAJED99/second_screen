# Read-only host snapshot for D-09 rollback reference.
# Captures only. Installs, starts, stops, enables, disables and modifies
# nothing. Every command below either reads state or formats it.
param(
    [Parameter(Mandatory)] [string] $OutDir,
    [Parameter(Mandatory)] [string] $TypesFrom   # capture-baseline.ps1 - its C# block is reused, not duplicated
)

New-Item -ItemType Directory -Force $OutDir | Out-Null
$ErrorActionPreference = 'Continue'

# Reuse the DXGI adapter and QueryDisplayConfig helpers from the baseline script.
$block = [regex]::Match((Get-Content $TypesFrom -Raw), "(?s)Add-Type -TypeDefinition @'.*?'@").Value
if (-not $block) { throw "could not find the Add-Type block in $TypesFrom" }
Invoke-Expression $block

function Save([string] $name, [scriptblock] $body) {
    $path = Join-Path $OutDir $name
    & $body 2>&1 | Out-String -Width 500 | Set-Content -Encoding utf8 $path
    Write-Host "wrote $name"
}

$elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
$drivers = (pnputil /enum-drivers | Out-String) -split '(?:\r?\n){2,}'

Save '01-system.txt' {
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $os = Get-CimInstance Win32_OperatingSystem
    "captured        : $(Get-Date -Format o)"
    "elevated        : $elevated"
    "hostname        : $env:COMPUTERNAME"
    "edition         : $($os.Caption) $($cv.DisplayVersion) ($($cv.EditionID))"
    "build           : $($cv.CurrentBuild).$($cv.UBR)"
    "architecture    : $($os.OSArchitecture) / $env:PROCESSOR_ARCHITECTURE"
    "installed       : $($os.InstallDate)"
    "last boot       : $($os.LastBootUpTime)"
    "uptime          : $((Get-Date) - $os.LastBootUpTime)"
    "boot mode       : $(if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State') { 'UEFI' } else { 'unknown' })"
    "secure boot reg : $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction SilentlyContinue).UEFISecureBootEnabled) (1 = on)"
    try { "Confirm-SecureBootUEFI : $(Confirm-SecureBootUEFI)" } catch { "Confirm-SecureBootUEFI : $($_.Exception.Message)" }
    "start options   : $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control').SystemStartOptions)"
    $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction SilentlyContinue
    "VBS status      : $($dg.VirtualizationBasedSecurityStatus) (0 off, 1 enabled not running, 2 running)"
    "security services running : $($dg.SecurityServicesRunning -join ',') (1 = Credential Guard, 2 = Memory Integrity)"
    "HVCI reg Enabled: $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity' -ErrorAction SilentlyContinue).Enabled)"
    "hypervisor      : $((Get-CimInstance Win32_ComputerSystem).HypervisorPresent)"
    "locale/timezone : $(Get-WinSystemLocale) / $((Get-TimeZone).Id)"
}

Save '02-hardware.txt' {
    $cs = Get-CimInstance Win32_ComputerSystem
    $bb = Get-CimInstance Win32_BaseBoard
    $bios = Get-CimInstance Win32_BIOS
    "system     : $($cs.Manufacturer) $($cs.Model)"
    "motherboard: $($bb.Manufacturer) $($bb.Product) rev $($bb.Version) serial $($bb.SerialNumber)"
    "BIOS       : $($bios.Manufacturer) $($bios.SMBIOSBIOSVersion), released $($bios.ReleaseDate)"
    "CPU        : $((Get-CimInstance Win32_Processor).Name)"
    "cores      : $((Get-CimInstance Win32_Processor).NumberOfCores) physical / $((Get-CimInstance Win32_Processor).NumberOfLogicalProcessors) logical"
    "RAM        : $([math]::Round($cs.TotalPhysicalMemory/1GB,1)) GB total"
    Get-CimInstance Win32_PhysicalMemory | Format-Table BankLabel, Manufacturer, PartNumber, @{n='GB';e={[math]::Round($_.Capacity/1GB)}}, Speed, ConfiguredClockSpeed -AutoSize
    '--- USB host controllers'
    Get-PnpDevice -Class USB -PresentOnly | Where-Object FriendlyName -match '(?i)host controller|root hub' | Format-Table Status, FriendlyName, InstanceId -AutoSize
    '--- USB devices relevant to D-09 (phone, hubs, storage)'
    Get-PnpDevice -PresentOnly | Where-Object { $_.Class -in 'USB','USBDevice','AndroidUsbDeviceClass','WPD' } | Format-Table Status, Class, FriendlyName, InstanceId -AutoSize
}

Save '03-gpu-display.txt' {
    '--- video controllers'
    Get-CimInstance Win32_VideoController | Sort-Object Name | Format-List Name, DriverVersion, DriverDate, InfFilename, PNPDeviceID, Status, AdapterRAM, VideoModeDescription, CurrentRefreshRate
    '--- DXGI adapters (LUID space used by IddCx and Desktop Duplication)'
    [D09.Adapters]::Enumerate()
    '--- active display paths (QueryDisplayConfig)'
    'output technology: 5 HDMI, 10 DisplayPort, 16 indirect wired, 17 indirect virtual'
    [D09.DisplayPaths]::Active()
    '--- monitors (EDID-reported)'
    Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorID -ErrorAction SilentlyContinue | ForEach-Object {
        "{0} {1} serial {2} year {3} | instance {4}" -f `
            (-join [char[]]($_.ManufacturerName | Where-Object { $_ })), (-join [char[]]($_.UserFriendlyName | Where-Object { $_ })),
            (-join [char[]]($_.SerialNumberID | Where-Object { $_ })), $_.YearOfManufacture, $_.InstanceName
    }
    '--- display and monitor devices, present and hidden'
    Get-PnpDevice -Class Display, Monitor | Sort-Object Class, FriendlyName | Format-Table Status, Present, Class, FriendlyName, InstanceId, Problem -AutoSize
    '--- graphics settings: per-application GPU preferences'
    $k = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
    if (Test-Path $k) { (Get-Item $k).GetValueNames() | Sort-Object | ForEach-Object { "{0} = {1}" -f $_, (Get-ItemPropertyValue $k $_) } } else { 'none' }
}

Save '04-drivers-relevant.txt' {
    '--- driver store packages: display, monitor, indirect, virtual, USB, phone, capture'
    $drivers | Where-Object { $_ -match '(?i)Class Name:\s+(Display adapters|Monitors|Cameras|Universal Serial Bus|Android|Mice|System)|idd|indirect|virtual|spacedesk|teamviewer|android|ssud|samsung|libusb|intel' }
    '--- display/monitor/camera devices with their driver binding'
    Get-PnpDevice -Class Display, Monitor, Camera, Image | ForEach-Object {
        $inf = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_DriverInfPath' -ErrorAction SilentlyContinue).Data
        $svc = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_Service' -ErrorAction SilentlyContinue).Data
        $ver = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_DriverVersion' -ErrorAction SilentlyContinue).Data
        $dat = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_DriverDate' -ErrorAction SilentlyContinue).Data
        "{0,-8} {1,-6} {2,-38} inf={3} service={4} version={5} date={6} instance={7}" -f $_.Class, $_.Status, $_.FriendlyName, $inf, $svc, $ver, $dat, $_.InstanceId
    }
    '--- display class filter drivers (none expected)'
    $k = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    $g = Get-ItemProperty $k -ErrorAction SilentlyContinue
    "class UpperFilters=$($g.UpperFilters -join ',') LowerFilters=$($g.LowerFilters -join ',')"
    Get-ChildItem $k -ErrorAction SilentlyContinue | ForEach-Object {
        $p = Get-ItemProperty $_.PSPath
        if ($p.UpperFilters -or $p.LowerFilters) { "$($_.PSChildName): upper=$($p.UpperFilters -join ',') lower=$($p.LowerFilters -join ',')" }
    }
    '--- UMDF hosted driver binaries present on disk (IddCx drivers live here)'
    Get-ChildItem "$env:windir\System32\drivers\UMDF" -File -ErrorAction SilentlyContinue |
        Sort-Object Name | ForEach-Object { "{0,-40} {1}" -f $_.Name, $_.VersionInfo.FileVersion }
}

Save '05-drivers-all-pnputil.txt' { $drivers }
Save '06-drivers-loaded.txt' { driverquery /v /fo table }
Save '07-services.txt' {
    '--- all services'
    Get-Service | Sort-Object Name | Format-Table Name, Status, StartType, DisplayName -AutoSize
    '--- service binaries for the D-09-relevant ones'
    Get-CimInstance Win32_Service | Where-Object { $_.Name -match '(?i)spacedesk|teamviewer|chromoting|remoting|intel|igfx|display|graphics|wuauserv|UsoSvc|WaaSMedic|WinDefend|Sense|vmms|vmcompute|WSLService|Docker|VBox|TermService|UmRdpService|SessionEnv|WudfSvc' } |
        Sort-Object Name | Format-Table Name, State, StartMode, PathName -AutoSize -Wrap
}

Save '08-devices.txt' {
    '--- every device, present and hidden, with problem codes'
    Get-PnpDevice | Sort-Object Class, FriendlyName | Format-Table Status, Present, Class, FriendlyName, Problem, InstanceId -AutoSize -Wrap
}

Save '09-registry.txt' {
    # Each key below is captured because a driver install or a signing change
    # would alter it; this is the pre-change value for comparison.
    $keys = @(
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State'; why = 'Secure Boot state as Windows sees it' },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control'; why = 'SystemStartOptions - shows TESTSIGNING/DEBUG when set'; names = @('SystemStartOptions','CurrentUser') },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy'; why = 'code integrity policy options' },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'; why = 'VBS / HVCI configuration' },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; why = 'global graphics driver settings (HwSchMode, TDR)' },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\Configuration'; why = 'saved display topologies - a new display adds entries here' },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'; why = 'display adapter class - one subkey per installed display driver' },
        @{ p = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'; why = 'desktop compositor settings' },
        @{ p = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'; why = 'per-application GPU pinning (W-4)' },
        @{ p = 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots'; why = 'installed SDK/WDK roots (B-1)' },
        @{ p = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Kits\Installed Roots'; why = 'installed SDK/WDK roots, 32-bit view (B-1)' },
        @{ p = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'; why = 'RDP enabled/denied (W-7)'; names = @('fDenyTSConnections','fSingleSessionPerUser') }
    )
    foreach ($k in $keys) {
        "=== $($k.p)"
        "    ($($k.why))"
        if (-not (Test-Path $k.p)) { '    [key absent]'; continue }
        if ($k.names) {
            foreach ($n in $k.names) { "    {0} = {1}" -f $n, (Get-ItemProperty $k.p -Name $n -ErrorAction SilentlyContinue).$n }
        } else {
            $item = Get-Item $k.p
            $item.GetValueNames() | Sort-Object | ForEach-Object { "    {0} = {1}" -f $_, ((Get-ItemPropertyValue $k.p $_ -ErrorAction SilentlyContinue) -join ',') }
            $sub = $item.GetSubKeyNames() | Sort-Object
            if ($sub) { "    subkeys: $($sub -join ', ')" }
        }
    }
    '=== display adapter class subkeys, drivers named'
    Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
            $p = Get-ItemProperty $_.PSPath
            "    {0}: {1} | inf={2} | service={3} | ver={4}" -f $_.PSChildName, $p.DriverDesc, $p.InfPath, $p.Service, $p.DriverVersion
        }
}

Save '10-boot.txt' {
    'bcdedit /enum all - the pre-change boot configuration. TESTSIGNING, DEBUG,'
    'NOINTEGRITYCHECKS and FLIGHTSIGNING appear as explicit lines only when set.'
    bcdedit /enum all
    '--- /v (identifiers in full)'
    bcdedit /enum all /v
}

Save '11-processes-sessions.txt' {
    '--- user sessions'
    qwinsta
    "current session : $env:SESSIONNAME"
    '--- RDP'
    "fDenyTSConnections: $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server').fDenyTSConnections) (1 = inbound RDP denied)"
    "listeners/established on 3389: $((Get-NetTCPConnection -LocalPort 3389 -ErrorAction SilentlyContinue | Measure-Object).Count)"
    '--- remote-control, capture and overlay processes'
    Get-CimInstance Win32_Process | Where-Object { $_.Name -match '(?i)remoting|chromoting|teamviewer|tv_|anydesk|rustdesk|vnc|obs|bandicam|spacedesk|scrcpy|bluestacks|HD-Player|GameBar|IntelGraphics|igcc' } |
        Sort-Object Name | Format-Table Name, ProcessId, ExecutablePath -AutoSize -Wrap
    '--- their network connections'
    $ids = (Get-CimInstance Win32_Process | Where-Object { $_.Name -match '(?i)remoting|teamviewer|anydesk|spacedesk' }).ProcessId
    Get-NetTCPConnection -ErrorAction SilentlyContinue | Where-Object { $_.OwningProcess -in $ids } |
        Format-Table State, LocalAddress, LocalPort, RemoteAddress, RemotePort, OwningProcess -AutoSize
    '--- top 20 processes by CPU time'
    Get-Process | Sort-Object CPU -Descending | Select-Object -First 20 |
        Format-Table ProcessName, Id, @{n='CPUs';e={[math]::Round($_.CPU,1)}}, @{n='WS_MB';e={[math]::Round($_.WorkingSet64/1MB)}} -AutoSize
    '--- GPU engine activity (non-zero), instance names carry pid and adapter LUID'
    ((Get-Counter '\GPU Engine(*)\Utilization Percentage' -ErrorAction SilentlyContinue).CounterSamples |
        Where-Object CookedValue -gt 0 | Sort-Object InstanceName | ForEach-Object { "{0} = {1:N2}%" -f $_.InstanceName, $_.CookedValue })
    '--- Defender'
    try { $s = Get-MpComputerStatus -ErrorAction Stop
        "RealTimeProtection=$($s.RealTimeProtectionEnabled) Antivirus=$($s.AntivirusEnabled) TamperProtected=$($s.IsTamperProtected) QuickScanAge=$($s.QuickScanAge) FullScanAge=$($s.FullScanAge) Engine=$($s.AMEngineVersion) Signatures=$($s.AntivirusSignatureVersion)"
    } catch { "Get-MpComputerStatus: $($_.Exception.Message)" }
    try { $p = Get-MpPreference -ErrorAction Stop; "ExclusionPath=$($p.ExclusionPath -join ';') ExclusionProcess=$($p.ExclusionProcess -join ';') DisableRealtimeMonitoring=$($p.DisableRealtimeMonitoring)" } catch { "Get-MpPreference: $($_.Exception.Message)" }
    '--- Windows Update'
    Get-Service wuauserv, UsoSvc, WaaSMedicSvc -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize
    "RebootRequired key: $(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')"
    "PendingFileRenameOperations: $([bool](Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue))"
    'last 10 hotfixes:'
    Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 10 HotFixID, Description, InstalledOn | Format-Table -AutoSize
}

Save '12-software.txt' {
    '--- installed programs (all, sorted)'
    Get-ItemProperty HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*, HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* -ErrorAction SilentlyContinue |
        Where-Object DisplayName | Select-Object DisplayName, DisplayVersion, Publisher | Sort-Object DisplayName -Unique | Format-Table -AutoSize
    '--- command-line tool versions'
    foreach ($t in 'git --version','node --version','npm --version','claude --version','fvm --version','flutter --version','docker --version','adb version','scrcpy --version','python --version') {
        $exe, $rest = $t -split ' ', 2
        $cmd = Get-Command $exe -ErrorAction SilentlyContinue
        if ($cmd) { "{0,-10} : {1}" -f $exe, ((& $exe ($rest -split ' ') 2>&1 | Select-Object -First 2) -join ' | ') }
        else { "{0,-10} : not on PATH" -f $exe }
    }
    '--- Visual Studio instances'
    $vw = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vw) { & $vw -all -products * -format value -property displayName; & $vw -all -products * -format value -property installationVersion }
    '--- Windows Kits (SDK/WDK)'
    Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\Include' -ErrorAction SilentlyContinue | ForEach-Object {
        "{0} | km={1} | wdf={2} | iddcx={3}" -f $_.Name, (Test-Path "$($_.FullName)\km"), (Test-Path "$($_.FullName)\wdf"), ((Get-ChildItem "$($_.FullName)\um\iddcx" -ErrorAction SilentlyContinue | ForEach-Object Name) -join ',')
    }
    "WDK build props: $((Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\build' -ErrorAction SilentlyContinue | ForEach-Object Name) -join ',')"
    "inf2cat present: $([bool](Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin' -Recurse -Filter inf2cat.exe -ErrorAction SilentlyContinue))"
}

Save '13-network.txt' {
    '--- adapters'
    Get-NetAdapter | Sort-Object Name | Format-Table Name, InterfaceDescription, Status, LinkSpeed, MacAddress -AutoSize
    '--- IP configuration'
    Get-NetIPAddress -ErrorAction SilentlyContinue | Where-Object { $_.AddressFamily -eq 'IPv4' } | Sort-Object InterfaceAlias | Format-Table InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin -AutoSize
    '--- listening ports'
    Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Sort-Object LocalPort |
        Select-Object LocalAddress, LocalPort, @{n='process';e={(Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName}} -Unique | Format-Table -AutoSize
    '--- firewall profiles (state only)'
    Get-NetFirewallProfile | Format-Table Name, Enabled, DefaultInboundAction, DefaultOutboundAction -AutoSize
}

Save '14-storage.txt' {
    '--- disks'
    Get-Disk | Sort-Object Number | Format-Table Number, FriendlyName, SerialNumber, BusType, PartitionStyle, HealthStatus, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}} -AutoSize
    '--- partitions'
    Get-Partition | Sort-Object DiskNumber, PartitionNumber | Format-Table DiskNumber, PartitionNumber, DriveLetter, Type, GptType, Offset, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, IsBoot, IsSystem -AutoSize
    '--- unallocated space per disk'
    Get-Disk | Sort-Object Number | ForEach-Object {
        $used = (Get-Partition -DiskNumber $_.Number -ErrorAction SilentlyContinue | Measure-Object Size -Sum).Sum
        "disk{0}: {1} bytes unallocated ({2:N3} GB)" -f $_.Number, ($_.Size - $used), (($_.Size - $used)/1GB)
    }
    '--- volumes'
    Get-Volume | Sort-Object DriveLetter | Format-Table DriveLetter, FileSystemLabel, FileSystem, HealthStatus, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, @{n='FreeGB';e={[math]::Round($_.SizeRemaining/1GB,1)}} -AutoSize
    '--- BitLocker protection status per volume (2 = off)'
    $sh = New-Object -ComObject Shell.Application
    Get-Volume | Where-Object DriveLetter | ForEach-Object { "{0}: {1}" -f $_.DriveLetter, $sh.NameSpace("$($_.DriveLetter):").Self.ExtendedProperty('System.Volume.BitLockerProtection') }
}

Write-Host 'snapshot complete'
