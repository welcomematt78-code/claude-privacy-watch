# Claude Privacy Watch releases

For every completed program change, publish a matching GitHub release in welcomematt78-code/claude-privacy-watch. Increase CFBundleVersion and the release version in dashboard/Info.plist, and keep the dashboard label and README in sync. Never reuse a published tag.

Run the dashboard build, the packaged --self-test and bash dashboard/test-summit.sh. Verify the signature and the version of the zipped app. Keep local scan data, preferences, paths, credentials and build directories out of Git and release assets.

Push the reviewed source to main, tag that exact commit as v<version>, and publish the Apple Silicon app ZIP, dashboard source ZIP and SHA256SUMS with release notes including the build number. Verify the latest release, tag, assets and checksums against the tested files. Report publication failures explicitly.

Keep Windows and Mac release numbers synchronized. Update windows/PrivacyWatch.csproj, the Windows version labels and both guides. Run dotnet run --project windows/tests -c Release and dotnet publish windows/PrivacyWatch.csproj -c Release. Include the Windows x64 ZIP, notices, and source for both apps. On Windows, run windows/Test-Release.ps1 with the published executable. If Windows testing is unavailable, mark that asset as a preview and state the untested areas explicitly.
