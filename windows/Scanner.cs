using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Security.Cryptography;
using System.Collections.Generic;
using System.Threading;
using System.Net;

namespace PrivacyWatch;

public record Hit(bool Named=false,bool Pattern=false,bool Pixel=false,bool Script=false,bool Schedule=false,
    bool Report=false,bool Skipped=false,string? Id=null);
public sealed class Scan {
    public DateTime At { get; set; } = DateTime.Now;
    public string Version {get;set;}="Unknown";
    public string DNS {get;set;}="Unavailable";
    public bool Available {get;set;}
    public bool Installed {get;set;}
    public bool? Finch {get;set;}
    public string FinchStatus=>Finch==null?"Unknown":Finch.Value?"Detected":"No match";
    public bool Probe {get;set;}
    public int Files {get;set;}
    public int Skipped {get;set;}
    public int Missing {get;set;}
    public int Pixels {get;set;}
    public int Scripts {get;set;}
    public int Code {get;set;}
    public int Schedules {get;set;}
    public int Reports {get;set;}
    public int Patterns {get;set;}
    public int New {get;set;}
    public DateTime? LastCode {get;set;}
    public DateTime? LastPixel {get;set;}
    public DateTime? LastScript {get;set;}
    public string Summit => Installed ? "Detected" : !Available ? "Unavailable" : Code+Schedules>0 ? "Historical" : Missing+Skipped>0 ? "Incomplete" : "No match";
    public string Fingerprint => Probe ? "Installed match" : !Available ? "Unavailable" : Patterns>0 ? "Cache only" : "No match";
    public bool Review => Finch==true||Installed||Probe||!Available||Missing>0||New>0||DNS!="Block verified";
    public string Summary => $"{At:g}   •   Claude {Version}   •   Finch: {FinchStatus}\nSift DNS: {DNS}   •   Summit: {Summit}   •   Fingerprinting: {Fingerprint}\nPixels: {Pixels}   •   Summit files: {Code}   •   Cached probes: {Patterns}   •   New scripts: {New}\nFiles: {Files:N0}   •   Skipped: {Skipped}   •   Missing folders: {Missing}";
}
public sealed class State {
    public List<Scan> History {get;set;}=new();
    public List<string>? Known {get;set;}
    public string? NamedVersion {get;set;}
    public string? FinchVersion {get;set;}
    public string? ProbeVersion {get;set;}
    public string Record(Result result) {
        var s=result.Row;
        var alerts=new List<string>();
        if(s.Finch==true && FinchVersion!=s.Version) {
            alerts.Add("Umber Finch indicator in Claude "+s.Version);
            FinchVersion=s.Version;
        } else if(s.Finch==false) FinchVersion=null;
        if(s.Available) {
            if(s.Installed && NamedVersion!=s.Version) alerts.Add("Summit markers in Claude "+s.Version);
            if(s.Probe && ProbeVersion!=s.Version) alerts.Add("Possible fingerprinting in Claude "+s.Version);
            NamedVersion=s.Installed?s.Version:null;
            ProbeVersion=s.Probe?s.Version:null;
        }
        if(s.Missing<3) {
            s.New=Known==null?0:result.Ids.Except(Known).Count();
            Known=result.Ids.Concat(Known??new()).Distinct().Take(8192).ToList();
            if(s.New>0) alerts.Add($"New cached script matches: {s.New}");
        }
        History.Insert(0,s);
        if(History.Count>1440)History.RemoveRange(1440,History.Count-1440);
        return string.Join(". ",alerts);
    }
}
public class Result {
    public Scan Row=new();
    public HashSet<string> Ids=new();
    public List<DateTime> Pixels=new(),Code=new();
}
public static class Rule {
    public const string Domain="s-cdn.anthropic.com",Tag="# Claude-Sift-privacy-v1";
    public static readonly string[] Lines={"0.0.0.0 "+Domain+" "+Tag,":: "+Domain+" "+Tag};
    public static string Read(string text) {
        int n=0;
        foreach(var line in text.Split('\n').Select(x=>x.Trim())) {
            if(Lines.Contains(line)) { n++;continue; }
            if(line.Contains(Tag)||line.Split('#')[0].Split((char[]?)null,StringSplitOptions.RemoveEmptyEntries).Any(x=>x.TrimEnd('.').Equals(Domain,StringComparison.OrdinalIgnoreCase)))return "Rule conflict";
        }
        return n==0?"No rule": n==2&&Lines.All(x=>text.Contains(x))?"Rule installed":"Rule conflict";
    }
    public static string Edit(string text,bool enable) {
        var status=Read(text);
        if(status=="Rule conflict")throw new InvalidDataException("A conflicting rule already exists.");
        if(enable==(status=="Rule installed"))return text;
        if(enable)return text+(text.Length==0||text.EndsWith('\n')?"":"\r\n")+string.Join("\r\n",Lines)+"\r\n";
        return string.Join("\n",text.Split('\n').Where(x=>!Lines.Contains(x.Trim())));
    }
    public static string Verify(IEnumerable<IPAddress> addresses) {
        var keys=addresses.ToHashSet();
        return keys.SetEquals(new[]{IPAddress.Any,IPAddress.IPv6Any})?"Block verified":
          keys.Any(x=>!x.Equals(IPAddress.Any)&&!x.Equals(IPAddress.IPv6Any))?"Check DNS":"Rule installed";
    }
}
public class Scanner {
    const int Limit=8388608;
    static readonly string[] Names={"glistening_summit","glisteningSummit","Glistening Summit","SendBrowserReport"};
    static readonly string[] Anchors={"UNMASKED_RENDERER_WEBGL","WEBGL_debug_renderer_info","OfflineAudioContext","toDataURL","getImageData"};
    static bool Has(ReadOnlySpan<char> s,string key)=>s.Contains(key.AsSpan(),StringComparison.Ordinal);
    public static bool Similar(string text) {
        foreach(var anchor in Anchors){
            int start=0,at;
            while((at=text.IndexOf(anchor,start,StringComparison.Ordinal))>=0){
                start=at+anchor.Length;
                var w=text.AsSpan(Math.Max(0,at-4096),Math.Min(text.Length,at+4096)-Math.Max(0,at-4096));
                bool gpu=Has(w,Anchors[0])||Has(w,Anchors[1]), canvas=Has(w,Anchors[3])||Has(w,Anchors[4]),
                    audio=Has(w,Anchors[2])&&Has(w,"startRendering"),
                    device=Has(w,"hardwareConcurrency")||Has(w,"deviceMemory")||Has(w,"getHighEntropyValues"),
                    report=Has(w,"sendBeacon")||Has(w,"fetch(")||Has(w,"XMLHttpRequest")||Has(w,".post(")||Has(w,"browser_report")||Has(w,"device_check_token");
                if((gpu&&canvas||audio&&(gpu||canvas))&&(device||report)||device&&report&&(gpu||canvas||audio))return true;
            }
        }
        return false;
    }
    public static Hit Code(byte[] data){
        var s=Encoding.Latin1.GetString(data);
        bool named=Names.Any(s.Contains),probe=Similar(s);
        return new(named,probe,Script:s.Contains("s-122.js")&&s.Contains("_sift"),
            Report:named&&s.Contains("device_check_token")&&s.Contains("browser_report"),
            Id:named||probe?Convert.ToHexString(SHA256.HashData(data)):null);
    }
    public static Hit Cache(byte[] data){
        int n=data.Length;
        if(n<72||BitConverter.ToUInt64(data,0)!=0xfcfb6d1ba7725c30UL||BitConverter.ToInt32(data,8)!=5||
           BitConverter.ToUInt64(data,n-24)!=0xf4fa6f45970d41d8UL)return new(Skipped:true);
        int keyLen=BitConverter.ToInt32(data,12),metaLen=BitConverter.ToInt32(data,n-8);
        int end=n-24-((data[n-16]&2)!=0?32:0);
        if(keyLen<0||metaLen<0||(long)keyLen+metaLen+48>end)return new(Skipped:true);
        string key=Encoding.UTF8.GetString(data,24,keyLen);
        int idx=key.LastIndexOf("https://",StringComparison.Ordinal);
        if(idx<0||!key.StartsWith("1/")||!Uri.TryCreate(key[idx..],UriKind.Absolute,out var uri))return new();
        if(key.IndexOf('?') is int q && q>=0&&q<idx)return new();
        var host=uri.Host;var path=uri.AbsolutePath;
        string meta=Encoding.Latin1.GetString(data,end-metaLen,metaLen).ToLowerInvariant();
        var body=data.AsSpan(24+keyLen,end-metaLen-keyLen-48);
        if(host==Rule.Domain){
            if(!meta.Contains(" 200"))return new();
            bool pixel=path.StartsWith("/images/")&&path.EndsWith(".gif")&&uri.Query.Contains("bk=")&&meta.Contains("image/gif")&&body.Length>=10&&
               (body.StartsWith("GIF89a"u8)||body.StartsWith("GIF87a"u8))&&BitConverter.ToUInt16(body[6..])==1&&BitConverter.ToUInt16(body[8..])==1;
            return new(Pixel:pixel,Script:path.StartsWith("/js/s-")&&path.EndsWith(".js"));
        }
        if(host is not ("claude.ai" or "assets.claude.ai" or "assets-proxy.anthropic.com")||
           !(path.EndsWith(".js")||path.EndsWith(".mjs")||meta.Contains("text/javascript")||meta.Contains("application/javascript")))return new();
        var enc=meta.Split('\0').FirstOrDefault(v=>v.StartsWith("content-encoding:"))?.Split(':')[1].Trim();
        if(enc is null or "identity"||enc=="dcz"&&(body.IndexOf("function"u8)>=0||body.IndexOf("export"u8)>=0))return Code(body.ToArray());
        if(enc is not ("br" or "gzip" or "zstd"))return new(Skipped:true);
        using var input=new MemoryStream(body.ToArray());
        using Stream stream=enc switch {"br"=>new BrotliStream(input,CompressionMode.Decompress),"gzip"=>new GZipStream(input,CompressionMode.Decompress),_=>new ZstdSharp.DecompressionStream(input)};
        using var output=new MemoryStream();
        byte[] buffer=new byte[32768];int len;
        while((len=stream.Read(buffer))>0){
            if(output.Length+len>Limit)return new(Skipped:true);
            output.Write(buffer,0,len);
        }
        return Code(output.ToArray());
    }
    record Memo(long Size,long Stamp,Hit Value);
    Dictionary<string,Memo> memo=new();
    string? lastPackage;
    bool lastNamed,lastProbe,lastFinch;
    static FileStream Open(string path)=>new(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete);
    static string Identity(string[] paths)=>string.Join("|",paths.Select(p=>{var f=new FileInfo(p);if(f.Length<=0)throw new IOException();return p+":"+f.Length+":"+f.LastWriteTimeUtc.Ticks;}));
    void Package(Scan row,string folder,CancellationToken token){
        if(File.Exists(Path.Combine(folder,"umber-finch.bin")))row.Finch=true;
        string[] paths={Path.Combine(folder,"app.asar"),Path.Combine(folder,"ion-dist.asar")};
        try{
            string id=Identity(paths);
            if(lastPackage!=id){
                bool named=false,probe=false,finch=false;
                byte[] buffer=new byte[1048576];
                foreach(var path in paths){
                    using var stream=Open(path);string tail="";int size;
                    while((size=stream.Read(buffer))>0){
                        token.ThrowIfCancellationRequested();
                        var s=tail+Encoding.Latin1.GetString(buffer,0,size);
                        finch=finch||s.Contains("umber-finch")||s.Contains("umber_finch")||s.Contains("Umber Finch")||s.Contains("umberFinch");
                        named=named||Names.Any(s.Contains);probe=probe||Similar(s);
                        tail=s[Math.Max(0,s.Length-8192)..];
                    }
                }
                if(Identity(paths)!=id)return;
                lastFinch=finch;lastNamed=named;lastProbe=probe;lastPackage=id;
            }
            row.Finch=row.Finch==true||lastFinch;row.Installed=lastNamed;row.Probe=lastProbe;row.Available=true;
        }catch(Exception e) when(e is IOException or UnauthorizedAccessException){}
    }
    static Hit Read(FileInfo f,int kind){
        if(f.Length>Limit||f.Attributes.HasFlag(FileAttributes.ReparsePoint))return new(Skipped:true);
        using var stream=Open(f.FullName);
        var bytes=new byte[(int)f.Length];stream.ReadExactly(bytes);
        if(kind==0)return Cache(bytes);
        if(kind==1)return Code(bytes);
        var s=Encoding.Latin1.GetString(bytes);
        return new(Schedule:s.Contains("glistening_summit.next")||s.Contains("glistening_summit.last"));
    }
    public Result Run(string resources,string version,string profile,CancellationToken token){
        var result=new Result();var s=result.Row;s.Version=version;
        if(!string.IsNullOrEmpty(resources))Package(s,resources,token);
        var fresh=new Dictionary<string,Memo>();
        var dirs=new[]{"Cache/Cache_Data","Shared Dictionary/cache","Local Storage/leveldb"};
        if(!Directory.Exists(Path.Combine(profile,dirs[0])))dirs[0]="Cache.noindex/Cache_Data";
        for(int i=0;i<3;i++){
            if(string.IsNullOrEmpty(profile)){s.Missing++;continue;}
            try{
                var dir=new DirectoryInfo(Path.Combine(profile,dirs[i]));
                foreach(var f in dir.EnumerateFiles()){
                    token.ThrowIfCancellationRequested();
                    if(i==2 ? f.Extension is not (".ldb" or ".log") : !f.Name.EndsWith("_0"))continue;
                    s.Files++;
                    try{
                        var time=f.LastWriteTimeUtc.Ticks;
                        if(!memo.TryGetValue(f.FullName,out var item)||item.Size!=f.Length||item.Stamp!=time)
                            item=new Memo(f.Length,time,Read(f,i));
                        var h=item.Value;var date=f.LastWriteTime;
                        if(h.Skipped){s.Skipped++;continue;}
                        fresh[f.FullName]=item;
                        if(h.Pixel){s.Pixels++;result.Pixels.Add(date);if(s.LastPixel==null||s.LastPixel<date)s.LastPixel=date;}
                        if(h.Named){s.Code++;result.Code.Add(date);if(s.LastCode==null||s.LastCode<date)s.LastCode=date;}
                        if(h.Script){s.Scripts++;if(s.LastScript==null||s.LastScript<date)s.LastScript=date;}
                        if(h.Schedule)s.Schedules++;if(h.Report)s.Reports++;if(h.Pattern)s.Patterns++;
                        if(h.Id!=null&&result.Ids.Count<2048)result.Ids.Add(h.Id);
                    }catch(Exception ex) when(ex is not OperationCanceledException){s.Skipped++;}
                }
            }catch(Exception e) when(e is IOException or UnauthorizedAccessException){s.Missing++;}
        }
        memo=fresh;s.At=DateTime.Now;return result;
    }
}
