# Claude Privacy Watch for Mac

A standalone dashboard with a Blood scanner and native SwiftUI window. Independent project, unaffiliated with Anthropic or Sift.

## Run

Use the supplied version 1.5.0 archive on Apple Silicon with macOS 15 or later. Unzip it, copy Claude Privacy Watch to Applications and open it. This build is ad hoc signed and has no Apple notarization. If macOS blocks the downloaded app, review the code and build locally. No administrator password, separate CLI process or Blood installation is required to run the app.

- **Overview** shows installed checks, cache evidence and local DNS status separately. Click a check to open Findings. Choose 7 or 14 days and hover over a day for file counts. The ridge is decorative. The chart represents file changes, not network traffic.
- **Findings** shows the evidence behind each check and explains the limits of the result.
- **Scan history** keeps up to 1,440 summaries. Filter by **For review** or **New scripts**. Select a row and choose **Copy summary** to put the scan’s date, version, results and counts on the clipboard. Clearing history keeps the notification baseline.
- **Field guide** explains scope, privacy and alert behavior. See the [design language](DESIGN.md) for interface conventions.
- Press Command-R to scan or resume. Use the sidebar to pause and open notification settings.
- Closing the window leaves the shield in the menu bar. Use it to reopen, pause or quit. Scans run roughly once a minute while awake. Launch the app again after logging in. No login item is installed.

## Possible fingerprinting in 1.5.0

The dashboard checks for nearby combinations of at least three types of code involving graphics readback, audio rendering, device properties and reporting. It looks within roughly 4 KiB on either side of a graphics or audio marker. This works without a particular project name. Legitimate graphics, performance testing or adjacent unrelated code can match. Code that is hidden, split across files, native, or never cached may escape detection.

- **Installed** checks the two Claude archives described below. A new match alerts once per affected version. A clear scan resets this alert.
- **Cached files** counts matching scripts or dictionary records. The first scan establishes a baseline. Each later scan groups previously unseen matching content into one alert, even without a Claude update. This includes known Summit names as well as possible fingerprinting. Cache changes can reflect old content being reloaded. The scanner does not intercept traffic or determine who wrote or ran code.
- **Coverage** includes selected Chromium v5 JavaScript responses from claude.ai, assets.claude.ai and assets-proxy.anthropic.com, plus local shared dictionary records. The scanner handles plain data and supported gzip, Brotli and Zstandard responses. It tracks up to 2,048 matches per scan and retains up to 8,192 non-security checksums locally for deduplication, separately from history. Checksums can collide. An updated bundle containing an unchanged match can alert again.

## Glistening Summit in 1.5.0

The app checks /Applications/Claude.app at startup and once a minute while awake and monitoring. It rereads app.asar and ion-dist.asar when the files or Info.plist change. The four exact names checked are glistening_summit, glisteningSummit, Glistening Summit and SendBrowserReport.

- **Detected** means at least one of those names appears in the installed archives. It does not prove execution or transmission.
- **Historical** means only cache or storage traces were found. These can be recent and do not rule out remotely delivered code.
- **Absent** means no known markers were found in the files checked.
- **Incomplete** means the installed check was clear but some local cache files were skipped or unavailable.
- **Unavailable** means the installed check could not be completed. Older history rows are labeled Legacy.

Allow notifications in System Settings → Notifications → Claude Privacy Watch for banners. If permission is unavailable the app uses a dialog instead. An affected version produces one alert, including after a restart if it has not already been alerted. A clean package scan resets the alert. History includes the Claude version and status. The last alerted version is stored separately to avoid duplicate alerts. Renamed, compressed or remotely delivered code can escape detection.

## Interpretation and privacy

The dashboard is read-only with respect to Claude, network settings and the hosts file. It uses its own worker and does not need the CLI to be running. It checks for the CLI's existing tagged rule for s-cdn.anthropic.com. Only when both entries are present does it ask the macOS resolver for that name. A verified result requires both expected sink addresses and no others. It cannot establish that every connection is blocked. The optional CLI rule applies to the whole Mac and may affect sign-in.

Sift pixel counts are cached matching responses. Glistening Summit is monitor-only. Its code markers and possible schedule remnants do not establish execution. No live traffic, blocked request counts, message contents or server-side processing can be inferred from these totals.

The scanner checks the current user's Claude Desktop HTTP cache, shared dictionary and local storage under Library/Application Support/Claude. It reads selected Chromium records, skips files larger than 8 MiB and limits decompression to 8 MiB. Profile differences, unsupported formats, inaccessible folders and eviction affect results. The chart uses up to 2,048 file times per series. The app stores summary counts, check status, versions, deduplication checksums and scan times in local preferences. No telemetry or remote logging is included.

## Build from this directory

On an Apple Silicon Mac with Xcode developer tools and [Blood](https://github.com/anomalyco/blood) 0.0.26 on PATH, run the following commands. The build creates a local build directory, tests the scanner on synthetic inputs and signs the app locally. Move any previous app out of build before rebuilding.

```sh
bash build-dashboard.sh
"build/Claude Privacy Watch.app/Contents/MacOS/PrivacyWatch" --self-test
```

Run `bash test-summit.sh` for synthetic update tests. The optional self-test makes three local scans, checks DNS classification, pause and resume, and leaves scan history unchanged. Keep private cache contents and scan data out of issue reports.
