# Claude Privacy Watch for Mac

A standalone dashboard with a Blood scanner and native SwiftUI window. Independent project, unaffiliated with Anthropic or Sift.

## Run

Download the [Apple Silicon app](https://github.com/welcomematt78-code/claude-privacy-watch/releases/tag/v1.1.0) for macOS 15 or later. Unzip it, copy Claude Privacy Watch to Applications and open it. This build is ad hoc signed and has no Apple notarization. If macOS blocks the downloaded app, review the code and build locally. No administrator password, separate CLI process or Blood installation is required to run the app.

- **Overview** displays the last local resolver check, historical cache indicators and seven days of file modification dates. Choose **Scan now** to refresh.
- **Scan history** keeps the last 1,440 local summaries and lets you clear them. Repeated counts may represent the same files.
- **How it works** explains the indicators and coverage limits.
- Closing the window leaves the shield in the menu bar. Use it to reopen, pause or quit. Scans run roughly once a minute while awake. Launch the app again after logging in. No login item is installed.

## Interpretation and privacy

The dashboard is read-only with respect to Claude, network settings and the hosts file. It uses its own worker and does not need the CLI to be running. It checks for the CLI's existing tagged rule for s-cdn.anthropic.com. Only when both entries are present does it ask the macOS resolver for that name. A verified result requires both expected sink addresses and no others. It cannot establish that every connection is blocked. The optional CLI rule applies to the whole Mac and may affect sign-in.

Sift pixel counts are cached matching responses. Glistening Summit is monitor-only. Its code markers and possible schedule remnants do not establish execution. No live traffic, blocked request counts, message contents or server-side processing can be inferred from these totals.

The scanner checks the current user's Claude Desktop HTTP cache, shared dictionary and local storage under Library/Application Support/Claude. It reads selected Chromium records, skips files larger than 8 MiB and limits decompression to 8 MiB. Profile differences, unsupported formats, inaccessible folders and eviction affect results. The chart uses up to 2,048 file times per series. The app stores only summary counts, check status and scan times in local preferences. No telemetry or remote logging is included.

## Build from this directory

On an Apple Silicon Mac with Xcode developer tools and [Blood](https://github.com/anomalyco/blood) 0.0.26 on PATH, run the following commands. The build creates a local build directory, tests the scanner on synthetic inputs and signs the app locally. Move any previous app out of build before rebuilding.

```sh
bash build-dashboard.sh
"build/Claude Privacy Watch.app/Contents/MacOS/PrivacyWatch" --self-test
```

The optional self-test makes three local scans, checks DNS classification, pause and resume, and leaves scan history unchanged. Keep private cache contents and scan data out of issue reports.
