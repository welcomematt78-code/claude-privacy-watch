import Foundation
import Combine
import AppKit
import UniformTypeIdentifiers

struct Totals: Codable {
    let patterns: Int
    let evidence: [UInt64]
    let count, missing, skipped, pixels, scripts, summit, reports, schedules: Int
    let latest, latest_sum, latest_script: Int64
    let pixel_dates, summit_dates: [Int64]
}

struct Snapshot: Codable {
    let totals: Totals
    let hosts: String
    let finished: Int64
    var date: Date { Date(timeIntervalSince1970: Double(finished)/1e9) }
}

enum Protection: String, Codable {
    case verified = "DNS block verified"
    case configured = "Rule installed"
    case mismatch = "Check DNS"
    case absent = "No hosts rule"
    case conflict = "Rule conflict"
    case unknown = "Unavailable"

    static func check(_ rule: String, addresses: Set<String>) -> Protection {
        switch rule {
        case "installed":
            if addresses.isEmpty { return .configured }
            let v6: Set<String> = ["::", "0:0:0:0:0:0:0:0"]
            if !addresses.subtracting(v6.union(["0.0.0.0"])).isEmpty { return .mismatch }
            return addresses.contains("0.0.0.0") && !addresses.isDisjoint(with: v6) ? .verified : .configured
        case "conflict": return .conflict
        case "absent": return .absent
        default: return .unknown
        }
    }

    static func resolve(_ rule: String) -> Protection {
        guard rule == "installed" else { return check(rule, addresses: []) }
        let proc = Process(), output = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/dscacheutil")
        proc.arguments = ["-q", "host", "-a", "name", "s-cdn.anthropic.com"]
        proc.standardOutput = output
        proc.standardError = FileHandle.nullDevice
        do { try proc.run() } catch { return .configured }
        let deadline = Date().addingTimeInterval(4)
        while proc.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.04) }
        if proc.isRunning { proc.terminate(); return .configured }
        guard proc.terminationStatus == 0 else { return .configured }
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let addresses = text.split(separator: "\n").compactMap { line -> String? in
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            guard parts.count == 2, parts[0] == "ip_address:" || parts[0] == "ipv6_address:" else { return nil }
            return String(parts[1])
        }
        return check(rule, addresses: Set(addresses))
    }
}

struct Record: Identifiable, Codable {
    let date: Date
    let protection: Protection
    let pixels, code, files, missing, skipped: Int
    var summitState: SummitState?
    var finch: Bool?
    var packageProbe: Bool?
    var cacheProbes: Int?
    var newScripts: Int?
    var claudeVersion: String?
    var id: Date { date }
    init(_ s: Snapshot, _ p: Protection) {
        date = s.date; protection = p
        let x = s.totals
        pixels = x.pixels; code = x.summit; files = x.count; missing = x.missing; skipped = x.skipped
    }
}

