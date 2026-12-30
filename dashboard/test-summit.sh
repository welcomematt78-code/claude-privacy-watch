#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
sed '/^final class SummitAlerts/,$d' Summit.swift > "$temp/check.swift"
cat >> "$temp/check.swift" <<'SWIFT'
let root = URL(fileURLWithPath:CommandLine.arguments[1])
let folder = root.appendingPathComponent("Resources")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
let a = folder.appendingPathComponent("app.asar")
let b = folder.appendingPathComponent("ion-dist.asar")
func setVersion(_ v: String) throws {
    try PropertyListSerialization.data(fromPropertyList:["CFBundleShortVersionString":v],format:.xml,options:0).write(to:root.appendingPathComponent("Info.plist"),options:.atomic)
}
let reader = PackageReader()
try setVersion("1")
try Data("unrelated".utf8).write(to:a)
precondition(reader.read(root).state(traces:1,complete:true) == .unknown)
try Data("glistening_galaxy browser_report device_check_token".utf8).write(to:b)
let clear = reader.read(root)
precondition(clear.state(traces:0,complete:true) == .absent)
precondition(clear.state(traces:3,complete:true) == .historical)
precondition(clear.state(traces:0,complete:false) == .incomplete)
precondition(!clear.shouldAlert(previous:nil))
try setVersion("2")
try (Data(repeating:32,count:1048571)+Data("glistening_summit".utf8)).write(to:b,options:.atomic)
let hit = reader.read(root)
precondition(hit.state(traces:0,complete:false) == .current && hit.shouldAlert(previous:nil))
precondition(!reader.read(root).shouldAlert(previous:hit.alertKey))
try setVersion("3")
precondition(reader.read(root).shouldAlert(previous:hit.alertKey))
try Data("clean".utf8).write(to:b)
precondition(reader.read(root).alertKey == nil)
try Data("SendBrowserReport".utf8).write(to:a)
precondition(reader.read(root).shouldAlert(previous:nil))
print("PASS: unavailable, absent, historical, incomplete, update, boundary, deduplication, return")
SWIFT
swift -module-cache-path "$temp/modules" "$temp/check.swift" "$temp"
