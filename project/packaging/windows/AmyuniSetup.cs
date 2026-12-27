using System;
using System.Runtime.InteropServices;
public class AmyuniSetup {
[StructLayout(LayoutKind.Sequential)] struct Data {public int size; public Guid guid; public uint dev; public IntPtr reserved;}
const string lib="setupapi.dll";
[DllImport(lib,SetLastError=true)] static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid g,IntPtr w);
[DllImport(lib,SetLastError=true,CharSet=CharSet.Unicode)] static extern bool SetupDiCreateDeviceInfoW(IntPtr h,string name,ref Guid g,string desc,IntPtr w,int flags,ref Data d);
[DllImport(lib,SetLastError=true)] static extern bool SetupDiSetDeviceRegistryPropertyW(IntPtr h,ref Data d,int p,byte[] b,int n);
[DllImport(lib,SetLastError=true)] static extern bool SetupDiCallClassInstaller(int f,IntPtr h,ref Data d);
[DllImport(lib)] static extern bool SetupDiDestroyDeviceInfoList(IntPtr h);
[DllImport("newdev.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool UpdateDriverForPlugAndPlayDevicesW(IntPtr w,string id,string inf,int flags,out bool reboot);
static void Check(bool ok){if(!ok)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());}
public static bool Install(string inf, string hardwareId = "usbmmidd"){
Guid g=new Guid("4D36E968-E325-11CE-BFC1-08002BE10318");
Data d=new Data(); d.size=Marshal.SizeOf(d);
IntPtr z=IntPtr.Zero,h=SetupDiCreateDeviceInfoList(ref g,z);
Check(h!=new IntPtr(-1));
try {
Check(SetupDiCreateDeviceInfoW(h,"Display",ref g,null,z,1,ref d));
byte[] b=System.Text.Encoding.Unicode.GetBytes(hardwareId + "\0\0");
Check(SetupDiSetDeviceRegistryPropertyW(h,ref d,1,b,b.Length));
Check(SetupDiCallClassInstaller(0x19,h,ref d));
try {bool reboot;Check(UpdateDriverForPlugAndPlayDevicesW(z,hardwareId,inf,4,out reboot));return reboot;}
catch {Check(SetupDiCallClassInstaller(5,h,ref d));throw;}
} finally {SetupDiDestroyDeviceInfoList(h);}
}}