final class Monitor: ObservableObject {
    @Published var current: Snapshot?
    @Published var protection = Protection.unknown
    @Published var busy = false
    @Published var paused = false
    @Published var issue: String?
    @Published var history: [Record] = []
    @Published var next = Date()
    @Published var confirm = false
    @Published var tab = 0
    @Published var package = PackageResult()
    @Published var alertMode = "Checking notifications…"
    @Published var installs:[String] = []
    @Published var archiveStatus = "Preparing archive…"
    private let archive = Evidence()
    private var importedVersion:String?
    func exportReport() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "Privacy-Watch.csv"
        panel.message = "Includes scan times, counts, versions and update times. Review before sharing."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        queue.async {
            do {
                try self.archive.export(url)
                DispatchQueue.main.async { self.archiveStatus = "Redacted CSV saved" }
            } catch {
                DispatchQueue.main.async { self.archiveStatus = "Export failed. Check the archive or destination." }
            }
        }
    }
    let alerts = SummitAlerts()
    private let reader = PackageReader()
    private let queue = DispatchQueue(label:"PrivacyWatch.package",qos:.utility)
    var summitState: SummitState {
        let t = current?.totals
        return package.state(traces:(t?.summit ?? 0)+(t?.schedules ?? 0),complete:t?.missing == 0 && t?.skipped == 0)
    }
    var testing = false
    private var scanner: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var timer: Timer?
    private var timeout: Timer?
    private var generation = 0
    private let key = "LocalScanCounts.v1"
    var onChange: (() -> Void)?
    var status: String {
        if paused { return "Paused" }
        if issue != nil { return "Check scan" }
        if busy { return "Scanning" }
        if current == nil { return "Starting" }
        if current?.totals.missing != 0 { return "Partial scan" }
        return "Monitoring"
    }
    func start() {
        alerts.changed = { [weak self] in self?.alertMode = $0 }
        alerts.start()
        if let data = UserDefaults.standard.data(forKey:key),
            let entries = try? JSONDecoder().decode([Record].self, from:data) {
            history = Array(entries.prefix(1440))
        }
        let recent = history
        queue.async {
            do { try self.archive.setup(recent) }
            catch { DispatchQueue.main.async { self.issue = "Archive setup failed" } }
        }
        scan()
    }
    func stop() {
        generation += 1
        timer?.invalidate(); timeout?.invalidate()
        try? input?.close(); input = nil
        if scanner?.isRunning == true { scanner?.terminate() }
        scanner = nil; buffer.removeAll(); busy = false
    }
    func toggle() {
        if paused { paused = false; scan() }
        else { paused = true; stop(); onChange?() }
    }
    func schedule() {
        guard !paused else { return }
        next = Date().addingTimeInterval(60)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval:60, repeats:false) { [weak self] _ in self?.scan() }
    }
    private func fail(_ message: String) {
        stop(); issue = message; onChange?(); schedule()
    }
    private func launch() throws {
        generation += 1
        let session = generation
        let child = Process(), pipe = Pipe(), trigger = Pipe()
        child.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/PrivacyEngine")
        child.standardOutput = pipe; child.standardInput = trigger
        child.standardError = FileHandle.nullDevice
        child.qualityOfService = .utility
        try child.run()
        input = trigger.fileHandleForWriting
        scanner = child
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let reader = pipe.fileHandleForReading
            while true {
                let data = reader.availableData
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == session else { return }
                    self.receive(data)
                }
                if data.isEmpty { break }
            }
        }
    }
    func scan() {
        guard !busy && !paused else { return }
        busy = true; timer?.invalidate(); onChange?()
        if !testing { alerts.refresh() }
        queue.async { [weak self] in
            guard let self else { return }
            let package = self.reader.read()
            if !self.testing && self.importedVersion != package.version {
                do {
                    let events = try self.archive.importLogs()
                    self.importedVersion = package.version
                    DispatchQueue.main.async { self.installs = events }
                } catch { DispatchQueue.main.async { self.archiveStatus = "Update import failed" } }
            }
            DispatchQueue.main.async {
                guard !self.paused else { return }
                self.package = package
                if !self.testing { self.alerts.accept(package) }
                self.onChange?()
            }
        }
        do {
            if scanner?.isRunning != true { try launch() }
            timeout?.invalidate()
            timeout = Timer.scheduledTimer(withTimeInterval:45, repeats:false) { [weak self] _ in
                self?.fail("Scan timed out. Retrying in one minute.")
            }
            try input?.write(contentsOf: Data([10]))
        } catch { fail("Scanner unavailable. Reopen the app to retry.") }
    }
    private func receive(_ chunk: Data) {
        if chunk.isEmpty { fail("Scanner stopped. Retrying in one minute."); return }
        buffer.append(chunk)
        guard buffer.count < 200000 else { fail("Unexpected result size."); return }
        guard let end = buffer.firstIndex(of:10) else { return }
        let part = buffer[..<end]
        guard let snap = try? JSONDecoder().decode(Snapshot.self, from:part) else {
            fail("Scan result could not be read."); return
        }
        buffer.removeAll(keepingCapacity:true)
        let run = generation
        queue.async { [weak self] in
            let result = Protection.resolve(snap.hosts)
            DispatchQueue.main.async {
                guard let self, self.generation == run else { return }
                self.timeout?.invalidate(); self.current = snap; self.protection = result
                self.issue = snap.totals.missing == 3 ? "Claude Desktop cache unavailable. Check that Claude has run on this Mac." : nil
                var row = Record(snap,result)
                row.finch = self.package.finch
                row.summitState = self.summitState
                row.claudeVersion = self.package.version
                row.packageProbe = self.package.markers == nil ? nil : self.package.pattern
                row.cacheProbes = snap.totals.patterns
                if !self.testing { row.newScripts = self.alerts.cache(snap.totals.evidence) }
                self.history.insert(row,at:0)
                if self.history.count > 1440 { self.history.removeLast() }
                if !self.testing {
                    self.persist()
                    let saved = row
                    self.queue.async {
                        do {
                            try self.archive.append(saved)
                            DispatchQueue.main.async {
                                if self.archiveStatus == "Preparing archive…" { self.archiveStatus = "Archiving locally" }
                            }
                        } catch { DispatchQueue.main.async {
                            self.archiveStatus = "Archive write failed"
                            self.issue = self.archiveStatus
                        } }
                    }
                }; self.busy = false; self.schedule(); self.onChange?()
            }
        }
    }
    private func persist() {
        if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data,forKey:key) }
    }
    func clearHistory() {
        history.removeAll()
        UserDefaults.standard.removeObject(forKey:key)
        installs = []
        queue.async {
            do {
                let fm = FileManager.default
                for url in try fm.contentsOfDirectory(at:self.archive.root,includingPropertiesForKeys:nil)
                    where url.lastPathComponent.wholeMatch(of:/(legacy|updates|[0-9]{4}-[0-9]{2}-[0-9]{2})\.csv/) != nil {
                    try fm.removeItem(at:url)
                }
                try self.archive.setup([])
                DispatchQueue.main.async { self.archiveStatus = "Archive cleared" }
            } catch { DispatchQueue.main.async { self.archiveStatus = "Could not clear all archive files" } }
        }
    }
}
