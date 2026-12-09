# Ath10k Connectivity 2.0.0

[Português brasileiro](README.md)

Version 2.0.0 collects the improvements since 1.0.0 and retains the behavior of 1.1.4, which received positive user feedback in real use. This version promotion updates metadata and documentation without additional functional changes to 1.1.4.

Menu bar app for open and WPA2-Personal/AES networks using Ath10kMac. **Version 2.0.0, build 19**, includes **English, Brazilian Portuguese and Spanish** throughout the window, menu bar, preferences, alerts, connection messages and diagnostics. It follows the macOS application language, with English as fallback.

This release introduces a compact macOS-style Wi-Fi panel with a **Wi-Fi icon + 10K** menu bar label, known networks and collapsible Other Networks. Password entry, band/BSSID selection, saved networks, preferences and diagnostics open in separate retained windows. Networks with identical raw SSID bytes and compatible security share one row; all access points remain individually selectable.

The Wi-Fi switch requests a disconnect and pauses app scans and new connections. **It does not physically power the radio off**; the current driver protocol has no radio-off operation. The agent owns and persists the setting across GUI exits and restarts. The [Ath10kMac](https://github.com/jonasw8/Ath10kMac) protocol, Keychain/profile identifiers and silent login policy remain unchanged. See [RELEASE-2.0.0.md](RELEASE-2.0.0.md).

The active network now shows its actual band, driver-reported HT/VHT mode and negotiated width, such as **2.4 GHz · HT40 · 40 MHz** or **5 GHz · VHT80 · 80 MHz**. Missing PHY metadata is not inferred from the band. About displays **Jonas Wander** and the clickable **github.com/jonasw8** link.

Manual launch and Finder reopening show the anchored status panel. The separate transparent window that could collapse into an empty title bar has been removed. Automatic login starts with the panel closed.

Version 2.0.0 uses the SwiftUI content's intrinsic height and pins the hosting view to the top of a separate container. The panel follows Wi-Fi pause/resume and network-list changes without centering the header in an outdated frame. Layout updates never open a hidden panel. Native compilation and visual confirmation are still pending.

Click another network to switch. If its password is unavailable, enter it in the details before switching; the current connection stays active while you fill it in. The agent closes the previous session, waits for teardown and then starts the new connection. It reuses a valid scan or requests another when needed. A single adapter must end one association before starting the next, so this does not promise uninterrupted Internet access. Cancel, Wi-Fi pause, sleep, recovery and shutdown discard pending switch requests. Normal sleep recovery still uses the existing path.

## Build and install

Requires macOS 13+, Intel x86_64, Python 3 and full Xcode supporting synchronized groups (`objectVersion = 77`). This archive contains sources, without a newly compiled application.

```sh
./scripts/validate-macos.sh
./scripts/build-app.sh
./scripts/install-app.sh
```

Quit the previous GUI before installing. The installer replaces the app in `/Applications`, stops the old user agent and opens the new app through Launch Services. It restarts Wi-Fi. Run it from your graphical session without sudo. If copying requires authorization, stop the agent with `./scripts/uninstall-agent.sh`, copy `build/Build/Products/Release/Ath10k Connectivity.app` using Finder, then open the new app normally. Build/install/run scripts default to **Release**; pass `Debug` explicitly for debugging.

Double-click the app normally. Closing the window retains the connection and menu bar item. Quitting the GUI keeps the service running. To stop/remove it, quit the GUI and run `scripts/uninstall-agent.sh`.

With **Open at login** enabled, an automatic launch should leave the window closed. Open it through the menu bar icon or Finder. The installer's explicit launch continues to display the window.

## Languages

Use **System Settings → General → Language & Region → Applications** to override the system language. Quit and reopen the GUI after changing it. The effective GUI language is passed to the user agent; a language change recreates the agent and restarts Wi-Fi.

Tables are in `Resources/{en,pt-BR,es}.lproj/Localizable.strings`. Actual SSIDs, BSSIDs, credential identifiers, XPC commands and driver error identifiers retain their original values. Saved profiles and Keychain items keep existing identifiers.

To contribute another language, copy a complete table, preserve printf argument types/order, register it in Xcode and both localization helpers, and run `python3 tests/test_localizations.py`.

## CPU usage and validation

Version 1.0.1 caches peer authentication for one XPC connection, checks UID/PID on each response and performs fresh signature validation before commands. Only changed values are published to the GUI. Driver polling uses 100 ms for association, scans and pending key exchanges, 250 ms for stable WPA2 sessions and 1 s for idle/open sessions. The timer stops during suspension. Full IORegistry diagnostics refresh every 5 s.

The GUI and connection agent intentionally use two processes. Compare optimized Release builds using the procedure in [VALIDATION.md](VALIDATION.md). Actual CPU and battery-life gains have not been measured on the affected Mac.

Linux WPA2/rekey, ScanFreshness, polling-policy, linkage, 188 localization keys in three languages and shell checks passed for this revision, along with seven bundle-checker tests using stand-ins for macOS tools. Native Xcode builds, Swift network-switch, active-radio/geometry, network-grouping/command, launch-policy and authentication-cache tests, real XPC behavior, login and GUI/CPU measurements remain to be run on a Mac. `./scripts/validate-macos.sh` includes native build checks. See [RELEASE-2.0.0.md](RELEASE-2.0.0.md) and [VALIDATION.md](VALIDATION.md).

Credentials remain in the user's Keychain, with saved-network autojoin, DHCP/IPv6 through macOS and WPA2 renewal in the background agent. Priorities use 0–100, highest first, per saved profile. Identical SSID/security on 2.4 and 5 GHz share one priority; choose a specific BSSID manually in the connection details. The app retains open/WPA2-Personal STA operation.

The preview folder contains an illustrative light/dark layout reference, not a compiled-app screenshot. See CHANGED-FILES-2.0.0.txt for the current list relative to the 1.0.0 source archive.

The optional graphical integration test is ATH10K_RUN_UI_TESTS=1 sh scripts/test-status-panel-macos.sh. It exercises the production panel and requires a graphical Mac session. It has not been run on this Linux host.
