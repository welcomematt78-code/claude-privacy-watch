using System;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Text;
using PrivacyWatch;
static void Check(bool ok){if(!ok)throw new Exception("Assertion failed");}
var root=Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString());
Directory.CreateDirectory(root);
try{
    var scanner=new Scanner();var state=new State();
    var blank=scanner.Run(root,"1",root,default);
    Check(blank.Row.Missing==3&&!blank.Row.Available);
    var cache=Directory.CreateDirectory(Path.Combine(root,"Cache/Cache_Data")).FullName;
    Directory.CreateDirectory(Path.Combine(root,"Shared Dictionary/cache"));
    Directory.CreateDirectory(Path.Combine(root,"Local Storage/leveldb"));
    File.WriteAllText(Path.Combine(root,"app.asar"),"clean");
    File.WriteAllText(Path.Combine(root,"ion-dist.asar"),"clean");
    byte[] Record(string url,byte[] data,string meta){
        var k=Encoding.ASCII.GetBytes("1/0/https://"+url);
        var m=Encoding.ASCII.GetBytes("HTTP/1.1 200 OK\0"+meta+"\0");
        using var ms=new MemoryStream();using var w=new BinaryWriter(ms);
        w.Write(0xfcfb6d1ba7725c30UL);w.Write(5);w.Write(k.Length);w.Write(0L);w.Write(k);w.Write(data);w.Write(new byte[24]);
        w.Write(m);w.Write(0xf4fa6f45970d41d8UL);w.Write(0L);w.Write(m.Length);w.Write(0);return ms.ToArray();
    }
    var script="deviceMemory getImageData sendBeacon"u8.ToArray();
    Check(!Scanner.Similar("getImageData fetch("));
    Check(!Scanner.Similar("toDataURL"+new string(' ',8500)+"hardwareConcurrency sendBeacon"));
    foreach(var kind in new[]{"gzip","br","zstd"}){
        using var ms=new MemoryStream();
        using(Stream z=kind=="br"?new BrotliStream(ms,CompressionLevel.Fastest,true):kind=="gzip"?new GZipStream(ms,CompressionLevel.Fastest,true):new ZstdSharp.CompressionStream(ms,leaveOpen:true)){z.Write(script);}
        Check(Scanner.Cache(Record("claude.ai/demo.js",ms.ToArray(),"content-encoding: "+kind)).Pattern);
    }
    Check(Scanner.Cache(Record("s-cdn.anthropic.com/images/a.gif?bk=x","GIF89a\u0001\0\u0001\0"u8.ToArray(),"image/gif")).Pixel);
    Check(!Scanner.Cache(Record("example.org/demo.js",script,"")).Pattern);
    Check(Scanner.Cache(new byte[72]).Skipped);
    File.WriteAllBytes(Path.Combine(cache,"a_0"),Record("assets.claude.ai/demo.mjs",script,""));
    var initial=scanner.Run(root,"1",root,default);
    Check(initial.Row.Patterns==1&&initial.Row.Available&&state.Record(initial)=="");
    File.WriteAllBytes(Path.Combine(cache,"b_0"),Record("claude.ai/x.js","glistening_summit browser_report device_check_token"u8.ToArray(),""));
    var changed=scanner.Run(root,"1",root,default);
    Check(changed.Row.Summit=="Historical"&&changed.Row.Reports==1&&state.Record(changed)!=""&&changed.Row.New==1);
    File.WriteAllText(Path.Combine(root,"app.asar"),new string(' ',1048571)+"glisteningSummit deviceMemory getImageData sendBeacon");
    var hit=scanner.Run(root,"2",root,default);
    Check(hit.Row.Installed&&hit.Row.Probe&&state.Record(hit)!="");
    var restored=System.Text.Json.JsonSerializer.Deserialize<State>(System.Text.Json.JsonSerializer.Serialize(state))!;
    Check(restored.Record(scanner.Run(root,"2",root,default))=="");
    File.WriteAllText(Path.Combine(root,"app.asar"),new string(' ',1048572)+"umber-finch");
    var finch=scanner.Run(root,"2.0.1",root,default);
    Check(finch.Row.Finch==true&&state.Record(finch).Contains("Umber Finch"));
    Check(!state.Record(finch).Contains("Umber Finch"));
    File.WriteAllText(Path.Combine(root,"app.asar"),"clean");
    Check(scanner.Run(root,"2.0.1",root,default).Row.Finch==false);
    File.WriteAllText(Path.Combine(root,"umber-finch.bin"),"fixture");
    Check(scanner.Run(root,"2.0.1",root,default).Row.Finch==true);
    var archive=new Evidence(Path.Combine(root,"archive"));
    archive.Setup(Enumerable.Repeat(new Scan{Version="=private",DNS="private"},1440));
    archive.Setup(Array.Empty<Scan>());
    archive.Append(finch.Row);
    var logs=Directory.CreateDirectory(Path.Combine(root,"logs")).FullName;
    string update="2026-12-01 11:12:13 [info] [updater] Previous update install succeeded (1.2.3 -> 1.2.4)";
    File.WriteAllLines(Path.Combine(logs,"main1.log"),new[]{update,update,update+" private"});
    archive.Import(root);
    var csv=Path.Combine(root,"out.csv");
    archive.Export(csv);
    Check(File.ReadAllLines(csv).Length==1443&&!File.ReadAllText(csv).Contains("private"));
    Check(File.ReadAllText(csv).Contains("1.2.4,1.2.3")&&File.ReadAllText(csv).Contains(",Detected,"));
    archive.Clear();
    archive.Export(csv);
    Check(File.ReadAllLines(csv).Length==1);
    Console.WriteLine("PASS Umber Finch, migration, archive, update import, redaction and clearing");
    string old="# local\r\n127.0.0.1 localhost\r\n",add=Rule.Edit(old,true);
    Check(Rule.Read(add)=="Rule installed"&&Rule.Edit(add,false)==old&&Rule.Edit(add,true)==add);
    Check(Rule.Read(add+"127.0.0.1 "+Rule.Domain)=="Rule conflict");
    Check(Rule.Verify(new[]{IPAddress.Any,IPAddress.IPv6Any})=="Block verified");
    Console.WriteLine("PASS scanner, packages, compression, baseline, alerts, history, hosts round trip and DNS");
    if(args.Length==2){
        var real=scanner.Run(args[0],"local",args[1],default).Row;
        Console.WriteLine($"Cross-check: {real.Summary}");
    }
}finally{Directory.Delete(root,true);}
