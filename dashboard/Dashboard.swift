import SwiftUI
import AppKit

private func rgb(_ h:Int) -> Color {
    Color(red:Double(h>>16)/255,green:Double((h>>8)&255)/255,blue:Double(h&255)/255)
}
private let ink = rgb(0x142F35), slate = rgb(0x53696F), ocean = rgb(0x006C5D)
private let violet = rgb(0x6555B5), blue = rgb(0x3262A5), amber = rgb(0xA0510C)
private let page = rgb(0xF5F8F8), line = rgb(0xDFE7E7), mint = rgb(0x83F3CC)
private let titles = ["Overview","Findings","Scan history","Field guide"]
private let symbols = ["square.grid.2x2","scope","clock.arrow.circlepath","book"]
private let checks = ["Sift DNS","Glistening Summit","Fingerprinting"]
private let glyphs = ["shield.lefthalf.filled","mountain.2","touchid"]
private let colors = [ocean,violet,blue]
private func stamp(_ ns:Int64)->String {
    ns == 0 ? "None found" : Date(timeIntervalSince1970:Double(ns)/1e9).formatted(date:.abbreviated,time:.shortened)
}

private extension View {
    func panel(_ inset:CGFloat = 20) -> some View {
        padding(inset).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(line))
            .shadow(color:ink.opacity(0.025),radius:4,y:2)
    }
}
private struct Press:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.64 : 1)
    }
}
private struct Ridge:View {
    var body:some View {
        Canvas { ctx,size in
            let w=size.width,h=size.height
            for i in 0..<86 {
                let x = CGFloat((i*317)%899)/900, y = CGFloat((i*79)%149)/150
                ctx.fill(Path(ellipseIn:CGRect(x:x*w,y:y*h,width:1.5,height:1.5)),with:.color(mint.opacity(0.3)))
            }
            for i in 0...48 {
                let k = Double(i)/48
                var path = Path()
                for j in 0...210 {
                    let x=Double(j)/210
                    let peak = exp(-pow((x-0.675-0.19*k)/0.166,2))
                    let wave = sin(x*11+k*5)*0.09 + cos(x*19-k*4)*0.041
                    let y=0.59 + 0.74*k - peak*(0.43-0.23*k) + wave
                    let p=CGPoint(x:x*w,y:y*h)
                    if j==0 { path.move(to:p) } else { path.addLine(to:p) }
                }
                ctx.stroke(path,with:.color(mint.opacity(0.68-0.44*k)),lineWidth:0.85)
            }
            let p=CGPoint(x:w*0.664,y:h*0.281)
            for r:CGFloat in [24,13,5] {
                let circle=Path(ellipseIn:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2))
                ctx.fill(circle,with:.color(mint.opacity(r==5 ? 1:0.10)))
                ctx.stroke(circle,with:.color(mint.opacity(0.38)),lineWidth:1)
            }
        }.mask(LinearGradient(colors:[.clear,.white,.white],startPoint:.leading,endPoint:.trailing)).accessibilityHidden(true)
    }
}
struct Dashboard:View {
    @ObservedObject var m:Monitor
    @State private var focus=0
    @State private var filter=0
    @State private var selected:Date?
    @State private var copied=false
    @State private var hovered:Int?
    private var t:Totals? { m.current?.totals }
    private var installed:Bool { m.package.finch == true || m.package.pattern || m.summitState == .current }
    private var newCount:Int { m.history.first?.newScripts ?? 0 }
    private var status:String {
        if m.paused { return "Monitoring paused" }
        if m.issue != nil { return "Scan needs attention" }
        if installed { return "Review installed code" }
        if m.current == nil { return "Checking this Mac…" }
        if m.package.markers == nil { return "App check unavailable" }
        if newCount>0 { return "New cached matches" }
        if m.protection != .verified { return "Review Sift DNS" }
        if t?.missing != 0 { return "Partial scan" }
        return "No installed matches"
    }
    private var explanation:String {
        if m.paused { return "Resume scans to check for changes." }
        if let issue=m.issue { return issue }
        if installed { return "Review installed indicators in Scan history. Execution is unconfirmed." }
        if m.current == nil { return "Reading the installed app and local cache." }
        if m.package.markers == nil { return "Check that Claude is in Applications." }
        if newCount>0 { return "The latest scan found \(newCount) new matching scripts." }
        if m.protection != .verified { return "The local resolver check returned “\(m.protection.rawValue)”." }
        if t?.missing != 0 { return "Some Claude folders could not be checked." }
        return m.summitState == .historical || (t?.patterns ?? 0)>0 ? "Only local cache or storage traces were found." : "No known indicators in the files checked."
    }
    var body:some View {
        HStack(spacing:0) {
            sidebar
            Rectangle().fill(line).frame(width:1)
            VStack(spacing:18) {
                HStack(spacing:14) {
                    Text(titles[m.tab]).font(.system(size:27,weight:.bold)).tracking(-0.6)
                    Spacer()
                    Text(m.current.map {"Last scan  " + $0.date.formatted(date:.omitted,time:.standard)} ?? "Waiting for scan")
                        .monospacedDigit().foregroundStyle(slate).font(.system(size:12))
                    Button { if m.paused { m.toggle() } else { m.scan() } } label:{
                        Label(m.paused ? "Resume" : m.busy ? "Scanning…" : "Scan now",systemImage:m.paused ? "play.fill":"arrow.clockwise")
                            .fontWeight(.semibold).padding(.horizontal,16).frame(height:36).foregroundStyle(.white)
                            .background(ocean,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(Press()).disabled(m.busy).keyboardShortcut("r")
                }
                if m.tab != 0,let issue=m.issue { Label(issue,systemImage:"exclamationmark.triangle").foregroundStyle(amber) }
                if m.tab == 2 { history }
                else {
                    ScrollView {
                        Group {
                            if m.tab==0 { overview }
                            else if m.tab==1 { findings }
                            else { guide }
                        }.padding(2)
                    }.id(m.tab).scrollIndicators(.automatic)
                }
            }.padding(.horizontal,26).padding(.top,36).padding(.bottom,18)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top).background(page)
        }.ignoresSafeArea().foregroundStyle(ink).font(.system(size:13)).tint(ocean).environment(\.colorScheme,.light)
    }
    var sidebar:some View {
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:9) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:40,height:40)
                VStack(alignment:.leading,spacing:1) {
                    Text("Privacy Watch").font(.system(size:16,weight:.bold))
                    Text("Claude Desktop").font(.system(size:12)).foregroundStyle(slate)
                }
            }.padding(.leading,3).padding(.bottom,31)
            ForEach(0..<4,id:\.self) { i in
                Button { m.tab=i } label:{
                    HStack(spacing:12) {
                        Image(systemName:symbols[i]).font(.system(size:16)).frame(width:19)
                        Text(titles[i]).fontWeight(m.tab==i ? .semibold:.medium)
                        Spacer()
                        if i==1 && installed { Image(systemName:"exclamationmark.circle.fill").foregroundStyle(amber) }
                    }.padding(.horizontal,13).frame(height:40)
                    .foregroundStyle(m.tab==i ? ocean:slate)
                    .background(m.tab==i ? rgb(0xDCF2EB):hovered==i ? page:.clear,in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(Press()).onHover { hovered=$0 ? i:nil }
            }
            Spacer()
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Circle().fill(m.paused || m.issue != nil ? amber:ocean).frame(width:8,height:8)
                    Text(m.status).fontWeight(.semibold)
                    Spacer()
                    Button { m.toggle() } label:{
                        Image(systemName:m.paused ? "play.fill":"pause.fill").frame(width:26,height:26).background(.white,in:Circle())
                    }.buttonStyle(Press()).help(m.paused ? "Resume scans":"Pause scans").accessibilityLabel(m.paused ? "Resume scans":"Pause scans")
                }
                TimelineView(.periodic(from:.now,by:1)) { clock in
                    let left=max(0,Int(ceil(m.next.timeIntervalSince(clock.date))))
                    ProgressView(value:m.paused || m.busy ? 0 : Double(max(0,60-left)),total:60).progressViewStyle(.linear)
                    Text(m.paused ? "Automatic scans off" : m.busy ? "Checking this Mac…" : "Next scan in \(left)s").monospacedDigit().foregroundStyle(slate).font(.system(size:12))
                }
            }.padding(13).background(page,in:RoundedRectangle(cornerRadius:13))
            Button { NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Notifications-Settings.extension")!) } label:{
                Label(m.alertMode,systemImage:"bell").font(.system(size:12))
            }.buttonStyle(Press()).help("Open notification settings").padding(.vertical,12).padding(.leading,8)
            Divider()
            Text("Local only   ·   v1.6.0").font(.system(size:11,weight:.medium)).padding(.leading,9).padding(.top,10)
        }.frame(width:173).padding(.horizontal,14).padding(.top,46).padding(.bottom,21).foregroundStyle(slate).background(.white)
    }
    var overview:some View {
        VStack(spacing:16) {
            VStack(alignment:.leading,spacing:10) {
                HStack(spacing:7) {
                    Image(systemName:"desktopcomputer")
                    Text("CLAUDE  " + m.package.version.uppercased()).tracking(1.2)
                }.font(.system(size:11,weight:.semibold)).foregroundStyle(mint)
                Text(status).font(.system(size:30,weight:.semibold)).tracking(-0.6).minimumScaleFactor(0.8).lineLimit(1)
                Text(explanation).foregroundStyle(.white.opacity(0.86)).fixedSize(horizontal:false,vertical:true)
            }.foregroundStyle(.white).padding(.leading,26).padding(.vertical,21).padding(.trailing,280)
            .frame(maxWidth:.infinity,alignment:.leading).frame(minHeight:144)
            .background(alignment:.trailing){ Ridge().containerRelativeFrame(.horizontal) { width,_ in width*0.53 } }
            .background(LinearGradient(colors:[rgb(0x0B3037),rgb(0x0D534F),rgb(0x075E56)],startPoint:.leading,endPoint:.trailing))
            .clipShape(RoundedRectangle(cornerRadius:18))
            HStack(spacing:14) {
                ForEach(0..<3,id:\.self) { i in
                    Button { focus=i; m.tab=1 } label:{
                        VStack(alignment:.leading,spacing:11) {
                            HStack(spacing:9) {
                                Image(systemName:glyphs[i]).font(.system(size:16,weight:.medium)).foregroundStyle(colors[i]).frame(width:31,height:31).background(colors[i].opacity(0.09),in:RoundedRectangle(cornerRadius:9))
                                Text(checks[i]).fontWeight(.semibold).lineLimit(1).minimumScaleFactor(0.83)
                                Spacer(minLength:1)
                                Image(systemName:"chevron.right").font(.caption).foregroundStyle(slate)
                            }
                            Text(value(i)).font(.system(size:21,weight:.semibold)).minimumScaleFactor(0.75).lineLimit(1).foregroundStyle(accent(i))
                            Text(caption(i)).foregroundStyle(slate).font(.system(size:12)).lineLimit(1).minimumScaleFactor(0.8)
                        }.panel(16).overlay(RoundedRectangle(cornerRadius:16).strokeBorder(hovered==10+i ? colors[i]:.clear))
                    }.buttonStyle(Press()).onHover { hovered=$0 ? i+10:nil }.help("Inspect "+checks[i])
                }
            }
            if let t {
                HStack(alignment:.top,spacing:14) {
                    Activity(t:t).frame(maxWidth:.infinity).frame(height:207).panel(18)
                    VStack(alignment:.leading,spacing:13) {
                        Text("Scan coverage").font(.system(size:16,weight:.semibold))
                        Text(t.count.formatted()).font(.system(size:29,weight:.semibold,design:.rounded))
                        Text("files reviewed").foregroundStyle(slate).padding(.top,-10)
                        Divider()
                        pair("Skipped",String(t.skipped))
                        pair("Folders available","\(3-t.missing) of 3")
                        Spacer(minLength:0)
                        Button("About coverage  →"){ m.tab=3 }.buttonStyle(Press()).foregroundStyle(ocean).fontWeight(.medium)
                    }.frame(width:188,height:207).padding(18).background(.white,in:RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).strokeBorder(line))
                }
                let recent = m.history.filter { Calendar.current.isDateInToday($0.date) }
                let count = recent.reduce(0){ $0 + ($1.newScripts ?? 0) }
                Button { filter=0; selected=nil; m.tab=2 } label:{
                    HStack(spacing:14) {
                        Image(systemName:"clock.arrow.circlepath").font(.system(size:18)).foregroundStyle(ocean)
                        VStack(alignment:.leading,spacing:5) {
                            Text("Today’s scan history").fontWeight(.semibold)
                            Text("\(recent.count) saved scan" + (recent.count==1 ? "":"s") + "   ·   \(count) new script match" + (count==1 ? "":"es")).foregroundStyle(slate).font(.system(size:12))
                        }
                        Spacer()
                        Text("View history  →").foregroundStyle(ocean).fontWeight(.medium)
                    }.panel(17)
                }.buttonStyle(Press())
            } else if m.busy { ProgressView("Reading local files…").padding(24) }
        }
    }
    func value(_ i:Int)->String {
        if i==0 { return t == nil ? "Waiting" : m.protection == .verified ? "Block verified":m.protection.rawValue }
        if m.package.markers == nil { return "Unavailable" }
        if i==1 { return m.summitState.rawValue }
        if m.package.pattern { return "Installed match" }
        guard let t else { return "Checking…" }
        return t.patterns>0 ? "Cache only" : "No match"
    }
    func accent(_ i:Int)->Color {
        if i==0 { return m.protection == .verified ? ocean:amber }
        if m.package.markers == nil || (i==1 ? m.summitState == .current : m.package.pattern) { return amber }
        return colors[i]
    }
    func caption(_ i:Int)->String {
        guard let t else { return "Awaiting scan" }
        if i==0 { return "\(t.pixels) cached pixel responses" }
        if i==1 { return "\(t.summit) cached code files" }
        return "\(t.patterns) cached " + (t.patterns==1 ? "file":"files") + " with possible probes"
    }
    func pair(_ name:String,_ value:String)->some View {
        HStack { Text(name).foregroundStyle(slate); Spacer(); Text(value).fontWeight(.medium).monospacedDigit().textSelection(.enabled) }
    }
    var findings:some View {
        VStack(alignment:.leading,spacing:16) {
            Picker("Check",selection:$focus) {
                ForEach(0..<3,id:\.self){ Text(checks[$0]).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Image(systemName:glyphs[focus]).foregroundStyle(colors[focus])
                    Text(checks[focus]).font(.title2.bold())
                    Spacer()
                    Text(value(focus)).font(.headline).foregroundStyle(accent(focus))
                }
                Divider()
                if let t {
                    if focus==0 {
                        pair("Domain","s-cdn.anthropic.com")
                        pair("System resolver",m.protection.rawValue)
                        pair("Cached pixel responses",String(t.pixels))
                        pair("Last pixel file change",stamp(t.latest))
                        pair("Scripts or loaders",String(t.scripts))
                        pair("Last script change",stamp(t.latest_script))
                    } else {
                        pair("Claude version",m.package.version)
                        if focus==1 {
                            pair("Installed markers",m.package.markers.map { $0.isEmpty ? "None found":$0.joined(separator:", ") } ?? "Unavailable")
                            pair("Cached code files",String(t.summit))
                            pair("Files with reporting markers",String(t.reports))
                            pair("Schedule traces",String(t.schedules))
                            pair("Latest cache change",stamp(t.latest_sum))
                        } else {
                            pair("Installed pattern",m.package.markers == nil ? "Unavailable":m.package.pattern ? "Detected":"None found")
                            pair("Cached files with possible probes",String(t.patterns))
                            pair("New scripts across all checks",String(newCount))
                            let last=m.history.first { ($0.newScripts ?? 0)>0 }
                            pair("Last new script match",last?.date.formatted() ?? "None in saved history")
                        }
                    }
                } else { Text("Waiting for a completed scan.") }
            }.panel()
            VStack(alignment:.leading,spacing:14) {
                note("How to read this result",[
                    "A verified DNS block means the Mac resolved this host only to the expected sink addresses. Cached pixels can predate the rule. Counts cannot tell you how many connections were blocked.",
                    "Historical means the installed archives have no known markers and local traces remain. A detected name in installed code warrants review. Neither result proves execution.",
                    "Nearby graphics, audio, device and reporting operations can indicate fingerprinting. Legitimate graphics code can also match. A cached file may be old, and its presence cannot confirm a transmission."
                ][focus])
                Button("Review scan history  →"){filter=0;m.tab=2}.buttonStyle(Press()).foregroundStyle(ocean)
            }.panel()
        }
    }
    func review(_ r:Record)->Bool {
        r.finch == true || r.protection != .verified || r.summitState == .current || r.summitState == .unknown || r.packageProbe == true || (r.newScripts ?? 0)>0 || r.missing>0
    }
    @State private var showUpdates = false
    var history:some View {
        let rows=m.history.filter { filter==0 || (filter==1 ? review($0):($0.newScripts ?? 0)>0) }
        let row=rows.first { $0.date==selected } ?? rows.first
        return VStack(alignment:.leading,spacing:14) {
            HStack {
                Picker("Filter",selection:$filter) {
                    Text("All scans").tag(0); Text("For review").tag(1); Text("New scripts").tag(2)
                }.pickerStyle(.segmented).labelsHidden().frame(width:310)
                Text(rows.count==1 ? "1 scan":"\(rows.count) scans").foregroundStyle(slate)
                Spacer()
                Button("Clear history…"){m.confirm=true}
                    .confirmationDialog("Clear saved scans?",isPresented:$m.confirm) {
                        Button("Clear history",role:.destructive){m.clearHistory(); selected=nil}
                        Button("Cancel",role:.cancel){}
                    } message:{Text("Deletes recent scans and the local archive. Claude logs and exported copies remain. Updates can be imported again.")}
            }
            HStack {
                VStack(alignment:.leading) {
                    Text("Umber Finch  ·  " + (m.package.finch.map { $0 ? "Detected":"No match" } ?? "Unavailable")).font(.headline)
                    Text(m.archiveStatus).font(.caption)
                }
                Spacer()
                Button("Updates (\(m.installs.count))") { showUpdates = true }
                    .sheet(isPresented:$showUpdates) {
                        VStack(alignment:.leading,spacing:14) {
                            Text("Claude update history").font(.title2.bold())
                            Text("Successful updates found in local logs. Installation alone cannot establish execution.")
                            List(m.installs.reversed(),id:\.self) { item in
                                let f = item.components(separatedBy:",")
                                if f.count == 15 { Text(f[1]+"     "+f[3]+"  →  "+f[2]).monospacedDigit() }
                            }.overlay { if m.installs.isEmpty { Text("No supported update entries found") } }
                            Button("Done"){showUpdates=false}.keyboardShortcut(.defaultAction)
                        }.padding(22).frame(width:560,height:420)
                    }
                Button("Export redacted CSV…"){m.exportReport()}
            }.panel(12)
            Table(rows,selection:$selected) {
                TableColumn("Scan time"){Text($0.date.formatted(date:.numeric,time:.standard))}.width(min:150)
                TableColumn("Sift DNS"){Text($0.protection.rawValue)}.width(min:120)
                TableColumn("Summit"){Text($0.summitState?.rawValue ?? "Legacy")}.width(87)
                TableColumn("App probe"){Text($0.packageProbe.map{$0 ? "Match":"Clear"} ?? "—")}.width(78)
                TableColumn("New scripts"){Text($0.newScripts?.formatted() ?? "—")}.width(84)
            }.overlay { if rows.isEmpty { ContentUnavailableView("No matching scans",systemImage:"clock") } }
            if let r=row {
                let summary="\(r.date.formatted(date:.abbreviated,time:.standard))  ·  Claude \(r.claudeVersion ?? "unknown")\nSift DNS: \(r.protection.rawValue)  ·  Summit: \(r.summitState?.rawValue ?? "Legacy")  ·  Finch: \(r.finch.map{$0 ? "Detected":"No match"} ?? "Unknown")  ·  Installed probe: \(r.packageProbe.map{$0 ? "Match":"Clear"} ?? "—")\nCached pixels: \(r.pixels)  ·  Summit files: \(r.code)  ·  Cached probes: \(r.cacheProbes?.formatted() ?? "—")  ·  New scripts: \(r.newScripts?.formatted() ?? "—")\nFiles: \(r.files)  ·  Skipped: \(r.skipped)  ·  Missing folders: \(r.missing)"
                HStack {
                    Text(summary).lineSpacing(4).font(.system(size:12)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button(copied ? "Copied":"Copy summary") {
                        NSPasteboard.general.clearContents()
                        copied=NSPasteboard.general.setString(summary,forType:.string)
                        DispatchQueue.main.asyncAfter(deadline:.now()+1.5){copied=false}
                    }
                }.panel(15)
            }
        }.onChange(of:filter){selected=nil}
    }
    var guide: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                note("Reviewing changes","Select any overview card to inspect its evidence. In Scan history, For review includes installed matches, new scripts, missing folders, unavailable app checks and unverified DNS. New scripts covers both Summit names and possible fingerprinting. Select a row to copy its summary. Earlier versions may lack some fields.")
                note("Using the dashboard","Scans run about once a minute while this app is running. Close the window to keep the menu bar shield active. Click the shield to reopen or pause. Quit stops monitoring. Pausing or quitting leaves your existing DNS settings unchanged.")
                note("Sift and the DNS check","Verified means both marked hosts entries are in place and macOS returned only the expected IPv4 and IPv6 sink addresses for s-cdn.anthropic.com at the last check. Other hosts, alternate resolvers and existing connections may still work. Rule installed means resolution was inconclusive. The dashboard never edits DNS or tests a remote connection.")
                note("Possible fingerprinting","The scanner looks for clusters of three signals within about 4 KB of a graphics or audio probe. It checks installed archives and supported cached scripts. The first cache scan establishes a baseline. Later scans alert on previously unseen matching content, even without a Claude update. The installed pattern alerts once per affected version and resets after a clear check. Ordinary rendering or compatibility tests can match. Uncached, obfuscated or split code may be missed.")
                note("Glistening Summit alerts","We check app.asar and ion-dist.asar in /Applications/Claude.app at startup and after changes. Detected means a known name appears in the installed files. Historical means only cached or stored traces were found, regardless of age. Renamed, compressed or remotely loaded code may go undetected. Alerts fire once per affected version and reset after a clear app check. Enable banners in System Settings → Notifications → Claude Privacy Watch or use the built-in dialog.")
                note("Reading the indicators","Pixels are cached successful 1×1 GIF responses. Scripts include loaders. Glistening Summit counts code references. Reporting code is a subset, and schedule traces are storage files that may contain deleted keys. These indicators alone cannot establish execution, spyware, outgoing traffic or what a server received.")
                note("Scope and limitations","The Blood engine reads Claude Desktop’s HTTP cache, shared dictionary and local storage. Missing folders, unsupported formats, incomplete records and the 8 MiB size limit affect coverage. Cache eviction can reduce counts. Dates reflect file changes in local time. The chart uses up to 2,048 matches per series.")
                note("Data stays on this Mac","The latest 1,440 scans appear here. Local summaries stay archived until cleared. Export includes times, versions and counts. Umber Finch checks the named binary and archive markers. A match does not establish execution. Use Scan history to clear them. Local checksums prevent duplicate script alerts. No URLs from the cache, message contents or account identifiers are saved. This independent utility is unaffiliated with Anthropic and Sift.")
            }.panel(24)
        }
    }
    func note(_ title:String,_ text:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.system(size:16,weight:.semibold))
            Text(text).lineSpacing(3).foregroundStyle(slate).fixedSize(horizontal:false,vertical:true)
        }
    }
}

