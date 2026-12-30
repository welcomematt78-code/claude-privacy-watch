# Claude Privacy Watch for Windows

**Version 1.5.0 · Build 150 · Windows x64 preview**

This build targets Windows 10 and 11 on Intel and AMD x64 PCs. It includes its own .NET runtime. The scanner was tested on synthetic inputs and local Claude data. The Windows interface, installation, package discovery, notification area and administrator prompt still need verification on a Windows PC. This is an independent, unsigned application. Windows may display a publisher warning. If uncertain, review and build the source. Keep Windows security controls enabled.

## Get started

1. Extract the entire Windows ZIP. If upgrading, exit Privacy Watch using its notification-area menu first.
2. Open **PrivacyWatch.exe**. Choose **Yes** to install for your account under `%LOCALAPPDATA%\Programs\Claude Privacy Watch` and create a Start menu shortcut. **No** runs the extracted copy. **Cancel** exits. Keep the executable in a stable location if you use it without installation.
3. Start Claude Desktop and select **Scan now**. The first cache scan establishes a baseline. An unavailable check means the files could not be checked. It is not evidence of a clean installation.
4. Under **Settings**, enable startup if desired. Enable Windows notifications to see popups. Closing the window leaves the app running. Double-click the blue shield in the notification area to return. Right-click it to pause or exit.

## Using the dashboard

- **Overview** separates installed evidence, local traces and the Sift domain check. The blue ridge is decorative. The chart counts files by last change date. Hover over a day for totals or switch between 7 and 14 days.
- **Findings** explains what triggered a result. Choose any overview card to open its evidence.
- **Scan history** lists up to 1,440 summaries. Use **For review** to include installed matches, new cached scripts, incomplete package checks, missing folders and unverified DNS. **New scripts** isolates newly observed matching content. Select a scan to copy its summary.
- **Field guide** explains the monitoring limits. **Ctrl+1** through **Ctrl+5** select the five sections. **Ctrl+R** scans or resumes monitoring.
- **Settings** controls startup, links to Windows notification options, and offers an optional Sift block. The block changes the Windows hosts file for all users and may disrupt sign-in. It requires separate confirmation and administrator permission. Only two tagged entries for s-cdn.anthropic.com are managed. A backup is saved beside the hosts file. Conflicting entries are left untouched. A verified result requires both expected sink addresses. Other resolvers may still connect.

## What gets checked

Privacy Watch looks for a running Claude Desktop installation, common per-user folders and packaged Windows apps. It checks app.asar and ion-dist.asar, plus the most recently modified supported Claude cache in Roaming or a package’s LocalCache. Support for paths, formats and profile layouts is best effort. The scanner checks selected Chromium v5 JavaScript responses, shared dictionary files and local storage. It skips unreadable or oversized cache files and limits decoded data to 8 MiB. Matching content is checked for known Summit names and combinations of graphics, device, audio and reporting operations within roughly 4 KiB of a graphics or audio marker.

Installed matches alert once per affected version and reset after a clear check. New matching cache content alerts after the baseline, even without an update. Content hashes are kept separately from history for deduplication. Up to 2,048 matching hashes per scan and 8,192 recent hashes are tracked. Legitimate code may match. Uncached, obfuscated or split code can escape detection. A match cannot establish execution or transmission. The dashboard does not inspect live traffic or block Glistening Summit.

Summaries and hashes stay in `%LOCALAPPDATA%\ClaudePrivacyWatch\history.json`. Clearing scan history retains the notification baseline. No script bodies or chat contents are stored. This utility is unaffiliated with Anthropic and Sift.

## Remove

Disable startup and undo the optional Sift rule in Settings if enabled. Exit via the notification area. Delete the installed program folder and the Claude Privacy Watch shortcut under `%APPDATA%\Microsoft\Windows\Start Menu\Programs`. Remove the separate history folder only if you wish to erase all saved summaries and the alert baseline.

## Build and test

With the .NET 10 SDK, from the windows source directory run:

```powershell
dotnet run --project tests -c Release
dotnet publish PrivacyWatch.csproj -c Release -o publish
.\Test-Release.ps1 -Executable .\publish\PrivacyWatch.exe
```

Run the last step on Windows with Privacy Watch closed. The smoke test constructs the dashboard views with synthetic data, without installing, scanning personal files or changing network settings. Also validate a real Claude installation, pause/resume, tray alerts and startup in a disposable Windows user account before wider deployment.
