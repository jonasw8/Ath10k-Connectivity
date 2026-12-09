#include "../Ath10k Connectivity/Driver/PollingPolicy.hpp"
#include <cassert>
#include <iostream>

int main() {
    using AthApp::DriverPollingState;
    using AthApp::driverPollingInterval;
    DriverPollingState state{};
    assert(driverPollingInterval(state) == 0.0);
    state.running = true;
    assert(driverPollingInterval(state) == 2.0);
    state.driverOpen = true;
    assert(driverPollingInterval(state) == 1.0);
    state.session = true; state.secure = true; state.linkUp = true; state.authorized = true;
    assert(driverPollingInterval(state) == 0.25);

    // Every sensitive state must override steady-connection throttling.
    for (unsigned mask = 1; mask < 16; ++mask) {
        state.urgent = mask & 1; state.scanning = mask & 2;
        state.disconnecting = mask & 4; state.securityBusy = mask & 8;
        assert(driverPollingInterval(state) == 0.1);
    }
    state.urgent = state.scanning = state.disconnecting = state.securityBusy = false;
    state.authorized = false;
    assert(driverPollingInterval(state) == 0.1);
    state.authorized = true; state.linkUp = false;
    assert(driverPollingInterval(state) == 0.1);
    state.linkUp = true; state.secure = false;
    assert(driverPollingInterval(state) == 1.0);
    state.securityBusy = true; state.sleeping = true;
    assert(driverPollingInterval(state) == 0.0);
    state.sleeping = false; state.running = false;
    assert(driverPollingInterval(state) == 0.0);
    state.running = true; state.driverOpen = false;
    assert(driverPollingInterval(state) == 2.0);
    for (double interval : {0.1, 0.25, 1.0, 2.0}) {
        assert(AthApp::driverPollingTolerance(interval) > 0);
        assert(AthApp::driverPollingTolerance(interval) <= interval * 0.11);
    }
    std::cout << "Polling policy passed: idle, secure link, all urgent combinations, sleep and shutdown.\n";
}
