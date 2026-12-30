import AppKit
import UserNotifications

enum SummitState: String, Codable {
    case current = "Detected"
    case historical = "Historical"
    case absent = "Absent"
    case incomplete = "Incomplete"
    case unknown = "Unavailable"
}

struct PackageResult {
    var version = "Unknown"
    var markers: [String]? = nil
    func state(traces: Int, complete: Bool) -> SummitState {
        guard let markers else { return .unknown }
        if !markers.isEmpty { return .current }
        if traces > 0 { return .historical }
        return complete ? .absent : .incomplete
    }
    var alertKey: String? { markers?.isEmpty == false ? version : nil }
    func shouldAlert(previous: String?) -> Bool { alertKey != nil && previous != alertKey }
}

// Use on a single serial queue. Rescan on replacement, edits or a version change.
final class PackageReader {
    static let patterns = ["glistening_summit","glisteningSummit","Glistening Summit","SendBrowserReport"]
    private var lastID = ""
    private var last = PackageResult()
    func read(_ root: URL = URL(fileURLWithPath:"/Applications/Claude.app/Contents")) -> PackageResult {
        let info = root.appendingPathComponent("Info.plist")
        let files = ["app.asar","ion-dist.asar"].map { root.appendingPathComponent("Resources/" + $0) }
        func identity() throws -> String {
            try ([info] + files).map { url in
                var s = stat()
                guard stat(url.path,&s) == 0, s.st_size > 0 else { throw CocoaError(.fileReadUnknown) }
                return "\(s.st_dev)-\(s.st_ino)-\(s.st_size)-\(s.st_mtimespec)-\(s.st_ctimespec)"
            }.joined(separator:"/")
        }
        do {
            let id = try identity()
            if id == lastID { return last }
            let dict = try PropertyListSerialization.propertyList(from:Data(contentsOf:info),format:nil) as? [String:Any]
            guard let version = dict?["CFBundleShortVersionString"] as? String, !version.isEmpty else { return PackageResult() }
            var hits = Set<String>()
            for file in files {
                let reader = try FileHandle(forReadingFrom:file)
                defer { try? reader.close() }
                var tail = Data()
                while let chunk = try reader.read(upToCount:1024*1024), !chunk.isEmpty {
                    tail.append(chunk)
                    for p in PackageReader.patterns where !hits.contains(p) {
                        if tail.range(of:Data(p.utf8)) != nil { hits.insert(p) }
                    }
                    tail = Data(tail.suffix(64))
                }
            }
            guard try identity() == id else { return PackageResult() }
            lastID = id
            last = PackageResult(version:version,markers:hits.sorted())
            return last
        } catch { return PackageResult() }
    }
}

final class SummitAlerts: NSObject, UNUserNotificationCenterDelegate {
    private let key = "SummitAlertVersion.v2"
    var changed: ((String)->Void)?
    private var pending: PackageResult?
    private var allowed: Bool?
    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options:[.alert,.sound]) { [weak self] _,_ in self?.refresh() }
    }
    func refresh() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let enabled = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
            DispatchQueue.main.async {
                self?.allowed = enabled
                self?.changed?(enabled ? "Mac notifications on" : "App alerts only")
                if let value = self?.pending { self?.accept(value) }
            }
        }
    }
    func accept(_ result:PackageResult) {
        guard result.markers != nil else { return }
        pending = nil
        let prefs = UserDefaults.standard
        guard let version = result.alertKey else { prefs.removeObject(forKey:key); return }
        guard result.shouldAlert(previous:prefs.string(forKey:key)) else { return }
        guard let allowed else { pending = result; return }
        let title = "Glistening Summit indicators detected"
        let body = "Claude \(version) contains a known code marker. This does not confirm execution. Review Privacy Watch."
        let fallback = {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = body
            NSApp.activate(ignoringOtherApps:true)
            alert.runModal()
        }
        prefs.set(version,forKey:key)
        if !allowed { DispatchQueue.main.async { fallback() }; return }
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:"summit-"+version,content:content,trigger:nil)) { error in
            if error != nil { DispatchQueue.main.async { fallback() } }
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions)->Void) {
        completionHandler([.banner,.list,.sound])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping ()->Void) {
        DispatchQueue.main.async { (NSApp.delegate as? WatchDelegate)?.show(); done() }
    }
}
