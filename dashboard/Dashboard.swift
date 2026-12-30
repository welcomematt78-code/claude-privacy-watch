import SwiftUI
import AppKit

private let ink = Color(red:0.068,green:0.16,blue:0.22)
private let ocean = Color(red:0.025,green:0.46,blue:0.41)
private let mint = Color(red:0.4,green:0.93,blue:0.78)
private let violet = Color(red:0.39,green:0.32,blue:0.77)
private let slate = Color(red:0.32,green:0.39,blue:0.45)
private let amber = Color(red:0.63,green:0.33,blue:0.02)
private let titles = ["Overview","Scan history","How it works"]
private let symbols = ["square.grid.2x2.fill","clock.arrow.circlepath","info.circle"]

private func stamp(_ ns:Int64) -> String {
    if ns == 0 { return "None found" }
    return Date(timeIntervalSince1970:Double(ns)/1e9).formatted(.dateTime.month(.abbreviated).day().hour().minute())
}

private extension View {
    func panel() -> some View {
        self.padding(20).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white, in:RoundedRectangle(cornerRadius:17))
            .overlay(RoundedRectangle(cornerRadius:17).stroke(ink.opacity(0.08)))
            .shadow(color:ink.opacity(0.035),radius:5,y:2)
    }
}

struct Dashboard: View {
    @ObservedObject var m: Monitor
    var body: some View {
        HStack(spacing:0) {
            sidebar
            VStack(alignment:.leading,spacing:20) {
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(m.tab == 0 ? "Privacy overview" : titles[m.tab]).font(.system(size:28,weight:.bold))
                        Text(m.current.map { "Last scan  " + $0.date.formatted(date:.abbreviated,time:.standard) } ?? "Waiting for an initial scan")
                            .foregroundStyle(slate).monospacedDigit()
                    }
                    Spacer()
                    Button { m.scan() } label:{
                        Label(m.busy ? "Scanning…" : "Scan now",systemImage:"arrow.clockwise")
                            .font(.system(size:13,weight:.semibold)).padding(.horizontal,16).frame(height:36)
                            .background(ocean,in:Capsule()).foregroundStyle(.white)
                    }.buttonStyle(.plain).keyboardShortcut("r").disabled(m.busy || m.paused).opacity(m.busy || m.paused ? 0.55:1)
                }
                if let issue = m.issue {
                    Label(issue,systemImage:"exclamationmark.triangle.fill").foregroundStyle(amber).fixedSize(horizontal:false,vertical:true)
                }
                switch m.tab {
                case 1: history
                case 2: guide
                default:
                    ScrollView {
                        VStack(spacing:16) {
                            summitPanel
                            verification
                            if let t = m.current?.totals {
                                HStack(spacing:16) {
                                    finding("Sift","waveform.path.ecg",ocean,t.pixels,"cached pixel responses",t.latest,
                                            "Scripts or loaders",t.scripts,nil,0)
                                    finding("Glistening Summit","mountain.2.fill",violet,t.summit,"cached files with references",t.latest_sum,
                                            "Reporting code",t.reports,"Schedule traces",t.schedules)
                                }
                                Activity(t:t).panel()
                                HStack {
                                    Label("\(t.count.formatted()) files reviewed",systemImage:"doc.text.magnifyingglass")
                                    Spacer()
                                    Text("\(t.skipped) skipped  •  \(t.missing) of 3 folders unavailable")
                                        .foregroundStyle(t.missing > 0 || t.skipped > 0 ? amber : slate)
                                    Button { m.tab = 2 } label:{Image(systemName:"info.circle")}.buttonStyle(.plain).help("About coverage")
                                }.font(.system(size:12)).foregroundStyle(slate).padding(.horizontal,4)
                            } else if m.busy {
                                ProgressView("Reading local Claude files…").padding(.top,80)
                            }
                        }.padding(2)
                    }
                }
            }.padding(.horizontal,28).padding(.top,36).padding(.bottom,20)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .foregroundStyle(ink).background(Color(red:0.955,green:0.968,blue:0.977))
        }.ignoresSafeArea().font(.system(size:13)).environment(\.colorScheme,.light)
    }
    var summitPanel: some View {
        let state = m.summitState
        let color: Color = state == .current ? .red : state == .absent ? ocean : amber
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                Label("Glistening Summit",systemImage:"mountain.2.fill").font(.headline)
                Text(state.rawValue).fontWeight(.semibold).foregroundStyle(color)
                    .padding(.horizontal,10).padding(.vertical,4).background(color.opacity(0.1),in:Capsule())
                Spacer()
                Label(m.alertMode,systemImage:"bell").font(.caption).foregroundStyle(slate)
            }
            Text("Claude " + m.package.version + "  ·  " + summary(state))
                .foregroundStyle(slate).fixedSize(horizontal:false,vertical:true)
            Divider()
            HStack {
                Label("Possible fingerprinting",systemImage:"fingerprint").font(.headline)
                Spacer()
                Text(m.package.markers == nil ? "App unavailable" : m.package.pattern ? "Installed match" : "No installed match")
                    .foregroundStyle(m.package.markers == nil || m.package.pattern ? amber : ocean)
                Text("·  Cached files  " + (m.current.map { String($0.totals.patterns) } ?? "—"))
            }
            Text("Nearby graphics, audio, device or reporting calls can have legitimate uses. A match does not show that code ran.")
                .font(.caption).foregroundStyle(slate).fixedSize(horizontal:false,vertical:true)
            if let event = m.history.first(where:{ ($0.newScripts ?? 0) > 0 }) {
                Text("Last new cache matches  ·  \(event.newScripts ?? 0)  ·  " + event.date.formatted()).foregroundStyle(amber)
            }
        }.panel()
    }
    func summary(_ state:SummitState) -> String {
        switch state {
        case .current: return "Installed code contains " + (m.package.markers ?? []).joined(separator:", ") + ". Execution is unconfirmed."
        case .historical: return "Traces in local storage or cache only. No known markers in the installed app."
        case .absent: return "No known markers in the installed app or local cache."
        case .incomplete: return "No known markers in the installed app. Cache coverage is incomplete."
        case .unknown: return "Waiting for both installed archives. Check /Applications/Claude.app if this persists."
        }
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:10) {
                Image(systemName:"shield.lefthalf.filled").font(.system(size:32,weight:.medium)).foregroundStyle(mint)
                VStack(alignment:.leading,spacing:1) {
                    Text("CLAUDE").font(.system(size:10,weight:.bold)).tracking(2).foregroundStyle(mint)
                    Text("Privacy Watch").font(.system(size:17,weight:.bold))
                }
            }.padding(.bottom,30).padding(.leading,5)
            ForEach(0..<3,id:\.self) { i in
                Button { m.tab = i } label:{
                    HStack(spacing:11) {
                        Image(systemName:symbols[i]).frame(width:19)
                        Text(titles[i]).fontWeight(.medium)
                        Spacer()
                    }.padding(.horizontal,13).frame(height:41)
                    .foregroundStyle(m.tab == i ? mint : .white.opacity(0.84))
                    .background(m.tab == i ? mint.opacity(0.12) : Color.clear,in:RoundedRectangle(cornerRadius:10))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Circle().fill(m.paused || m.issue != nil ? .orange:mint).frame(width:8,height:8)
                    Text(m.status).font(.system(size:14,weight:.semibold))
                }
                TimelineView(.periodic(from:.now,by:1)) { time in
                    Text(m.paused ? "Automatic checks off" : m.busy ? "Checking this Mac…" : "Next scan in \(max(0,Int(ceil(m.next.timeIntervalSince(time.date)))))s")
                        .foregroundStyle(.white.opacity(0.74)).monospacedDigit().font(.system(size:12))
                }
                Button { m.toggle() } label:{
                    Label(m.paused ? "Resume scans" : "Pause scans",systemImage:m.paused ? "play.fill":"pause.fill")
                        .font(.system(size:12,weight:.medium)).padding(.vertical,8).frame(maxWidth:.infinity)
                        .background(.white.opacity(0.12),in:RoundedRectangle(cornerRadius:8))
                }.buttonStyle(.plain).padding(.top,4)
            }.padding(15).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:14))
            Label("Local only  •  v1.3.0",systemImage:"lock.fill").font(.system(size:11)).foregroundStyle(.white.opacity(0.7)).padding([.top,.leading],10)
        }.padding(.horizontal,14).padding(.top,53).padding(.bottom,24).frame(width:200)
        .foregroundStyle(.white).background(LinearGradient(colors:[ink,Color(red:0.04,green:0.12,blue:0.18)],startPoint:.top,endPoint:.bottom))
    }
    var verification: some View {
        let ok = m.protection == .verified
        let accent = m.current == nil || m.paused || m.issue != nil ? slate : ok ? ocean : amber
        return HStack(spacing:14) {
            Image(systemName:m.current == nil ? "shield" : ok ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size:29)).foregroundStyle(accent)
            VStack(alignment:.leading,spacing:4) {
                Text(m.current == nil ? "Checking the Sift host" : "Sift  ·  " + m.protection.rawValue)
                    .font(.system(size:17,weight:.semibold)).foregroundStyle(accent)
                Text("s-cdn.anthropic.com" + (ok ? "   →   0.0.0.0  /  ::" : "")).font(.system(size:12,design:.monospaced))
            }
            Spacer()
            Text(m.paused || m.issue != nil ? "Last result" : "System resolver").fontWeight(.medium).foregroundStyle(slate)
        }.padding(18).background(accent.opacity(0.08),in:RoundedRectangle(cornerRadius:15))
    }
    func finding(_ title:String,_ icon:String,_ tint:Color,_ count:Int,_ caption:String,_ at:Int64,
                 _ name:String,_ value:Int,_ extra:String?,_ other:Int) -> some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(spacing:8) {
                Image(systemName:icon).foregroundStyle(tint)
                Text(title).font(.system(size:16,weight:.semibold))
                Spacer(minLength:2)
                if extra != nil { Text("Monitor only").font(.system(size:11,weight:.medium)).foregroundStyle(tint).padding(.horizontal,8).padding(.vertical,4).background(tint.opacity(0.08),in:Capsule()) }
            }.frame(height:24)
            HStack(alignment:.firstTextBaseline,spacing:10) {
                Text(count.formatted()).font(.system(size:37,weight:.bold,design:.rounded)).foregroundStyle(tint)
                Text(caption).foregroundStyle(slate)
            }
            Divider()
            HStack {
                Text(name); Text(value.formatted()).fontWeight(.semibold).foregroundStyle(ink)
                if let extra { Spacer(); Text(extra); Text(other.formatted()).fontWeight(.semibold).foregroundStyle(ink) }
            }.foregroundStyle(slate).font(.system(size:12))
            HStack { Text("Latest file"); Spacer(); Text(stamp(at)).fontWeight(.medium) }.foregroundStyle(slate).font(.system(size:12))
        }.panel()
    }
    var history: some View {
        VStack(spacing:12) {
            HStack {
                Text("\(m.history.count) of 1,440 local scan summaries").foregroundStyle(slate)
                Spacer()
                Button("Clear history…") { m.confirm = true }.disabled(m.history.isEmpty)
                    .confirmationDialog("Clear local scan history?",isPresented:$m.confirm) {
                        Button("Clear history",role:.destructive) { m.clearHistory() }
                        Button("Cancel",role:.cancel) {}
                    } message:{ Text("Only stored summaries will be removed. The current result, Claude files and DNS rules will stay in place.") }
            }
            Table(m.history) {
                TableColumn("Scan time") { Text($0.date.formatted(date:.numeric,time:.standard)) }.width(min:145)
                TableColumn("Sift DNS") { r in Text(r.protection.rawValue).foregroundStyle(r.protection == .verified ? ocean:amber) }.width(min:125)
                TableColumn("Pixels") { Text($0.pixels.formatted()) }.width(48)
                TableColumn("Cache") { Text($0.code.formatted()) }.width(45)
                TableColumn("Summit") { r in Text(r.summitState?.rawValue ?? "Legacy").help(r.claudeVersion ?? "Cache only") }.width(83)
                TableColumn("Probes") { r in
                    Text(r.cacheProbes.map { (r.packageProbe == true ? "App + " : r.packageProbe == nil ? "? + " : "") + String($0) } ?? "—")
                }.width(72)
                TableColumn("Skipped") { Text($0.skipped.formatted()) }.width(55)
                TableColumn("Missing") { Text($0.missing.formatted()) }.width(55)
            }.overlay { if m.history.isEmpty { Text("No saved scans yet").foregroundStyle(slate) } }
            Text("Probes shows installed matches (App) and cached file counts. ? means unavailable. Cache counts Summit files.").foregroundStyle(slate)
        }.panel()
    }
    var guide: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                note("Using the dashboard","Scans run about once a minute while this app is running. Close the window to keep the menu bar shield active. Click the shield to reopen or pause. Quit stops monitoring. Pausing or quitting leaves your existing DNS settings unchanged.")
                note("Sift and the DNS check","Verified means both marked hosts entries are in place and macOS returned only the expected IPv4 and IPv6 sink addresses for s-cdn.anthropic.com at the last check. Other hosts, alternate resolvers and existing connections may still work. Rule installed means resolution was inconclusive. The dashboard never edits DNS or tests a remote connection.")
                note("Possible fingerprinting","The scanner looks for clusters of three signals within about 4 KB of a graphics or audio probe. It checks installed archives and supported cached scripts. The first cache scan establishes a baseline. Later scans alert on previously unseen matching content, even without a Claude update. The installed pattern alerts once per affected version and resets after a clear check. Ordinary rendering or compatibility tests can match. Uncached, obfuscated or split code may be missed.")
                note("Glistening Summit alerts","We check app.asar and ion-dist.asar in /Applications/Claude.app at startup and after changes. Detected means a known name appears in the installed files. Historical means only cached or stored traces were found, regardless of age. Renamed, compressed or remotely loaded code may go undetected. Alerts fire once per affected version and reset after a clear app check. Enable banners in System Settings → Notifications → Claude Privacy Watch or use the built-in dialog.")
                note("Reading the indicators","Pixels are cached successful 1×1 GIF responses. Scripts include loaders. Glistening Summit counts code references. Reporting code is a subset, and schedule traces are storage files that may contain deleted keys. These indicators alone cannot establish execution, spyware, outgoing traffic or what a server received.")
                note("Scope and limitations","The Blood engine reads Claude Desktop’s HTTP cache, shared dictionary and local storage. Missing folders, unsupported formats, incomplete records and the 8 MiB size limit affect coverage. Cache eviction can reduce counts. Dates reflect file changes in local time. The chart uses up to 2,048 matches per series.")
                note("Data stays on this Mac","History keeps up to 1,440 summaries in app preferences. Use Scan history to clear them. Local checksums prevent duplicate script alerts. No URLs from the cache, message contents or account identifiers are saved. This independent utility is unaffiliated with Anthropic and Sift.")
            }.panel().padding(2)
        }
    }
    func note(_ title:String,_ text:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.system(size:16,weight:.semibold))
            Text(text).lineSpacing(3).foregroundStyle(slate).fixedSize(horizontal:false,vertical:true)
        }
    }
}

