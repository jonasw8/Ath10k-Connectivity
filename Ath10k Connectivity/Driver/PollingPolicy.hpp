#pragma once

namespace AthApp {
// The agent must keep servicing EAPOL even when no GUI is running.
struct DriverPollingState {
    bool running = false;
    bool sleeping = false;
    bool driverOpen = false;
    bool urgent = false;
    bool scanning = false;
    bool session = false;
    bool secure = false;
    bool linkUp = false;
    bool authorized = false;
    bool disconnecting = false;
    bool securityBusy = false;
};

inline double driverPollingInterval(const DriverPollingState &state) {
    if (!state.running || state.sleeping) return 0.0;
    if (!state.driverOpen) return 2.0;
    if (state.urgent || state.scanning || state.disconnecting || state.securityBusy ||
        (state.session && (!state.authorized || !state.linkUp))) return 0.1;
    // Bound EAPOL pickup latency during an otherwise quiet WPA2 connection.
    if (state.session && state.secure && state.linkUp) return 0.25;
    return 1.0;
}

inline double driverPollingTolerance(double interval) {
    return interval * 0.1;
}
}
