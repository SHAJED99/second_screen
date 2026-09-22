# VP-002 §2 — W-D09 baseline capture. Read-only: writes the baseline files
# into -OutDir and changes nothing on the host. Run elevated, in Windows
# PowerShell 5.1, on the D-09 installation:
#   .\capture-baseline.ps1 -AdbDir <folder fetch-adb.ps1 extracted into>
param(
    [Parameter(Mandatory)] [string] $AdbDir,
    [string] $OutDir = (Join-Path $PSScriptRoot '..\..\evidence\d09\baseline')
)

# Microsoft's IddCx version table (learn.microsoft.com, display/iddcx-versions),
# only the builds it lists explicitly.
$IddCxByBuild = @{
    19041 = '1.5 (0x1500)'; 19042 = '1.5 (0x1500)'; 19043 = '1.5 (0x1500)'
    19044 = '1.5 (0x1500)'; 19045 = '1.5 (0x1500)'
    22000 = '1.8 (0x1800)'; 22621 = '1.9 (0x1900)'; 22631 = '1.10 (0x1A00)'
}

Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
namespace D09 {
public static class DisplayPaths {
    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint paths, IntPtr pathArray, ref uint modes, IntPtr modeArray, IntPtr topology);
    [DllImport("user32.dll")] static extern int DisplayConfigGetDeviceInfo(IntPtr packet);
    const uint OnlyActivePaths = 2;
    const int PathSize = 72, ModeSize = 64;

    // A DISPLAYCONFIG_DEVICE_INFO_HEADER packet for the path's adapter LUID
    // and id at the given offsets; returns the string at stringAt.
    static string Name(uint type, int size, int stringAt, IntPtr path, int luidAt, int idAt) {
        IntPtr p = Marshal.AllocHGlobal(size);
        try {
            for (int i = 0; i < size; i++) Marshal.WriteByte(p, i, 0);
            Marshal.WriteInt32(p, 0, (int)type);
            Marshal.WriteInt32(p, 4, size);
            Marshal.WriteInt64(p, 8, Marshal.ReadInt64(path, luidAt));
            Marshal.WriteInt32(p, 16, Marshal.ReadInt32(path, idAt));
            return DisplayConfigGetDeviceInfo(p) == 0 ? Marshal.PtrToStringUni(IntPtr.Add(p, stringAt)) : "?";
        } finally { Marshal.FreeHGlobal(p); }
    }

    public static List<string> Active() {
        var rows = new List<string>();
        uint np, nm;
        if (GetDisplayConfigBufferSizes(OnlyActivePaths, out np, out nm) != 0) { rows.Add("GetDisplayConfigBufferSizes failed"); return rows; }
        IntPtr paths = Marshal.AllocHGlobal((int)np * PathSize), modes = Marshal.AllocHGlobal((int)nm * ModeSize);
        try {
            if (QueryDisplayConfig(OnlyActivePaths, ref np, paths, ref nm, modes, IntPtr.Zero) != 0) { rows.Add("QueryDisplayConfig failed"); return rows; }
            rows.Add("active paths: " + np);
            for (int i = 0; i < np; i++) {
                IntPtr p = IntPtr.Add(paths, i * PathSize);
                int mode = Marshal.ReadInt32(p, 12);
                string size = "?";
                if (mode >= 0 && mode < nm) {
                    IntPtr m = IntPtr.Add(modes, mode * ModeSize);
                    size = Marshal.ReadInt32(m, 16) + "x" + Marshal.ReadInt32(m, 20);
                }
                uint num = (uint)Marshal.ReadInt32(p, 48), den = (uint)Marshal.ReadInt32(p, 52);
                rows.Add(string.Format("path {0}: '{1}' {2} @ {3:F3} Hz | output technology {4} | adapter {5}",
                    i, Name(2, 420, 36, p, 20, 28), size, den == 0 ? 0 : (double)num / den,
                    (uint)Marshal.ReadInt32(p, 36), Name(4, 276, 20, p, 0, 8)));
            }
        } finally { Marshal.FreeHGlobal(paths); Marshal.FreeHGlobal(modes); }
        return rows;
    }
}}
'@

