using System;
using System.IO;
using System.Management;
using System.Diagnostics;
using System.Windows.Forms;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Xml;
using Microsoft.Win32;

static class MttSetup {
    const string Digest = "9238068C6288E05445381E7BFB111D71E1A554D44F5F9293D5156D181C83C066";
    const string Root = @"C:\VirtualDisplayDriver";
    const string Settings = Root + @"\vdd_settings.xml";

    static void Add(XmlElement modes, int width, int height) {
        var doc = modes.OwnerDocument;
        var entry = doc.CreateElement("resolution");
        entry.AppendChild(doc.CreateElement("width")).InnerText = width.ToString();
        entry.AppendChild(doc.CreateElement("height")).InnerText = height.ToString();
        entry.AppendChild(doc.CreateElement("refresh_rate")).InnerText = "60";
        modes.AppendChild(entry);
    }

    // Register modes once. Reloading the XML during streaming resets the adapter.
    static XmlDocument Profile(ZipArchive zip) {
        var doc = new XmlDocument();
        doc.XmlResolver = null;
        using (var input = zip.GetEntry("vdd_settings.xml").Open()) doc.Load(input);
        return Configure(doc);
    }

    internal static XmlDocument Configure(XmlDocument doc) {
        if (doc.SelectSingleNode("/vdd_settings/monitors/count") == null ||
            doc.SelectSingleNode("/vdd_settings/monitors/count").InnerText.Trim() != "1" ||
            doc.SelectNodes("/vdd_settings/resolutions").Count != 1)
            throw new Exception("Expected a single-monitor MttVDD profile.");
        doc.DocumentElement.PrependChild(doc.CreateComment("TabBridge MttVDD profile v1"));
        var global = doc.SelectSingleNode("/vdd_settings/global");
        if (global != null) global.RemoveAll();
        var modes = (XmlElement)doc.SelectSingleNode("/vdd_settings/resolutions");
        modes.RemoveAll();
        Add(modes, 1920, 1080);
        Add(modes, 1280, 720);
        Add(modes, 2400, 1080);
        Add(modes, 1600, 720);
        Add(modes, 2410, 720);
        foreach (int h in new int[] {720, 1080}) {
            for (int w = h; w <= 2560; w += 20) {
                if ((h == 720 && (w == 1280 || w == 1600)) ||
                    (h == 1080 && (w == 1920 || w == 2400))) continue;
                Add(modes, w, h);
            }
        }
        for (int h = 480; h < 720; h += 10) Add(modes, 2560, h);
        return doc;
    }

    static string Adapter() {
        string instance = null;
        using (var search = new ManagementObjectSearcher("SELECT HardwareID, PNPDeviceID, ConfigManagerErrorCode FROM Win32_PnPEntity WHERE PNPClass='Display'")) {
            foreach (ManagementObject device in search.Get()) {
                if (AdapterCheck.Identify(device["HardwareID"] as string[]) != "MttVDD") continue;
                if (instance != null || Convert.ToInt32(device["ConfigManagerErrorCode"]) != 0)
                    throw new Exception("Expected one enabled MttVDD adapter.");
                instance = (string)device["PNPDeviceID"];
            }
        }
        if (instance == null || !System.Text.RegularExpressions.Regex.IsMatch(instance, @"^ROOT\\DISPLAY\\[0-9]{4}$"))
            throw new Exception("Could not identify the MttVDD instance.");
        return instance;
    }

    static void Restart(string instance) {
        var info = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "pnputil.exe"),
                                         "/restart-device " + instance);
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        using (var proc = Process.Start(info)) {
            if (!proc.WaitForExit(30000) || proc.ExitCode != 0)
                throw new Exception("Windows could not restart MttVDD.");
        }
    }

    public static int Repair() {
        string instance = Adapter();
        string configured = (string)Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\MikeTheTech\VirtualDisplayDriver", "VDDPATH", Root);
        if (!String.Equals((configured ?? Root).TrimEnd('\\'), Root, StringComparison.OrdinalIgnoreCase) ||
            ((File.GetAttributes(Root) | File.GetAttributes(Settings)) & FileAttributes.ReparsePoint) != 0)
            throw new Exception("Unexpected MttVDD settings location.");
        var doc = new XmlDocument();
        doc.XmlResolver = null;
        using (var reader = XmlReader.Create(Settings, new XmlReaderSettings {
            DtdProcessing = DtdProcessing.Prohibit, MaxCharactersInDocument = 2000000 })) doc.Load(reader);
        if (doc.SelectNodes("/vdd_settings/resolutions/resolution").Count != 5)
            throw new Exception("This repair is only for the five-mode profile.");
        Configure(doc);
        if (MessageBox.Show("Back up vdd_settings.xml, replace its resolution and refresh lists with 193 modes at 60 Hz, and restart only MttVDD? The screen may briefly flicker.",
            "TabBridge display repair",MessageBoxButtons.YesNo) != DialogResult.Yes) return 1;
        string backup = Settings + ".before-TabBridge-" + Guid.NewGuid().ToString("N") + ".bak";
        string stage = Settings + "." + Guid.NewGuid().ToString("N") + ".tmp";
        using (var output = new FileStream(stage, FileMode.CreateNew, FileAccess.Write))
            doc.Save(output);
        try { File.Replace(stage, Settings, backup); }
        finally { if (File.Exists(stage)) File.Delete(stage); }
        try { Restart(instance); }
        catch {
            File.Replace(backup, Settings, null);
            throw;
        }
        return 0;
    }

    public static int Run(bool check, bool installed) {
        using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("mtt"))
        using (var hash = SHA256.Create()) {
            if (BitConverter.ToString(hash.ComputeHash(stream)).Replace("-", "") != Digest)
                throw new Exception("Unexpected MttVDD archive.");
            stream.Position = 0;
            using (var zip = new ZipArchive(stream, ZipArchiveMode.Read)) {
                var profile = Profile(zip);
                if (check) {
                    Console.WriteLine("MttVDD verified. Installed: " + installed);
                    profile.Save(Console.Out);
                    return 0;
                }
                if (installed || Directory.Exists(Root) ||
                    Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\MikeTheTech\VirtualDisplayDriver", "VDDPATH", null) != null)
                    throw new Exception("Existing MttVDD setup detected. Its settings were left unchanged.");
                string stage = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                                             "TabBridge-Mtt-" + Guid.NewGuid().ToString("N"));
                Directory.CreateDirectory(stage);
                try {
                    zip.ExtractToDirectory(stage);
                    Directory.CreateDirectory(Root);
                    if ((File.GetAttributes(Root) & FileAttributes.ReparsePoint) != 0)
                        throw new Exception("Unexpected MttVDD directory link.");
                    using (var output = new FileStream(Settings, FileMode.CreateNew, FileAccess.Write))
                        profile.Save(output);
                    try {
                        return AmyuniSetup.Install(Path.Combine(stage, "MttVDD.inf"), @"Root\MttVDD") ? 3010 : 0;
                    } catch {
                        File.Delete(Settings);
                        if (Directory.GetFileSystemEntries(Root).Length == 0) Directory.Delete(Root);
                        throw;
                    }
                } finally {
                    Directory.Delete(stage, true);
                }
            }
        }
    }
}