private struct Activity: View {
    let t: Totals
    var body: some View {
        let cal = Calendar.current
        let days = (-6...0).compactMap { cal.date(byAdding:.day,value:$0,to:cal.startOfDay(for:Date())) }
        let pixels = group(t.pixel_dates,cal), summit = group(t.summit_dates,cal)
        let peak = max(1,days.map{max(pixels[$0] ?? 0,summit[$0] ?? 0)}.max() ?? 0)
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Cache changes").font(.system(size:16,weight:.semibold))
                Spacer()
                legend("Sift pixels",ocean)
                legend("Summit code",violet)
            }
            HStack(alignment:.bottom,spacing:6) {
                ForEach(days,id:\.self) { day in
                    VStack(spacing:5) {
                        HStack(alignment:.bottom,spacing:4) {
                            bar(pixels[day] ?? 0,peak,ocean)
                            bar(summit[day] ?? 0,peak,violet)
                        }.frame(height:74,alignment:.bottom)
                        Text(day.formatted(.dateTime.month(.abbreviated).day())).font(.system(size:11)).foregroundStyle(slate)
                    }.frame(maxWidth:.infinity)
                }
            }
            Text("Files by last modification date. Counts do not measure network requests.").font(.system(size:12)).foregroundStyle(slate)
        }
    }
    func group(_ times:[Int64],_ cal:Calendar) -> [Date:Int] {
        times.reduce(into:[:]) { a,x in a[cal.startOfDay(for:Date(timeIntervalSince1970:Double(x)/1e9)),default:0] += 1 }
    }
    func bar(_ n:Int,_ peak:Int,_ color:Color) -> some View {
        VStack(spacing:3) {
            if n > 0 { Text(n.formatted()).font(.system(size:11,weight:.medium)).foregroundStyle(color) }
            RoundedRectangle(cornerRadius:3).fill(n == 0 ? slate.opacity(0.17):color)
                .frame(width:18,height:n == 0 ? 2 : max(4,54*CGFloat(n)/CGFloat(peak)))
        }.frame(minWidth:24).help("\(n) matching files")
    }
    func legend(_ text:String,_ color:Color) -> some View {
        HStack(spacing:5) { Circle().fill(color).frame(width:8,height:8); Text(text).font(.system(size:12)).foregroundStyle(slate) }.padding(.leading,8)
    }
}
