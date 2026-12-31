using System;
using System.IO;
using System.IO.Compression;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Diagnostics;
using System.Security.Cryptography;
using Microsoft.Win32;

class DisplaySetup {
    const string Digest = "629B51E9944762BAE73948171C65D09A79595CF4C771A82EBC003FBBA5B24F51";

    static bool Installed(bool mtt = false) {
        return AdapterCheck.Inspect(mtt ? "MttVDD" : "Amyuni") == "ready";
    }

    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct DisplayDevice {
        public int size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string description;
        public int flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string key;
    }
    [DllImport("user32.dll", CharSet=CharSet.Unicode)]
    static extern bool EnumDisplayDevices(string device, int index, ref DisplayDevice info, int flags);

    internal static void CheckIdle() {
        bool found = false, primary = false;
        for (int i=0; i<256; ++i) {
            var d = new DisplayDevice {size = Marshal.SizeOf(typeof(DisplayDevice))};
            if (!EnumDisplayDevices(null, i, ref d, 0)) break;
            if (String.Equals(d.id, "usbmmidd", StringComparison.OrdinalIgnoreCase)) {
                found = true;
                if ((d.flags & 5) != 0) throw new Exception("Disconnect Amyuni displays first.");
            } else if ((d.flags & 5) == 5) primary = true;
        }
        if (!primary || !found) throw new Exception("Could not verify an idle Amyuni adapter.");
    }

    static int Plug(string folder, bool connected) {
        var start = new ProcessStartInfo(Path.Combine(folder, "deviceinstaller64.exe"),
                                         connected ? "enableidd 1" : "enableidd 0");
        start.UseShellExecute = false;
        start.CreateNoWindow = true;
        start.WorkingDirectory = folder;
        using (var process = Process.Start(start)) {
            process.WaitForExit();
            return process.ExitCode;
        }
    }

    // Never overwrite an owner-customized mode. Only these two vendor defaults
    // or the exact modes recorded by a previous TabBridge operation are eligible.
    internal static int Fit(RegistryKey modes, RegistryKey history, string[] args,
                            Func<bool,int> plug) {
        string[] slots = {"1", "3"};
        string[] original = {"1360,768", "1600,900"};
        string[] before = new string[2], after = new string[2];
        for (int i=0; i<2; i++) {
            before[i] = modes.GetValue(slots[i]) as string;
            string saved = history.GetValue(slots[i]) as string;
            if (before[i] == null || before[i] != (saved ?? original[i]) ||
                before[i] == (string)modes.GetValue(""))
                throw new Exception("Custom or default display modes detected. No changes made.");
            if (args[0] == "--restore-pane") after[i] = original[i];
            else {
                int w;
                if (!Int32.TryParse(args[i+1], out w) || w < 720 || w > 2560 || w%8 != 0)
                    throw new Exception("Invalid split-screen dimensions.");
                after[i] = w.ToString() + ",720";
            }
        }
        if (before[0] == after[0] && before[1] == after[1]) return 0;
        if (plug(false) != 0) throw new Exception("Could not disconnect the idle Amyuni output.");
        try {
            for (int i=0; i<2; i++) {
                modes.SetValue(slots[i],after[i]);
                history.SetValue(slots[i],after[i]);
            }
            if (plug(true) != 0) throw new Exception("Could not reload Amyuni. Previous modes restored.");
        } catch {
            for (int i=0; i<2; i++) {
                modes.SetValue(slots[i],before[i]);
                history.SetValue(slots[i],before[i]);
            }
            if (plug(true) != 0) throw new Exception("Modes restored. Run setup to reactivate Amyuni.");
            throw;
        }
        return 0;
    }

    static int Main(string[] args) {
        bool fitting = (args.Length == 3 && args[0] == "--fit-pane") ||
                       (args.Length == 1 && args[0] == "--restore-pane");
        if (args.Length == 1 && (args[0] == "--inspect-mtt" || args[0] == "--inspect-amyuni")) {
            try {
                Console.WriteLine(AdapterCheck.Inspect(args[0] == "--inspect-mtt" ? "MttVDD" : "Amyuni"));
                return 0;
            } catch (Exception error) {
                Console.WriteLine(error.Message);
                return 1;
            }
        }
        if (!fitting && args.Length != 0 && (args.Length != 1 ||
            (args[0] != "--repair-mtt" && args[0] != "--check" && args[0] != "--mtt" && args[0] != "--check-mtt"))) return 2;
        string stage = null;
        try {
            if (args.Length == 1 && args[0] == "--repair-mtt") return MttSetup.Repair();
            if (args.Length == 1 && (args[0] == "--mtt" || args[0] == "--check-mtt"))
                return MttSetup.Run(args[0] == "--check-mtt", Installed(true));
            using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("driver"))
            using (var hash = SHA256.Create()) {
                if (BitConverter.ToString(hash.ComputeHash(stream)).Replace("-", "") != Digest)
                    throw new Exception("Invalid driver archive.");
                bool installed = Installed();
                if (args.Length == 1 && args[0] == "--check") {
                    Console.WriteLine("Driver package verified. Installed: " + installed);
                    return 0;
                }
                stage = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                                     "TabBridge-Driver-" + Guid.NewGuid().ToString("N"));
                stream.Position = 0;
                using (var zip = new ZipArchive(stream)) zip.ExtractToDirectory(stage);
                string folder = Path.Combine(stage, "usbmmidd_v2");
                if (fitting) {
                    if (!installed) throw new Exception("Set up Amyuni first.");
                    CheckIdle();
                    using (var modes = Registry.LocalMachine.OpenSubKey(
                        @"SOFTWARE\Microsoft\Windows NT\CurrentVersion\WUDF\Services\usbmmIdd\Parameters\Monitors", true))
                    using (var history = Registry.LocalMachine.CreateSubKey(@"SOFTWARE\TabBridge\AmyuniModes")) {
                        if (modes == null) throw new Exception("No Amyuni mode table.");
                        return Fit(modes, history, args, connected => Plug(folder, connected));
                    }
                }
                if (!installed) {
                    if (AmyuniSetup.Install(Path.Combine(folder, "usbmmIdd.inf"))) return 3010;
                    using (var modes = Registry.LocalMachine.OpenSubKey(
                        @"SOFTWARE\Microsoft\Windows NT\CurrentVersion\WUDF\Services\usbmmIdd\Parameters\Monitors", true)) {
                        if (modes != null) {
                            if ((string)modes.GetValue("8") == "3840,2160") modes.SetValue("8", "2400,1080");
                            if (modes.GetValue("9") == null) modes.SetValue("9", "1600,720");
                        }
                    }
                }
                return Plug(folder, true);
            }
        } catch (Exception ex) {
            System.Windows.Forms.MessageBox.Show(ex.Message, "TabBridge display driver");
            return 1;
        } finally {
            if (stage != null && Directory.Exists(stage)) Directory.Delete(stage, true);
        }
    }
}
