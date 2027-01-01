using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Collections.Generic;
using System.Net;
using System.Text;
using System.Text.Json;
using System.Windows;
using Microsoft.Win32;
using static System.Environment;

namespace PrivacyWatch;
static class Desktop {
    public static readonly string Local=GetFolderPath(SpecialFolder.LocalApplicationData);
    public static readonly string Data=Path.Combine(Local,"ClaudePrivacyWatch");
    static readonly string Installed=Path.Combine(Local,"Programs","Claude Privacy Watch","PrivacyWatch.exe");
    static readonly string Hosts=Path.Combine(SystemDirectory,"drivers","etc","hosts");
    static readonly string RunKey=@"Software\Microsoft\Windows\CurrentVersion\Run";
    const string Product="Claude Privacy Watch";
    static readonly string FileName=Path.Combine(Data,"history.json");
    public static bool Startup=>Registry.CurrentUser.OpenSubKey(RunKey)?.GetValue(Product) is string;
    public static void SetStartup(bool enabled) {
        using var key=Registry.CurrentUser.CreateSubKey(RunKey);
        if(enabled)key.SetValue(Product,"\""+ProcessPath+"\" --tray");else key.DeleteValue(Product,false);
    }
    public static bool Install(){
        if(ProcessPath==null||string.Equals(ProcessPath,Installed,StringComparison.OrdinalIgnoreCase))return false;
        var q=MessageBox.Show("Install Claude Privacy Watch 1.6.0 for your Windows account?\n\nYes installs the app and creates a Start menu shortcut. No runs this copy without installing. Cancel exits. Startup and DNS changes are optional.",Product,MessageBoxButton.YesNoCancel,MessageBoxImage.Question);
        if(q!=MessageBoxResult.Yes)return q==MessageBoxResult.Cancel;
        Directory.CreateDirectory(Path.GetDirectoryName(Installed)!);
        File.Copy(ProcessPath,Installed,true);
        dynamic shell=Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell")!)!;
        dynamic link=shell.CreateShortcut(Path.Combine(GetFolderPath(SpecialFolder.Programs),Product+".lnk"));
        link.TargetPath=Installed;link.WorkingDirectory=Path.GetDirectoryName(Installed);link.Save();
        if(Startup) {
            using var key=Registry.CurrentUser.CreateSubKey(RunKey);
            key.SetValue(Product,"\""+Installed+"\" --tray");
        }
        Process.Start(new ProcessStartInfo(Installed){UseShellExecute=true});
        return true;
    }
    public static State Load()=>File.Exists(FileName)?JsonSerializer.Deserialize<State>(File.ReadAllBytes(FileName))??throw new InvalidDataException():new State();
    public static void Save(State state){
        Directory.CreateDirectory(Data);
        File.WriteAllBytes(FileName+".new",JsonSerializer.SerializeToUtf8Bytes(state,new JsonSerializerOptions{IgnoreReadOnlyProperties=true}));
        File.Move(FileName+".new",FileName,true);
    }
    // Only the two constant actions enter this elevated path. Never accept a path or host as input.
    public static void ChangeRule(bool add){
        if(new FileInfo(Hosts).Attributes.HasFlag(FileAttributes.ReparsePoint))throw new IOException("Unexpected hosts link.");
        using var stream=new FileStream(Hosts,FileMode.Open,FileAccess.ReadWrite,FileShare.Read);
        if(stream.Length>4194304)throw new IOException("Hosts file is too large.");
        var before=new byte[stream.Length];stream.ReadExactly(before);
        if(before.Contains((byte)0))throw new IOException("Unsupported hosts encoding.");
        var text=Encoding.Latin1.GetString(before);
        var edited=Rule.Edit(text,add);
        if(text==edited)return;
        var after=Encoding.Latin1.GetBytes(edited);
        using(var backup=new FileStream(Hosts+".PrivacyWatch-"+Guid.NewGuid().ToString("N")+".bak",FileMode.CreateNew,FileAccess.Write))backup.Write(before);
        void Write(byte[] b){stream.Position=0;stream.Write(b);stream.SetLength(b.Length);stream.Flush(true);}
        try{Write(after);}catch{Write(before);throw;}
    }
    public static async Task<string> CheckDns(){
        try{
            var status=Rule.Read(File.ReadAllText(Hosts,Encoding.Latin1));
            if(status!="Rule installed")return status;
            return Rule.Verify(await Dns.GetHostAddressesAsync(Rule.Domain).WaitAsync(TimeSpan.FromSeconds(5)));
        }catch{return "Unavailable";}
    }
    public static async Task ToggleRule(bool add){
        string text=add?"Block s-cdn.anthropic.com for every user of this PC? This may interfere with Claude sign-in.":"Remove the two Privacy Watch entries for s-cdn.anthropic.com?";
        if(MessageBox.Show(text+"\n\nWindows will ask for administrator permission. A hosts file backup will be saved beside the original.",Product,MessageBoxButton.YesNo,MessageBoxImage.Warning,MessageBoxResult.No)!=MessageBoxResult.Yes)return;
        using var p=Process.Start(new ProcessStartInfo(ProcessPath!,add?"--add-rule":"--remove-rule"){UseShellExecute=true,Verb="runas"});
        if(p!=null)await p.WaitForExitAsync();
    }
    static string[] Dirs(string path,string pattern){
        try{return Directory.GetDirectories(path,pattern);}catch{return Array.Empty<string>();}
    }
    public static string Profile(){
        var folders=Dirs(Path.Combine(Local,"Packages"),"*Claude_*").Select(p=>Path.Combine(p,"LocalCache","Roaming","Claude"))
            .Append(Path.Combine(GetFolderPath(SpecialFolder.ApplicationData),"Claude"));
        return folders.Where(Directory.Exists).OrderByDescending(p=>Directory.GetLastWriteTimeUtc(Path.Combine(p,"Cache","Cache_Data"))).FirstOrDefault()??"";
    }
    public static (string path,string version) Package(){
        var candidates=new List<string>();
        foreach(var process in Process.GetProcessesByName("Claude")){
            using(process)try{if(process.MainModule?.FileName is string file)candidates.Add(Path.GetDirectoryName(file)!);}catch{}
        }
        foreach(var root in new[]{Path.Combine(Local,"AnthropicClaude"),Path.Combine(Local,"Claude"),Path.Combine(Local,"Programs","Claude"),Path.Combine(GetFolderPath(SpecialFolder.ProgramFiles),"Claude")}){
            candidates.AddRange(Dirs(root,"app-*").OrderByDescending(x=>System.Version.TryParse(Path.GetFileName(x)[4..],out var v)?v:new System.Version()));candidates.Add(root);
        }
        if(!candidates.Any(x=>File.Exists(Path.Combine(x,"resources","app.asar")))){
            try {
                var ps=Path.Combine(SystemDirectory,@"WindowsPowerShell\v1.0\powershell.exe");
                using var p=Process.Start(new ProcessStartInfo(ps,"-NoProfile -NonInteractive -Command \"Get-AppxPackage -Name '*Claude*' | Select-Object -ExpandProperty InstallLocation\""){CreateNoWindow=true,UseShellExecute=false,RedirectStandardOutput=true});
                if(p!=null&&p.WaitForExit(5000)){
                    foreach(var path in p.StandardOutput.ReadToEnd().Split(new[]{'\r','\n'},StringSplitOptions.RemoveEmptyEntries)){
                        candidates.Add(path);candidates.Add(Path.Combine(path,"app"));
                    }
                }else p?.Kill();
            }catch{}
        }
        foreach(var dir in candidates.Distinct()){
            var resources=Path.Combine(dir,"resources");
            var exe=Path.Combine(dir,"Claude.exe");
            if(File.Exists(Path.Combine(resources,"app.asar"))&&File.Exists(exe))
                return (resources,FileVersionInfo.GetVersionInfo(exe).ProductVersion??"Unknown");
        }
        return ("","Unknown");
    }
    [STAThread] static int Main(string[] args){
        try{
            if(args is ["--add-rule"] or ["--remove-rule"]){ChangeRule(args[0]=="--add-rule");return 0;}
            if(args.Length==0&&Install())return 0;
            using var mutex=new Mutex(true,@"Local\ClaudePrivacyWatchDashboard",out var first);
            if(!first){MessageBox.Show("Privacy Watch is running. Open the blue shield in your notification area.",Product);return 0;}
            var app=new Application();var window=new Dashboard();
            if(args.Contains("--smoke-test")){window.SmokeTest();return 0;}
            if(args.Contains("--tray"))window.ShowActivated=false;
            return app.Run(window);
        }catch(Exception e){
            if(!args.Contains("--smoke-test"))MessageBox.Show(e.Message,Product,MessageBoxButton.OK,MessageBoxImage.Error);
            return 1;
        }
    }
}