New-Item -ItemType Directory -Force $OutDir | Out-Null
$drivers = (pnputil /enum-drivers | Out-String) -split '(?:\r?\n){2,}'

function Save([string] $name, [scriptblock] $body) {
    $path = Join-Path $OutDir $name
    & $body 2>&1 | Out-String -Width 400 | Set-Content -Encoding utf8 $path
    Write-Host "wrote $path"
}

function Paths {
    'output technology: 5 HDMI, 10 DisplayPort, 16 indirect wired, 17 indirect virtual'
    [D09.DisplayPaths]::Active()
}

Save 'os.txt' {
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $build = [int]$cv.CurrentBuild
    "captured     : $(Get-Date -Format o)"
    "caption      : $((Get-CimInstance Win32_OperatingSystem).Caption) $($cv.DisplayVersion)"
    "build        : $build.$($cv.UBR)"
    "architecture : $env:PROCESSOR_ARCHITECTURE"
    if ($IddCxByBuild.ContainsKey($build)) { "IddCx        : $($IddCxByBuild[$build])" }
    else { 'IddCx        : build not in the table - take it from IddCxGetVersion in a candidate log' }
    "IddCx.dll    : $((Get-Item "$env:windir\System32\drivers\UMDF\IddCx.dll").VersionInfo.FileVersion)"
    $cs = Get-CimInstance Win32_ComputerSystem
    "machine      : $($cs.Manufacturer) $($cs.Model) | hypervisor present: $($cs.HypervisorPresent)"
    '--- boot configuration (S-3)'
    try { "Secure Boot  : $(Confirm-SecureBootUEFI)" } catch { "Secure Boot  : unreadable - $($_.Exception.Message)" }
    "start options: $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control').SystemStartOptions)"
    bcdedit   # needs elevation; the {current} entry shows testsigning when set
    $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard
    "VBS status   : $($dg.VirtualizationBasedSecurityStatus) | services running: $($dg.SecurityServicesRunning -join ',') (2 = Memory Integrity)"
    '--- sessions (W-7)'
    qwinsta
    "RDP inbound denied: $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server').fDenyTSConnections)"
}

Save 'display-drivers.txt' {
    '--- driver store: display, monitor, indirect or virtual (W-2)'
    $drivers | Where-Object { $_ -match '(?i)Class Name:\s+(Display adapters|Monitors)|idd|indirect|virtual|spacedesk|teamviewer' }
    '--- Display and Monitor devices, present or not'
    Get-PnpDevice -Class Display, Monitor | Format-Table Class, Status, Present, FriendlyName, InstanceId -AutoSize -Wrap
    '--- active display paths (QueryDisplayConfig)'
    Paths
}

Save 'drivers-all.txt' { $drivers }

Save 'monitor.txt' { Paths }

Save 'gpu.txt' {
    Get-CimInstance Win32_VideoController | Format-List Name, DriverVersion, DriverDate, PNPDeviceID, Status
}
Start-Process dxdiag -ArgumentList "/t `"$(Join-Path $OutDir 'dxdiag.txt')`"" -Wait
Write-Host "wrote $(Join-Path $OutDir 'dxdiag.txt')"

Save 'adb.txt' {
    $lock = Get-Content (Join-Path $PSScriptRoot '..\..\..\..\packaging\adb\platform-tools.lock.json') -Raw | ConvertFrom-Json
    "lock         : platform-tools $($lock.version) ($($lock.build)), archive sha256 $($lock.sha256)"
    '               the archive hash is verified by fetch-adb.ps1 - its output is fetch-adb.txt'
    '--- extracted files (sha256)'
    Get-ChildItem $AdbDir -File | ForEach-Object { '{0}  {1}' -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower(), $_.Name }
    & (Join-Path $AdbDir 'adb.exe') version
    '--- other adb copies on PATH or running (W-6: none)'
    Get-Command adb -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike "$AdbDir*" } | ForEach-Object Source
    Get-Process adb -ErrorAction SilentlyContinue | ForEach-Object Path
    '--- phone USB driver packages (W-6: none)'
    $drivers | Where-Object { $_ -match '(?i)android|ssudbus|samsung|libusb|zadig|spacedesk' }
}
