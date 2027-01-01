import Foundation
import AppKit
import UniformTypeIdentifiers

// The archive is already redacted. Only typed fields and validated version numbers enter it.
struct Evidence {
    static let header = "event,time,claude_version,previous_version,umber_finch,sift_pixels,summit,summit_files,app_probe,cache_probes,new_scripts,files,skipped,missing,dns"
    let root: URL
    init(root: URL = URL.applicationSupportDirectory.appendingPathComponent("Claude Privacy Watch/Evidence")) {
        self.root = root
    }
    static func version(_ s:String?) -> String {
        guard let s, s.wholeMatch(of:/[0-9]{1,8}(\.[0-9]{1,8}){1,3}/) != nil else { return "Unknown" }
        return s
    }
    static func scan(_ r: Record) -> String {
        let stamp = r.date.ISO8601Format(Date.ISO8601FormatStyle(includingFractionalSeconds:true))
        let fields: [String] = ["scan",stamp,
                      version(r.claudeVersion),"",r.finch.map { $0 ? "Detected":"No match" } ?? "Unknown",
                      String(r.pixels),r.summitState?.rawValue ?? "Unknown",String(r.code),
                      r.packageProbe.map { $0 ? "Match":"Clear" } ?? "Unknown",
                      r.cacheProbes.map(String.init) ?? "",r.newScripts.map(String.init) ?? "",
                      String(r.files),String(r.skipped),String(r.missing),r.protection.rawValue]
        return fields.joined(separator:",")
    }
    func setup(_ recent:[Record]) throws {
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let legacy = root.appendingPathComponent("legacy.csv")
        if !FileManager.default.fileExists(atPath:legacy.path) {
            try Data(recent.reversed().map { Self.scan($0)+"\n" }.joined().utf8).write(to:legacy,options:.atomic)
        }
    }
    func append(_ row:Record) throws {
        let line = Self.scan(row)
        let file = root.appendingPathComponent(String(line.dropFirst(5).prefix(10))+".csv")
        let data = Data((line+"\n").utf8)
        if !FileManager.default.fileExists(atPath:file.path) {
            try data.write(to:file,options:.withoutOverwriting)
        } else {
            let handle = try FileHandle(forWritingTo:file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf:data)
            try handle.synchronize()
        }
    }
    var updates:URL { root.appendingPathComponent("updates.csv") }
    func importLogs(_ dir:URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Claude")) throws -> [String] {
        var events = Set<String>()
        if FileManager.default.fileExists(atPath:updates.path) {
            events = Set(try String(contentsOf:updates,encoding:.utf8).split(separator:"\n").map(String.init))
        }
        let pattern = /^([0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}) \[info\] \[updater\] Previous update install succeeded \(([0-9.]+) -> ([0-9.]+)\)$/
        for i in 0...9 {
            let url = dir.appendingPathComponent(i == 0 ? "main.log":"main\(i).log")
            guard let attrs = try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),
                  attrs.isRegularFile == true, attrs.isSymbolicLink != true, (attrs.fileSize ?? 0) <= 16777216,
                  let input = try? Data(contentsOf:url) else { continue }
            for part in input.split(separator:10) where part.count < 180 {
                guard let m = String(decoding:part,as:UTF8.self).wholeMatch(of:pattern) else { continue }
                let from = Self.version(String(m.2)), to = Self.version(String(m.3))
                guard from != "Unknown", to != "Unknown" else { continue }
                events.insert("update,\(m.1),\(to),\(from)"+String(repeating:",",count:11))
            }
        }
        let rows = events.sorted()
        try Data(rows.map{$0+"\n"}.joined().utf8).write(to:updates,options:.atomic)
        return rows
    }
    func export(_ to:URL) throws {
        let files = try FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)
            .filter { $0.lastPathComponent.wholeMatch(of:/(legacy|updates|[0-9]{4}-[0-9]{2}-[0-9]{2})\.csv/) != nil }
            .sorted { $0.path < $1.path }
        guard !files.isEmpty, !to.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path+"/") else { throw CocoaError(.fileWriteInvalidFileName) }
        let temp = to.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:temp) }
        try Data((Self.header+"\n").utf8).write(to:temp,options:.withoutOverwriting)
        let output = try FileHandle(forWritingTo:temp)
        defer { try? output.close() }
        try output.seekToEnd()
        for file in files {
            guard try file.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == false else { throw CocoaError(.fileReadCorruptFile) }
            let data = try Data(contentsOf:file)
            for line in data.split(separator:10) {
                let s = String(decoding:line,as:UTF8.self)
                guard s.wholeMatch(of:/(scan|update),[0-9TZ.: -]+,(Unknown|[0-9.]+),[0-9.]*,(Detected|No match|Unknown)?,[0-9]*,(Detected|Historical|Absent|Incomplete|Unavailable|Unknown)?,[0-9]*,(Match|Clear|Unknown)?,[0-9]*,[0-9]*,[0-9]*,[0-9]*,[0-9]*,(DNS block verified|Rule installed|Check DNS|No hosts rule|Rule conflict|Unavailable)?/) != nil else { throw CocoaError(.fileReadCorruptFile) }
            }
            try output.write(contentsOf:data)
        }
        try output.synchronize()
        if FileManager.default.fileExists(atPath:to.path) {
            _ = try FileManager.default.replaceItemAt(to,withItemAt:temp)
        } else { try FileManager.default.moveItem(at:temp,to:to) }
    }
}
