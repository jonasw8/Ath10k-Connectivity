# Validation — Connectivity 2.0.0, build 19

The functional baseline is Ath10k Connectivity 1.1.4/build 18 (ZIP SHA256 `1556d64809c1e8062616a92466a8f6aa5646f4b859ca40feae2a630a746f59e7`). Version 2.0.0 changes metadata, metadata-check expectations and documentation. All application Swift, Objective-C/C++, headers and assets are byte-identical to 1.1.4. A user reported that 1.1.4 was good in real use; the report did not enumerate a complete test matrix.

The requested cumulative comparison uses the actual 1.0.0/build 11 app directory in Ath10k-STA-0.0.91-Connectivity-1.0.0.zip (saved revision 4; ZIP SHA256 `8d1029b1233a05d8e3b47e1e9e9c8bcf1ffc20152f234c9a33ce0a747887fcd3`). Only its application directory is compared. Kext contents are outside this package.

## Checks for this version promotion

- Localization/metadata: 188 keys × three languages, 172 lookups, printf argument compatibility and version 2.0.0/build 19 in both configurations.
- Seven bundle-checker scenarios with stand-ins for macOS tools; these do not test a real Mach-O executable, signature or Xcode build.
- Shell syntax for all scripts.
- Functional source comparison with 1.1.4.
- Byte comparison with the actual 1.0.0 app, full source ZIP readback and update ZIP overlay. The overlay must reproduce every file of 2.0.0, including script execution modes, from that baseline.

Actual outcomes are in validation-200.json/log and PACKAGE-VERIFICATION-2.0.0.json. Security/scan-freshness, polling and linkage checks passed for the unchanged 1.1.4 sources; their earlier results remain in validation-114.json/log. They were not rerun for a version-only promotion.

No Swift compiler, macOS SDK or Xcode is installed on this host. Native Swift tests/builds and hardware tests of 2.0.0 were not run here. The positive 1.1.4 user report is not a native build result for the renumbered package.

## On the Mac

```sh
./scripts/validate-macos.sh
ATH10K_RUN_UI_TESTS=1 sh scripts/test-status-panel-macos.sh
./scripts/build-app.sh
./scripts/install-app.sh
```

Run from the graphical user session with full Xcode. Build/install the GUI and agent together from this archive. Confirm About reports 2.0.0/build 19 and that the old agent is replaced. The installer restarts the Wi-Fi connection.

For regression coverage, verify Wi-Fi pause/enable, panel size and header/footer visibility, hidden updates during sleep/wake, Finder reopening, silent login, menus, settings, About and multiple displays. Switch between saved and unsaved open/WPA2 networks, correct invalid passwords before switching, test a scan in progress and cancel queued switches. Confirm the final BSSID, IP address and traffic over the selected network. Check actual sleep recovery, active band/HT/VHT/width, retained profiles and Keychain credentials. Compare optimized Release CPU for both GUI and agent with the panel open/closed; this promotion makes no new performance claim.

The inherited production Swift policy tests and graphical panel tests remain in the package. See RELEASE-1.1.4.md for their design and REPORTER-FOLLOWUP.en.md to collect a failure before restarting.

## GitHub upload

CHANGED-FILES-1.0.0-to-2.0.0.txt lists all modified and added paths. No baseline file is removed. The update ZIP may be extracted over the actual 1.0.0 app directory, or the full source archive may be used. Preserve any repository-specific workflow or other files that are not part of the compared source archives. Binary preview PNGs are included in the ZIPs; the text patch documents its binary/generated exclusions.
