#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
cat > "$temp/main.swift" <<'SWIFT'
import Foundation
import AppKit
final class WatchDelegate:NSObject, NSApplicationDelegate { func show() {} }
let root = URL(fileURLWithPath:CommandLine.arguments[1])
let archive = Evidence(root:root.appendingPathComponent("archive"))
let totals = Totals(patterns:0,evidence:[],count:1,missing:0,skipped:0,pixels:2,scripts:0,summit:0,reports:0,schedules:0,latest:0,latest_sum:0,latest_script:0,pixel_dates:[],summit_dates:[])
var row = Record(Snapshot(totals:totals,hosts:"private",finished:1700000000000000000),.verified)
row.claudeVersion = "=private"
try archive.setup(Array(repeating:row,count:1440))
try archive.setup([row])
row.finch = true
try archive.append(row)
let line = "2026-12-01 11:12:13 [info] [updater] Previous update install succeeded (1.2.3 -> 1.2.4)"
try Data(("private\n"+line+"\n"+line+"\n"+line+" private\n").utf8).write(to:root.appendingPathComponent("main1.log"))
let events = try archive.importLogs(root)
precondition(events.count == 1)
let csv = root.appendingPathComponent("test.csv")
try archive.export(csv)
let text = try String(contentsOf:csv,encoding:.utf8)
precondition(!text.contains("private") && text.contains(",Detected,2,") && text.contains("1.2.4,1.2.3"))
precondition(text.split(separator:"\n").count == 1443)
try Data("=private".utf8).write(to:archive.updates)
do { try archive.export(csv); fatalError("invalid export") } catch {}
print("PASS: rollover, migration, redaction, update import, corrupt archive")
SWIFT
swiftc -swift-version 5 -enable-bare-slash-regex -module-cache-path "$temp/modules" Monitor.swift Summit.swift Evidence.swift "$temp/main.swift" -o "$temp/test"
"$temp/test" "$temp"