private struct Activity:View {
    let t:Totals
    @State private var period=7
    @State private var hover:Date?
    var body:some View {
        let cal=Calendar.current
        let days=(-(period-1)...0).compactMap { cal.date(byAdding:.day,value:$0,to:cal.startOfDay(for:Date())) }
        let pixels=group(t.pixel_dates,cal), summit=group(t.summit_dates,cal)
        let peak=max(1,days.map { max(pixels[$0] ?? 0,summit[$0] ?? 0) }.max() ?? 0)
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Cache activity").font(.system(size:16,weight:.semibold))
                Spacer()
                Picker("Period",selection:$period){Text("7 days").tag(7);Text("14 days").tag(14)}.labelsHidden().pickerStyle(.segmented).frame(width:140)
            }
            HStack(spacing:14) {
                legend("Sift pixels",ocean); legend("Summit code",violet)
            }
            HStack(alignment:.bottom,spacing:1) {
                ForEach(days,id:\.self){ day in
                    VStack(spacing:6) {
                        HStack(alignment:.bottom,spacing:3) {
                            bar(pixels[day] ?? 0,peak,ocean)
                            bar(summit[day] ?? 0,peak,violet)
                        }.frame(height:85,alignment:.bottom)
                        Text(day.formatted(.dateTime.day())).font(.caption).foregroundStyle(slate)
                    }.frame(maxWidth:.infinity).background(hover==day ? page:.clear,in:RoundedRectangle(cornerRadius:5))
                    .contentShape(Rectangle()).onHover { hover=$0 ? day:nil }
                    .accessibilityElement(children:.ignore).accessibilityLabel(detail(day,pixels,summit))
                }
            }.background { VStack { ForEach(0..<3,id:\.self){_ in Divider();Spacer()} }.padding(.bottom,21) }
            Text(hover.map{detail($0,pixels,summit)} ?? "Files by modification date  ·  "+days[0].formatted(.dateTime.month().day())+" – "+Date().formatted(.dateTime.month().day()))
                .font(.system(size:11)).foregroundStyle(slate)
        }
    }
    func detail(_ day:Date,_ a:[Date:Int],_ b:[Date:Int])->String {
        "\(day.formatted(.dateTime.month().day()))  ·  \(a[day] ?? 0) Sift pixels  ·  \(b[day] ?? 0) Summit files"
    }
    func bar(_ n:Int,_ peak:Int,_ color:Color)->some View {
        RoundedRectangle(cornerRadius:3).fill(n==0 ? line:color).frame(width:period==7 ? 12:7,height:n==0 ? 3:max(4,78*CGFloat(n)/CGFloat(peak)))
    }
    func group(_ times:[Int64],_ cal:Calendar) -> [Date:Int] {
        times.reduce(into:[:]) { a,x in a[cal.startOfDay(for:Date(timeIntervalSince1970:Double(x)/1e9)),default:0] += 1 }
    }
    func legend(_ text:String,_ color:Color) -> some View {
        HStack(spacing:5) { Circle().fill(color).frame(width:8,height:8); Text(text).font(.system(size:12)).foregroundStyle(slate) }.padding(.leading,8)
    }
}
