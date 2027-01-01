# Claude Privacy Watch

Did a Claude Desktop update change what’s installed, or are you seeing an older cached script? Privacy Watch checks both on your computer and alerts you when it finds new matching code.

[Download the latest release](https://github.com/welcomematt78-code/claude-privacy-watch/releases/latest) · [Read the Windows guide](windows/README.md) · [Read the Mac guide](dashboard/README.md)

![Privacy Watch on macOS showing historical Summit traces, one cached fingerprinting match and no installed matches](docs/dashboard-demo.png)

*Mac dashboard with fictional scan data. The Windows preview has its own desktop layout.*

## Desktop apps · 1.6.0 (build 160)

| Platform | Download | Help |
| --- | --- | --- |
| Windows 10 and 11 · x64 preview | [Windows ZIP](https://github.com/welcomematt78-code/claude-privacy-watch/releases/download/v1.6.0/Claude-Privacy-Watch-1.6.0-Windows-x64-preview.zip) | [Setup and controls](windows/README.md) |
| macOS 15+ · Apple Silicon | [macOS ZIP](https://github.com/welcomematt78-code/claude-privacy-watch/releases/download/v1.6.0/Claude-Privacy-Watch-1.6.0-macOS-arm64.zip) | [Setup and controls](dashboard/README.md) |

Check the [release notes and SHA-256 checksums](https://github.com/welcomematt78-code/claude-privacy-watch/releases/tag/v1.6.0). Windows is unsigned and cross-compiled. The Windows scanner passed tests, but Windows desktop integration has not been tested on a PC. The Mac application is ad hoc signed and not notarized.

Both dashboards separate installed code from cached evidence, check for possible fingerprinting even if component names change and monitor a Sift host rule. A match cannot establish execution or transmission. Select a check to inspect its evidence, compare 7 or 14 days of cache changes and filter scan history. Each edition uses its platform’s own desktop controls and visual design.

### New in 1.6

Open **Scan history** for Umber Finch indicators, Claude update history and **Export redacted CSV**. Both apps now retain local summaries until cleared, including the available history from previous versions. The dashboard shows the latest 1,440. Exported reports omit account IDs, URLs, chat titles and raw logs. Review dates and versions before sharing. An installed version or code match cannot prove a device inspection. See the platform guides for archive locations, limits and deletion.

### Help test the Windows preview

After opening Claude Desktop, choose **Scan now**. Does Privacy Watch find the installed app and all three local folders? [Share a Windows or Mac test result](https://github.com/welcomematt78-code/claude-privacy-watch/issues/new?template=feedback.yml) with the versions and status labels only. Please keep personal data and cache files private.

## Standalone command-line utility

A local macOS command-line utility written in [Blood](https://github.com/anomalyco/blood). It looks for Sift and Glistening Summit indicators in the Claude Desktop cache. It runs in the foreground and reports counts and file timestamps. No account, proxy, certificate, background service or network capture is required.

**Monitoring is read-only.** The optional Sift rule affects the whole Mac. It can interfere with sign-in. Glistening Summit is monitor-only because blocking the shared Claude service could interrupt ordinary requests. This independent project is unaffiliated with Anthropic or Sift.

## Quick start

The packaged build targets Apple Silicon on macOS 15 or newer. Open Terminal in the extracted directory. Check the binary and run a snapshot as your normal user.

```sh
shasum -a 256 -c SHA256SUMS
./claude-privacy-watch scan
```

For ongoing monitoring, leave this command running. Press Control-C to stop. No automatic startup is installed.

```sh
./claude-privacy-watch watch
```

The first pass scans the available files. Later passes check for changes once a minute, reuse results for unchanged files and print a new summary when the findings, skipped count, directory availability or hosts rule change. An unchanged summary produces no new lines. The tool keeps its index in memory.

The binary has no Apple Developer ID or notarization. If macOS declines to launch it, build from the reviewed source below. A matching local checksum detects file changes but cannot authenticate the publisher.

## Reading a scan

| Output | What it tells you |
| --- | --- |
| Sift pixel responses | Cached success responses matching the known Sift image host, path, query marker and 1×1 GIF header. These are historical records. |
| Sift scripts or loaders | Cached script responses or code containing Sift loading logic. Presence alone cannot establish execution. |
| Glistening Summit code | Files containing the named component. Reporting code is a subset that also contains device report markers. |
| Schedule traces | Local storage files with marker strings. Deleted keys can remain in storage. |
| Latest file | Modification time in UTC. A cache refresh can change this time. |
| Skipped or unavailable | Unsupported formats, size limits, incomplete writes or inaccessible locations may hide evidence. |

A zero count cannot prove that tracking has stopped. Cache eviction can reduce counts. No live traffic or encrypted payloads are inspected. This tool does not determine what a server retained.

## Optional Sift rule

Preview first. Finish active work, quit Claude Desktop, and use the second command only if you accept a possible sign-in interruption. Leave this off if uninterrupted access is essential.

```sh
./claude-privacy-watch block-sift
./claude-privacy-watch block-sift --confirm
```

The confirmed command checks for a running Claude process, compares a preview with the expected edit, and uses macOS sudo for a fixed sed edit and DNS cache flush. Run the program as your usual user. It adds tagged IPv4 and IPv6 entries for **s-cdn.anthropic.com** in `/private/etc/hosts`. It makes a timestamped sibling backup and verifies the resulting file. Avoid concurrent hosts-file changes. The utility refuses conflicting entries and does not modify Claude, its permissions, source repositories or encryption keys.

The rule limits new connections using the system resolver. It does not stop cached code, local collection, alternate hosts, custom resolvers or existing connections. The displayed rule status reflects the file only. After reopening Claude, check normal sign-in and use a disposable project for a build test before relying on the change.

### Undo

Quit Claude and run the following commands. Only this tool's two tagged entries are removed. The rule markers are compatible with the earlier Claude-Sift.command utility.

```sh
./claude-privacy-watch undo
./claude-privacy-watch undo --confirm
```

## Build and test

Use macOS, Apple command line developer tools and Blood 0.0.26. The native dependencies are macOS libSystem and libcompression. Blood's standard library handles gzip and Zstandard. The system compression library handles Brotli.

```sh
blood load .
blood check
blood lint
blood test --release
blood build --release -o claude-privacy-watch
./claude-privacy-watch --help
```

Tests use synthetic data and a temporary hosts file. They require no elevated permissions. The optional packaged checksum applies only to the distributed build.

## Data boundaries

The scanner reads the current user's Claude Desktop `Cache.noindex/Cache_Data`, `Shared Dictionary/cache` and `Local Storage/leveldb` directories, plus the system hosts file. Cached data can contain private information. The tool processes it locally without printing identifiers, URLs or chat content. It skips individual files larger than 8 MiB, caps decompression at 8 MiB and recognizes selected Chromium cache formats and origins. Other profiles, web browsers, mobile clients and remote services are outside its coverage.

If reporting a problem, provide the macOS version and a redacted summary. Keep raw cache files, cookies, query strings, device identifiers and project material private.
