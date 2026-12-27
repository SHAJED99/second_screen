using System;
using Microsoft.Win32;

// Standalone test. No elevation, display changes or real driver configuration.
class PaneModeCheck {
    static void Require(bool ok) {
        if (!ok) throw new Exception("Unexpected pane configuration");
    }
    static int Main() {
        string name = @"Software\TabBridgeModeTest-" + Guid.NewGuid().ToString("N");
        try {
            using (var root = Registry.CurrentUser.CreateSubKey(name))
            using (var modes = root.CreateSubKey("Modes"))
            using (var history = root.CreateSubKey("History")) {
                var apply = new [] {"--fit-pane","2256","2352"};
                var restore = new [] {"--restore-pane"};
                modes.SetValue("", "1920,1080");
                modes.SetValue("1", "1360,768");
                modes.SetValue("3", "1600,900");
                int calls = 0;
                Func<bool,int> plug = connected => { ++calls; return 0; };
                DisplaySetup.Fit(modes, history, apply, plug);
                Require(calls == 2 && (string)modes.GetValue("1") == "2256,720" &&
                        (string)modes.GetValue("3") == "2352,720");
                DisplaySetup.Fit(modes, history, apply, plug);
                Require(calls == 2);
                DisplaySetup.Fit(modes, history, restore, plug);
                Require(calls == 4 && (string)modes.GetValue("1") == "1360,768" &&
                        (string)modes.GetValue("3") == "1600,900");
                bool failed = false;
                try { DisplaySetup.Fit(modes, history, apply, on => ++calls == 6 ? 1 : 0); }
                catch (Exception) { failed = true; }
                Require(failed && calls == 7 && (string)modes.GetValue("1") == "1360,768" &&
                        (string)modes.GetValue("3") == "1600,900");
                modes.SetValue("1", "1280,960");
                failed = false;
                try { DisplaySetup.Fit(modes, history, apply, plug); }
                catch (Exception) { failed = true; }
                Require(failed && calls == 7 && (string)modes.GetValue("1") == "1280,960");
            }
        } finally {
            Registry.CurrentUser.DeleteSubKeyTree(name, false);
        }
        Console.WriteLine("Mode update, repeat, restore, rollback and custom mode checks passed.");
        return 0;
    }
}
