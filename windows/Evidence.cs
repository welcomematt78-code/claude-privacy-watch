using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Text.Json;

namespace PrivacyWatch;

public sealed class Evidence(string folder) {
    static string VersionOnly(string value) =>
        Regex.IsMatch(value,@"\A[0-9]{1,8}(\.[0-9]{1,8}){1,3}\z") ? value : "Unknown";
    static readonly Regex Update=new(@"\A([0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}) \[info\] \[updater\] Previous update install succeeded \(([0-9.]+) -> ([0-9.]+)\)\z");
    string Daily(DateTime date)=>Path.Combine(folder,date.ToUniversalTime().ToString("yyyy-MM-dd",System.Globalization.CultureInfo.InvariantCulture)+".jsonl");
    string Legacy=>Path.Combine(folder,"legacy.jsonl");
    string Updates=>Path.Combine(folder,"updates.txt");
    public string[] Events {get;private set;}=Array.Empty<string>();
    static readonly JsonSerializerOptions Options=new(){IgnoreReadOnlyProperties=true};
    static string Encode(Scan s){
        var copy=JsonSerializer.Deserialize<Scan>(JsonSerializer.Serialize(s,Options))!;
        copy.Version=VersionOnly(copy.Version);
        if(copy.DNS is not ("Block verified" or "Check DNS" or "No rule" or "Rule installed" or "Rule conflict"))
            copy.DNS="Unavailable";
        return JsonSerializer.Serialize(copy,Options);
    }
    public void Setup(IEnumerable<Scan> history){
        Directory.CreateDirectory(folder);
        if(!File.Exists(Legacy)){
            File.WriteAllLines(Legacy+".new",history.Reverse().Select(Encode));
            File.Move(Legacy+".new",Legacy);
        }
        if(File.Exists(Updates))Events=File.ReadAllLines(Updates).Where(s=>Update.IsMatch(s)).ToArray();
    }
    public void Import(string profile){
        var events=new SortedSet<string>(Events,StringComparer.Ordinal);
        if(profile.Length>0)for(int i=0;i<10;i++){
            var path=Path.Combine(profile,"logs",i==0?"main.log":$"main{i}.log");
            var f=new FileInfo(path);
            if(!f.Exists||f.Length>16777216||f.Attributes.HasFlag(FileAttributes.ReparsePoint))continue;
            using var stream=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete);
            using var input=new StreamReader(stream);
            while(input.ReadLine() is string line){
                if(line.Length<180&&Update.IsMatch(line))events.Add(line);
            }
        }
        Events=events.ToArray();
        File.WriteAllLines(Updates+".new",Events);
        File.Move(Updates+".new",Updates,true);
    }
    public void Append(Scan s)=>File.AppendAllText(Daily(s.At),Encode(s)+"\n");
    IEnumerable<string> Scans()=>Directory.EnumerateFiles(folder,"*.jsonl")
        .Where(p=>Regex.IsMatch(Path.GetFileName(p),@"\A(legacy|[0-9]{4}-[0-9]{2}-[0-9]{2})\.jsonl\z")).OrderBy(p=>p);
    public void Clear(){
        foreach(var p in Scans().ToList())File.Delete(p);
        File.Delete(Updates);
        Events=Array.Empty<string>();
        Setup(Array.Empty<Scan>());
    }
    public void Export(string path){
        if(Path.GetFullPath(path).StartsWith(Path.GetFullPath(folder)+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))
            throw new IOException("Choose a destination outside the archive.");
        var temp=path+"."+Guid.NewGuid().ToString("N");
        try{
            using(var output=new StreamWriter(temp)){
                output.WriteLine("event,time,claude_version,previous_version,umber_finch,sift_pixels,summit,summit_files,app_probe,cache_probes,new_scripts,files,skipped,missing,dns");
                foreach(var e in Events){
                    var m=Update.Match(e);
                    if(m.Success)output.WriteLine($"update,{m.Groups[1]},{VersionOnly(m.Groups[3].Value)},{VersionOnly(m.Groups[2].Value)}"+new string(',',11));
                }
                foreach(var file in Scans()){
                    if(File.GetAttributes(file).HasFlag(FileAttributes.ReparsePoint))throw new IOException("Unexpected link.");
                    foreach(var line in File.ReadLines(file)){
                        var s=JsonSerializer.Deserialize<Scan>(Encode(JsonSerializer.Deserialize<Scan>(line)!))!;
                        var probe=!s.Available?"Unknown":s.Probe?"Match":"Clear";
                        output.WriteLine(FormattableString.Invariant($"scan,{s.At.ToUniversalTime():O},{s.Version},,{s.FinchStatus},{s.Pixels},{s.Summit},{s.Code},{probe},{s.Patterns},{s.New},{s.Files},{s.Skipped},{s.Missing},{s.DNS}"));
                    }
                }
            }
            File.Move(temp,path,true);
        }finally{File.Delete(temp);}
    }
}
