# P1.1 harness - AOA accessory-mode trigger.
#
# Sends the Android Open Accessory vendor control requests on EP0 through the
# IN-BOX Microsoft WinUSB stack (winusb.dll / setupapi.dll), reached by
# P/Invoke. Deliberately avoids scrcpy, libusb, libwdi and Zadig.
#
# Does NOT install or modify any driver, INF or registry value.
# The only state change is: the device is asked to enter accessory mode,
# which is reversible by unplugging and replugging the cable.
#
#   -Probe       query AOA protocol version only, do NOT switch  (default)
#   -Start       send strings + START, i.e. actually switch modes
#
# The ADB interface is opened exclusively, so `adb kill-server` must run first.

param(
    [switch]$Start,
    [string]$InterfaceGuid = 'F72FE0D4-CBCB-407D-8814-9ED673D0DD6B'
)

$ErrorActionPreference = 'Stop'

Add-Type -Namespace Aoa -Name Native -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)]
public struct SP_DEVICE_INTERFACE_DATA { public int cbSize; public Guid InterfaceClassGuid; public int Flags; public IntPtr Reserved; }

[StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
public struct SP_DEVICE_INTERFACE_DETAIL_DATA { public int cbSize; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=512)] public string DevicePath; }

[StructLayout(LayoutKind.Sequential)]
public struct WINUSB_SETUP_PACKET { public byte RequestType; public byte Request; public ushort Value; public ushort Index; public ushort Length; }

[DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)]
public static extern IntPtr SetupDiGetClassDevs(ref Guid g, IntPtr enumerator, IntPtr hwnd, int flags);

[DllImport("setupapi.dll", SetLastError=true)]
public static extern bool SetupDiEnumDeviceInterfaces(IntPtr set, IntPtr devInfo, ref Guid g, int index, ref SP_DEVICE_INTERFACE_DATA data);

[DllImport("setupapi.dll", CharSet=CharSet.Unicode, SetLastError=true)]
public static extern bool SetupDiGetDeviceInterfaceDetail(IntPtr set, ref SP_DEVICE_INTERFACE_DATA data, ref SP_DEVICE_INTERFACE_DETAIL_DATA detail, int detailSize, ref int required, IntPtr devInfoData);

[DllImport("setupapi.dll", SetLastError=true)]
public static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);

[DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
public static extern IntPtr CreateFile(string name, uint access, uint share, IntPtr sec, uint disp, uint flags, IntPtr templ);

[DllImport("kernel32.dll", SetLastError=true)]
public static extern bool CloseHandle(IntPtr h);

[DllImport("winusb.dll", SetLastError=true)]
public static extern bool WinUsb_Initialize(IntPtr dev, ref IntPtr handle);

[DllImport("winusb.dll", SetLastError=true)]
public static extern bool WinUsb_Free(IntPtr handle);

[DllImport("winusb.dll", SetLastError=true)]
public static extern bool WinUsb_ControlTransfer(IntPtr handle, WINUSB_SETUP_PACKET pkt, byte[] buf, int bufLen, ref int transferred, IntPtr overlapped);
'@

function Get-WinUsbPath([string]$guidStr) {
    $g = [Guid]$guidStr
    $set = [Aoa.Native]::SetupDiGetClassDevs([ref]$g, [IntPtr]::Zero, [IntPtr]::Zero, 0x12)  # PRESENT|DEVICEINTERFACE
    if ($set -eq [IntPtr]::new(-1)) { throw "SetupDiGetClassDevs failed" }
    try {
        $ifd = New-Object Aoa.Native+SP_DEVICE_INTERFACE_DATA
        $ifd.cbSize = [Runtime.InteropServices.Marshal]::SizeOf($ifd)
        if (-not [Aoa.Native]::SetupDiEnumDeviceInterfaces($set, [IntPtr]::Zero, [ref]$g, 0, [ref]$ifd)) { return $null }
        $det = New-Object Aoa.Native+SP_DEVICE_INTERFACE_DETAIL_DATA
        $det.cbSize = if ([IntPtr]::Size -eq 8) { 8 } else { 6 }
        $req = 0
        if (-not [Aoa.Native]::SetupDiGetDeviceInterfaceDetail($set, [ref]$ifd, [ref]$det, 1024, [ref]$req, [IntPtr]::Zero)) { return $null }
        return $det.DevicePath
    } finally { [void][Aoa.Native]::SetupDiDestroyDeviceInfoList($set) }
}

function New-Packet([byte]$rt, [byte]$req, [uint16]$val, [uint16]$idx, [uint16]$len) {
    $p = New-Object Aoa.Native+WINUSB_SETUP_PACKET
    $p.RequestType = $rt; $p.Request = $req; $p.Value = $val; $p.Index = $idx; $p.Length = $len
    return $p
}

$path = Get-WinUsbPath $InterfaceGuid
if (-not $path) { Write-Output "RESULT: NO_WINUSB_INTERFACE - no device exposes $InterfaceGuid"; exit 2 }
Write-Output "DevicePath: $path"

$GENERIC_RW = [uint32]3221225472   # GENERIC_READ|GENERIC_WRITE = 0xC0000000
$h = [Aoa.Native]::CreateFile($path, $GENERIC_RW, [uint32]3, [IntPtr]::Zero, [uint32]3, [uint32]1073741824, [IntPtr]::Zero)
if ($h -eq [IntPtr]::new(-1)) { Write-Output "RESULT: OPEN_FAILED win32=$([Runtime.InteropServices.Marshal]::GetLastWin32Error()) (adb server still holding it?)"; exit 3 }

$wu = [IntPtr]::Zero
try {
    if (-not [Aoa.Native]::WinUsb_Initialize($h, [ref]$wu)) {
        Write-Output "RESULT: WINUSB_INIT_FAILED win32=$([Runtime.InteropServices.Marshal]::GetLastWin32Error())"; exit 4
    }

    # --- AOA GET_PROTOCOL (0x33), device->host vendor request
    $buf = New-Object byte[] 2
    $n = 0
    $ok = [Aoa.Native]::WinUsb_ControlTransfer($wu, (New-Packet 0xC0 51 0 0 2), $buf, 2, [ref]$n, [IntPtr]::Zero)
    if (-not $ok) { Write-Output "RESULT: GET_PROTOCOL_FAILED win32=$([Runtime.InteropServices.Marshal]::GetLastWin32Error())"; exit 5 }
    $proto = [BitConverter]::ToUInt16($buf, 0)
    Write-Output "AOA_PROTOCOL_VERSION: $proto  (bytes: $($buf[0]),$($buf[1]); transferred=$n)"
    if ($proto -lt 1) { Write-Output "RESULT: AOA_NOT_SUPPORTED"; exit 6 }

    if (-not $Start) { Write-Output "RESULT: PROBE_ONLY_OK - not switching (pass -Start to switch)"; exit 0 }

    # --- AOA SEND_STRING (0x34) x4, then START (0x35)
    $strings = @{ 0 = 'TabBridge Validation'; 1 = 'P1.1 Enumeration Capture'; 2 = 'Read-only AOA enumeration test'; 3 = '0.0.1' }
    foreach ($i in ($strings.Keys | Sort-Object)) {
        $bytes = [Text.Encoding]::ASCII.GetBytes($strings[$i] + [char]0)
        $n = 0
        $ok = [Aoa.Native]::WinUsb_ControlTransfer($wu, (New-Packet 0x40 52 0 ([uint16]$i) ([uint16]$bytes.Length)), $bytes, $bytes.Length, [ref]$n, [IntPtr]::Zero)
        Write-Output "SEND_STRING[$i] ok=$ok transferred=$n"
    }
    $empty = New-Object byte[] 0
    $n = 0
    $ok = [Aoa.Native]::WinUsb_ControlTransfer($wu, (New-Packet 0x40 53 0 0 0), $empty, 0, [ref]$n, [IntPtr]::Zero)
    Write-Output "ACCESSORY_START ok=$ok win32=$([Runtime.InteropServices.Marshal]::GetLastWin32Error())"
    Write-Output "RESULT: START_SENT - device should now re-enumerate in accessory mode"
} finally {
    if ($wu -ne [IntPtr]::Zero) { [void][Aoa.Native]::WinUsb_Free($wu) }
    [void][Aoa.Native]::CloseHandle($h)
}
