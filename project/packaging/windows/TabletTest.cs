using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Collections.Generic;
using System.Text.RegularExpressions;
class TabletTest {
 static string engine;
 static readonly List<string> report = new List<string>();
 static void Log(string line){lock(report){report.Add(line);Console.WriteLine(line);}}
 static ProcessStartInfo Start(string exe,string args) {
  return new ProcessStartInfo(Path.Combine(engine,exe),args){WorkingDirectory=engine,UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true};
 }
 static string Query(string exe,string args){
  using(var p=Process.Start(Start(exe,args))){
   var read=p.StandardOutput.ReadToEndAsync();
   if(!p.WaitForExit(12000)||p.ExitCode!=0)throw new Exception("Check failed: "+exe);
   return read.Result.Trim();
  }
 }
 static string Displays(){return Query("TabBridge.exe","--list-displays");}
 static bool Busy(){return Query("adb.exe","forward --list").Contains("localabstract:tabbridge_");}
 static volatile int frames;
 static bool interrupted;
 static void Record(string s){
  if(s==null)return;
  if(Regex.IsMatch(s,@"^STATS [\d. ]+$")){Log(s);frames++;}
  else if(s.StartsWith("TabBridge:") || s.StartsWith("VIEWPORT ") || s.StartsWith("RETRY ") || s.Contains(" fps -> ")) Log(s.Split('\r')[0].Substring(0,Math.Min(s.Split('\r')[0].Length,180)));
 }
 static void Run(string baseline, int height,int fps){
  string dir=Path.Combine(Path.GetTempPath(),"TabBridgeTest-"+Guid.NewGuid().ToString("N"));
  Directory.CreateDirectory(dir);
  string marker=Path.Combine(dir,"safe-area");
  File.WriteAllText(marker,"");
  frames=0;
  Log("MttVDD Extend "+height+"p "+fps+" FPS, safe area on");
  var start=Start("TabBridge.exe","--ui --session \""+dir+"\" "+Process.GetCurrentProcess().Id+" --mtt --scale=200 --fps "+fps+" --height "+height);
  start.EnvironmentVariables["PYTHONUNBUFFERED"]="1";
  using(var p=new Process{StartInfo=start}){
   p.OutputDataReceived+=(sender,e)=>Record(e.Data);
   try{
    p.Start();p.BeginOutputReadLine();
    for(int i=0;i<180 && frames<4 && !p.HasExited;i++)Thread.Sleep(200);
    if(frames>=4 && height==720){
     Log("Safe area off");
     File.Delete(marker);
     Thread.Sleep(3500);
     File.WriteAllText(marker,"");
     Log("Safe area on. Try split screen now.");
     for(int i=0;i<150 && !p.HasExited;i++)Thread.Sleep(200);
    }
    interrupted=p.HasExited;
   }finally{
    File.Delete(marker);Directory.Delete(dir);
   }
   if(!p.WaitForExit(18000))throw new Exception("Sender still running. Check tablet.");
   p.WaitForExit();
  }
  bool clean=Displays()==baseline && !Busy();
  Log("Display and USB cleanup: "+clean);
  if(!clean)throw new Exception("Cleanup failed.");
  if(interrupted||frames<4) {
   Log("FAILED "+height+"p startup or interrupted stream.");
   string logs=Query("adb.exe","-d logcat -d -t 100 -s TabBridgeViewer:V");
   foreach(var line in logs.Split('\n').Where(l=>l.Contains("Exception")||l.Contains("Retrying AVC")||l.Contains("First frame")||l.Contains("New desktop size")).Take(12))Log(line.Trim());
  } else Log("Streaming verified at requested preset "+height+"p.");
 }
 static int Main(string[] args){
  if(args.Length==1 && args[0]=="--test"){
   Record("STATS 1600 720 59.2 5.0 13");Record("unrelated");
   return frames==1 && report.Count==1 ? 0:1;
  }
  try{
   engine=AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
   string serial=Environment.GetEnvironmentVariable("TABBRIDGE_TEST_SERIAL");
   if(String.IsNullOrEmpty(serial)||Query("adb.exe","-d get-serialno")!=serial)throw new Exception("Set TABBRIDGE_TEST_SERIAL and connect only the expected tablet by USB.");
   if(Busy())throw new Exception("Disconnect the active TabBridge session first.");
   var baseline=Displays();
   if(baseline.Contains(" extended "))throw new Exception("Extra display already active. Test stopped.");
   Log("Tablet verified. Build "+Directory.GetParent(engine).Name);
   var profile=@"C:\VirtualDisplayDriver\vdd_settings.xml";
   if(!File.ReadAllText(profile).Contains("TabBridge MttVDD profile v1")){
    var setup=new ProcessStartInfo(Path.Combine(engine,"DisplaySetup.exe"),"--repair-mtt"){UseShellExecute=true,Verb="runas"};
    using(var proc=Process.Start(setup)){
     proc.WaitForExit();
     if(proc.ExitCode!=0)throw new Exception("Profile repair cancelled or failed.");
    }
    Thread.Sleep(4000);
   }
   var ready=Query("TabBridge.exe","--prepare-repaired-mtt");
   Log(ready);
   if(!Regex.IsMatch(ready,@"MttVDD modes: [1-9]\d+"))throw new Exception("Windows has not exposed the new modes.");
   baseline=Displays();
   Run(baseline,1080,60);
   Thread.Sleep(2000);
   Run(baseline,720,60);
   Log("Completed both tests.");
  }catch(Exception e){Log("Stopped: "+e.Message);}
  string path=Path.Combine(Path.GetTempPath(),"TabBridge-Tablet-"+DateTime.Now.ToString("yyyyMMdd-HHmmss")+".txt");
  File.WriteAllLines(path,report);
  Console.WriteLine("Local report: "+path);
  Console.WriteLine("Press Enter to close.");Console.ReadLine();return 0;
 }
}
