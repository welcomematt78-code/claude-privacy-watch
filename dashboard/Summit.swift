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
    var finch: Bool?
    var pattern = false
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

// Mirror the cache worker's proximity rule. No script text leaves the scanner.
enum Probe {
    static func matches(_ data: Data) -> Bool {
        for anchor in ["UNMASKED_RENDERER_WEBGL","WEBGL_debug_renderer_info","OfflineAudioContext","toDataURL","getImageData"] {
            var offset = data.startIndex
            while offset < data.endIndex, let hit = data.range(of: Data(anchor.utf8),in:offset..<data.endIndex) {
                offset = hit.upperBound
                let w = data[max(data.startIndex,hit.lowerBound-4096)..<min(data.endIndex,hit.lowerBound+4096)]
                func has(_ token:String) -> Bool { w.range(of:Data(token.utf8)) != nil }
                let gpu = has("UNMASKED_RENDERER_WEBGL") || has("WEBGL_debug_renderer_info")
                let canvas = has("toDataURL") || has("getImageData")
                let audio = has("OfflineAudioContext") && has("startRendering")
                let device = has("hardwareConcurrency") || has("deviceMemory") || has("getHighEntropyValues")
                let report = ["sendBeacon","fetch(","XMLHttpRequest",".post(","browser_report","device_check_token"].contains(where:has)
                if (gpu && canvas && (device || report)) || (audio && (gpu || canvas) && (device || report)) ||
                    (device && report && (gpu || canvas || audio)) { return true }
            }
        }
        return false
    }
}

struct ScriptBaseline {
    var known: [String]?
    mutating func update(_ ids:[UInt64]) -> Int {
        let old = Set(known ?? [])
        let now = Set(ids.map { String($0) })
        let count = known == nil ? 0 : now.subtracting(old).count
        known = Array((now.sorted() + (known ?? []).filter { !now.contains($0) }).prefix(8192))
        return count
    }
}

// Use on a single serial queue. Rescan on replacement, edits or a version change.
final class PackageReader {
    static let patterns = ["glistening_summit","glisteningSummit","Glistening Summit","SendBrowserReport"]
    private var lastID = ""
    private var last = PackageResult()
    func read(_ root: URL = URL(fileURLWithPath:"/Applications/Claude.app/Contents")) -> PackageResult {
        let bin = root.appendingPathComponent("Resources/umber-finch.bin")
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
            let binary = FileManager.default.fileExists(atPath:bin.path)
            let id = try identity() + String(binary)
            if id == lastID { return last }
            let dict = try PropertyListSerialization.propertyList(from:Data(contentsOf:info),format:nil) as? [String:Any]
            guard let version = dict?["CFBundleShortVersionString"] as? String, !version.isEmpty else { return PackageResult() }
            var finch = binary
            var hits = Set<String>()
            var pattern = false
            for file in files {
                let reader = try FileHandle(forReadingFrom:file)
                defer { try? reader.close() }
                var tail = Data()
                while let chunk = try reader.read(upToCount:1024*1024), !chunk.isEmpty {
                    tail.append(chunk)
                    for p in PackageReader.patterns where !hits.contains(p) {
                        if tail.range(of:Data(p.utf8)) != nil { hits.insert(p) }
                    }
                    if !finch { finch = ["umber-finch","umber_finch","Umber Finch","umberFinch"].contains { tail.range(of:Data($0.utf8)) != nil } }
                    if !pattern { pattern = Probe.matches(tail) }
                    tail = Data(tail.suffix(8192))
                }
            }
            guard try identity() + String(FileManager.default.fileExists(atPath:bin.path)) == id else { return PackageResult() }
            lastID = id
            last = PackageResult(finch:finch,pattern:pattern,version:version,markers:hits.sorted())
            return last
        } catch { return PackageResult(finch:FileManager.default.fileExists(atPath:bin.path) ? true:nil) }
    }
}

final class SummitAlerts: NSObject, UNUserNotificationCenterDelegate {
    private let key = "SummitAlertVersion.v2"
    var changed: ((String)->Void)?
    private var pending: PackageResult?
    private var queued: [(String,String,String)] = []
    private let patternKey = "ProbeVersion.v1"
    private let baselineKey = "ProbeScripts.v1"
    func cache(_ ids:[UInt64]) -> Int {
        let prefs = UserDefaults.standard
        let old = prefs.stringArray(forKey:baselineKey)
        var baseline = ScriptBaseline(known:old)
        let added = baseline.update(ids)
        if old != baseline.known { prefs.set(baseline.known,forKey:baselineKey) }
        if added > 0 {
            notify("scripts", "New cached code indicators", "New matches in Claude’s cache: \(added). Known markers or possible fingerprinting code were found. Execution is unconfirmed.")
        }
        return added
    }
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
                let waiting = self?.queued ?? []
                self?.queued.removeAll()
                for (id,title,body) in waiting { self?.notify(id,title,body) }
                self?.changed?(enabled ? "Mac notifications on" : "App alerts only")
                if let value = self?.pending { self?.accept(value) }
            }
        }
    }
    func accept(_ result:PackageResult) {
        let fk = "FinchAlertVersion.v1"
        if result.finch == true && UserDefaults.standard.string(forKey:fk) != result.version {
            UserDefaults.standard.set(result.version,forKey:fk)
            notify("finch-"+result.version,"Umber Finch indicator","Claude Desktop contains a matching file or code reference. Execution is unconfirmed.")
        } else if result.finch == false { UserDefaults.standard.removeObject(forKey:fk) }
        guard result.markers != nil else { return }
        pending = nil
        let prefs = UserDefaults.standard
        if !result.pattern { prefs.removeObject(forKey:patternKey) }
        else if prefs.string(forKey:patternKey) != result.version {
            prefs.set(result.version,forKey:patternKey)
            notify("probe-"+result.version,"Possible fingerprinting code in Claude","Claude \(result.version) contains a cluster of device or rendering probes. Review Privacy Watch. This finding does not establish tracking.")
        }
        guard let version = result.alertKey else { prefs.removeObject(forKey:key); return }
        guard result.shouldAlert(previous:prefs.string(forKey:key)) else { return }
        guard allowed != nil else { pending = result; return }
        let title = "Glistening Summit indicators detected"
        let body = "Claude \(version) contains a known code marker. This does not confirm execution. Review Privacy Watch."
        prefs.set(version,forKey:key)
        notify("summit-"+version,title,body)
    }
    private func notify(_ id:String,_ title:String,_ body:String) {
        guard let allowed else { queued.append((id,title,body)); return }
        let fallback = {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = body
            NSApp.activate(ignoringOtherApps:true)
            alert.runModal()
        }
        if !allowed { DispatchQueue.main.async { fallback() }; return }
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:id,content:content,trigger:nil)) { error in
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
