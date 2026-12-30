using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Threading;
using System.Windows.Forms;
using System.Drawing;
using System.Threading.Tasks;

class Setup {
#if PUBLIC_RELEASE
    static void FetchEncoder(string folder) {
        const string url = "https://github.com/yt-dlp/FFmpeg-Builds/releases/download/autobuild-2025-10-31-15-01/ffmpeg-N-121583-g4348bde2d2-win64-gpl.zip";
        const string expectedArchive = "7D99E6F319ED9D48470BAAF4645F559952AB6DE45BA5F4C0B967DA56B97206BD";
        const string expectedExe = "1D35E1B0D9E7374662035D71997F4EB2BFD8157AA3271CF5D5554B4889DFC2BE";
        string archive = Path.Combine(folder, "encoder.zip");
        string exe = Path.Combine(folder, "engine", "ffmpeg.exe");
        // An update can reuse the verified copy from an installed version.
        foreach (string installed in Directory.GetDirectories(Path.GetDirectoryName(folder))) {
            string copy = Path.Combine(installed, "engine", "ffmpeg.exe");
            if (!File.Exists(copy)) continue;
            try {
                File.Copy(copy, exe, true);
                File.SetAttributes(exe, FileAttributes.Normal);
                using (var hash = SHA256.Create())
                using (var file = File.OpenRead(exe))
                    if (BitConverter.ToString(hash.ComputeHash(file)).Replace("-", "") == expectedExe) return;
            } catch (IOException) {
            } catch (UnauthorizedAccessException) {
            }
            if (File.Exists(exe)) File.Delete(exe);
        }
        try {
            System.Net.ServicePointManager.SecurityProtocol |= System.Net.SecurityProtocolType.Tls12;
            using (var client = new System.Net.WebClient()) {
                client.Headers["User-Agent"] = "TabBridge-Setup/0.19.0";
                client.DownloadFile(url, archive);
            }
            using (var hash = SHA256.Create())
            using (var input = File.OpenRead(archive)) {
                if (BitConverter.ToString(hash.ComputeHash(input)).Replace("-", "") != expectedArchive)
                    throw new InvalidDataException("FFmpeg archive verification failed.");
                input.Position = 0;
                using (var zip = new ZipArchive(input, ZipArchiveMode.Read))
                    zip.GetEntry("ffmpeg-N-121583-g4348bde2d2-win64-gpl/bin/ffmpeg.exe").ExtractToFile(exe);
                using (var file = File.OpenRead(exe))
                    if (BitConverter.ToString(hash.ComputeHash(file)).Replace("-", "") != expectedExe)
                        throw new InvalidDataException("FFmpeg executable verification failed.");
            }
        } finally {
            if (File.Exists(archive)) File.Delete(archive);
        }
    }
#endif
    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    static extern IntPtr FindWindow(string className, string windowName);

    static void Link(string path, string exe) {
        dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
        dynamic link = shell.CreateShortcut(path);
        link.TargetPath = exe;
        link.WorkingDirectory = Path.GetDirectoryName(exe);
        link.Description = "Extend the Windows desktop to the connected USB phone";
        link.Save();
    }

    [STAThread]
    static int Main(string[] args) {
        Application.EnableVisualStyles();
        bool owner;
        using (var mutex = new Mutex(true, @"Local\TabBridgeSetup", out owner)) {
            if (!owner) return 1;
            // The app starts this installer for an update, then closes itself.
            if (Array.IndexOf(args, "--update") >= 0)
                for (int i = 0; i < 120 && FindWindow("FLUTTER_RUNNER_WIN32_WINDOW", "TabBridge USB") != IntPtr.Zero; i++)
                    Thread.Sleep(250);
            while (FindWindow("FLUTTER_RUNNER_WIN32_WINDOW", "TabBridge USB") != IntPtr.Zero) {
                if (MessageBox.Show("Disconnect TabBridge, right-click its system tray icon and choose Exit. Then click Retry to install the update.",
                        "Exit TabBridge before updating", MessageBoxButtons.RetryCancel,
                        MessageBoxIcon.Information) != DialogResult.Retry) return 1;
            }
            var ui = new Form {
                Text = "TabBridge USB setup", ClientSize = new Size(460, 175),
                StartPosition = FormStartPosition.CenterScreen, ControlBox = false,
                FormBorderStyle = FormBorderStyle.FixedDialog, BackColor = Color.FromArgb(11,16,25),
                AutoScaleMode = AutoScaleMode.Dpi
            };
            var title = new Label { Text = "TabBridge USB", ForeColor = Color.FromArgb(104,230,203),
                Font = new Font("Segoe UI", 19, FontStyle.Bold), AutoSize = true, Left = 26, Top = 24 };
            var status = new Label { Text = "Installing the Windows app...", ForeColor = Color.White,
                Font = new Font("Segoe UI", 11), AutoSize = true, Left = 28, Top = 79 };
            var progress = new ProgressBar { Left = 30, Top = 124, Width = 400, Height = 9,
                Style = ProgressBarStyle.Marquee };
            ui.Controls.AddRange(new Control[] { title, status, progress });
            int code = 0;
            ui.Shown += async delegate {
                try {
#if PUBLIC_RELEASE
                    status.Text = "Installing. First-time setup downloads FFmpeg (197 MB)...";
#endif
                    string folder = await Task.Run(() => Extract());
                    string exe = Path.Combine(folder, "tabbridge.exe");
                    status.Text = "Opening device setup...";
                    Link(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "TabBridge USB.lnk"), exe);
                    Link(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "TabBridge USB.lnk"), exe);
                    string startup = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "TabBridge USB.lnk");
                    if (File.Exists(startup)) Link(startup, exe);
#if TABLET_TEST
                    var engine = Path.Combine(folder,"engine");
                    Process.Start(new ProcessStartInfo(Path.Combine(engine,"TabletTest.exe")) { WorkingDirectory = engine });
#else
                    Process.Start(new ProcessStartInfo(exe, "--setup") { WorkingDirectory = folder });
#endif
                } catch (Exception error) {
                    code = 1;
                    MessageBox.Show(ui, error.Message, "TabBridge setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
                }
                ui.Close();
            };
            Application.Run(ui);
            return code;
        }
    }

    static string Extract() {
                string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                                           "Programs", "TabBridge");
                Directory.CreateDirectory(root);
                string folder;
                using (var data = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload"))
                using (var hash = SHA256.Create()) {
                    string id = BitConverter.ToString(hash.ComputeHash(data)).Replace("-", "");
                    if (id != Payload.Hash) throw new Exception("Setup file is damaged.");
                    folder = Path.Combine(root, id.Substring(0,16));
                    data.Position = 0;
                    if (!Directory.Exists(folder)) {
                        string stage = Path.Combine(root, "install-" + Guid.NewGuid().ToString("N"));
                        try {
                            using (var zip = new ZipArchive(data)) zip.ExtractToDirectory(stage);
#if PUBLIC_RELEASE
                            FetchEncoder(stage);
#endif
                            Directory.Move(stage, folder);
                        } finally {
                            if (Directory.Exists(stage)) Directory.Delete(stage, true);
                        }
                    }
                }
                return folder;
    }
}
