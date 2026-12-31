using System;
using System.IO;
using System.Management;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

static class AdapterCheck {
    internal static string Identify(string[] ids) {
        foreach (var id in ids ?? new string[0]) {
            switch (id.ToLowerInvariant()) {
                case "usbmmidd": return "Amyuni";
                case "mttvdd":
                case @"root\mttvdd": return "MttVDD";
            }
        }
        return null;
    }

    internal static string Inspect(string wanted) {
        var report = new StringBuilder();
        bool healthy = false;
        using (var query = new ManagementObjectSearcher(
            "SELECT Name, HardwareID, Present, ConfigManagerErrorCode, PNPDeviceID FROM Win32_PnPEntity WHERE PNPClass='Display'")) {
            foreach (ManagementObject device in query.Get()) {
                string driver = Identify(device["HardwareID"] as string[]);
                if (driver == null || (wanted != null && wanted != driver)) continue;
                bool absent = object.Equals(device["Present"], false);
                string code = Convert.ToString(device["ConfigManagerErrorCode"]);
                report.AppendFormat("{0}   |   {1}{2}\r\n{3}   ({4})\r\n\r\n",
                    driver, code == "0" ? "OK" : "Windows code " + (code == "" ? "unknown" : code),
                    absent ? "   |   not present" : "", device["Name"], device["PNPDeviceID"]);
                if (!absent && code == "0") healthy = true;
            }
        }
        if (wanted == null) return report.Length == 0 ? "No TabBridge virtual adapters detected." : report.ToString();
        if (healthy) return "ready";
        if (report.Length != 0) throw new Exception(report.ToString() +
            (wanted == "MttVDD" ? "Turn off More split-screen ratios in Settings to use Amyuni." :
            "Use Mirror while troubleshooting this adapter."));
        return "missing";
    }

#if STANDALONE
    [STAThread]
    static int Main(string[] args) {
        string text;
        try {
            text = "Windows build " + Registry.GetValue(
                @"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion", "CurrentBuildNumber", "?") +
                "\r\n\r\n" + Inspect(null) + "\r\nMttVDD settings file: " +
                (File.Exists(@"C:\VirtualDisplayDriver\vdd_settings.xml") ? "present" : "missing");
        } catch (Exception e) { text = e.Message; }
        if (args.Length == 1 && args[0] == "--console") Console.WriteLine(text);
        else MessageBox.Show(text, "TabBridge | Read-only driver check");
        return 0;
    }
#endif
}
