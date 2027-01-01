import SwiftUI
import AppKit

@main
struct PrivacyWatch {
    @MainActor static func main() {
        signal(SIGPIPE, SIG_IGN)
        if CommandLine.arguments.contains("--self-test") {
            testWorker()
            return
        }
        let app = NSApplication.shared
        let delegate = WatchDelegate()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private static func testWorker() {
        precondition(Protection.check("installed",addresses:["::","0.0.0.0"]) == .verified)
        precondition(Protection.check("installed",addresses:["::"]) == .configured)
        precondition(Protection.check("installed",addresses:["::","0.0.0.0","192.0.2.1"]) == .mismatch)
        precondition(Protection.check("conflict",addresses:[]) == .conflict)
        precondition(Protection.check("absent",addresses:[]) == .absent)
        let monitor = Monitor()
        monitor.testing = true
        let deadline = Date().addingTimeInterval(110)
        for i in 1...3 {
            if i == 3 {
                monitor.toggle()
                precondition(monitor.paused && !monitor.busy)
                monitor.scan()
                precondition(!monitor.busy)
                monitor.toggle()
            } else { monitor.scan() }
            while monitor.busy && Date() < deadline { RunLoop.main.run(until:Date().addingTimeInterval(0.05)) }
            guard let snap = monitor.current, monitor.history.count == i, !monitor.busy else {
                print(monitor.issue ?? "No result")
                exit(1)
            }
            print("Scan",i,monitor.protection.rawValue,"files",snap.totals.count,"missing",snap.totals.missing)
        }
        print("Claude",monitor.package.version,monitor.summitState.rawValue)
        print("Installed pattern",monitor.package.pattern,"cached patterns",monitor.current?.totals.patterns ?? -1)
        monitor.stop()
        print("PASS")
    }
}

@MainActor
final class WatchDelegate: NSObject, NSApplicationDelegate {
    let m = Monitor()
    var window: NSWindow!
    var item: NSStatusItem!
    let summit = NSMenuItem(), state = NSMenuItem(), dns = NSMenuItem(), scan = NSMenuItem(), pause = NSMenuItem()
    func applicationDidFinishLaunching(_ notification:Notification) {
        let main = NSMenu(), top = NSMenuItem(), actions = NSMenu()
        main.addItem(top); top.submenu = actions
        actions.addItem(withTitle:"Show Dashboard",action:#selector(show),keyEquivalent:"1").target = self
        actions.addItem(withTitle:"Close Window",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        actions.addItem(withTitle:"Hide Claude Privacy Watch",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        actions.addItem(.separator())
        actions.addItem(withTitle:"Quit Claude Privacy Watch",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        NSApp.mainMenu = main
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.autoenablesItems = false
        state.isEnabled = false; dns.isEnabled = false
        menu.addItem(state); menu.addItem(dns); summit.isEnabled = false; menu.addItem(summit); menu.addItem(.separator())
        menu.addItem(withTitle:"Show Dashboard",action:#selector(show),keyEquivalent:"").target = self
        scan.title = "Scan Now"; scan.target = self; scan.action = #selector(refresh)
        pause.target = self; pause.action = #selector(toggle)
        menu.addItem(scan); menu.addItem(pause); menu.addItem(.separator())
        menu.addItem(withTitle:"Quit Claude Privacy Watch",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"").target = NSApp
        item.menu = menu
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:1120,height:760),
            styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "Claude Privacy Watch"; window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true; window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named:.aqua)
        let host = NSHostingView(rootView:Dashboard(m:m))
        host.sizingOptions = []
        window.contentView = host
        window.minSize = NSSize(width:965,height:590)
        window.center()
        window.setFrameAutosaveName("PrivacyWatchDashboardV2")
        m.onChange = { [weak self] in self?.update() }
        show(); m.start()
    }
    func update() {
        let symbol = m.paused ? "pause.circle" : m.package.finch == true || m.package.pattern || m.summitState == .current || m.summitState == .unknown || m.issue != nil || m.protection == .mismatch || m.protection == .conflict ? "exclamationmark.shield" : m.protection == .verified ? "checkmark.shield" : "shield"
        item.button?.image = NSImage(systemSymbolName:symbol,accessibilityDescription:"Claude Privacy Watch")
        summit.title = "Glistening Summit  ·  " + m.summitState.rawValue
        if m.package.finch == true { summit.title += "  ·  Umber Finch detected" }
        if m.package.pattern { summit.title += "  ·  Review probes" }
        state.title = "Privacy Watch  ·  " + m.status
        dns.title = m.current == nil ? "Waiting for scan" : "Last Sift check  ·  " + m.protection.rawValue
        item.button?.toolTip = state.title + "\n" + dns.title
        pause.title = m.paused ? "Resume Scans" : "Pause Scans"
        scan.isEnabled = !m.busy && !m.paused
    }
    @objc func show() { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps:true) }
    @objc func refresh() { m.scan() }
    @objc func toggle() { m.toggle() }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool { show(); return true }
    func applicationWillTerminate(_ notification:Notification) { m.stop() }
}
