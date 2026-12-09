import Foundation

// Metadata only. Credentials remain in the engine and never enter snapshots.
struct NetworkSwitchPolicy: Sendable {
    enum Phase: Equatable, Sendable { case draining, refreshing, connecting }
    enum Failure: Equatable, Sendable { case interrupted, timeout, missingTarget, connectionFailed }
    enum Action: Equatable, Sendable {
        case wait, cancelScan, disconnect, refresh, connect, complete
        case fail(Failure)
    }
    struct State: Sendable {
        var enabled = true, available = true, sleeping = false
        var scanning = false, session = false, link = false
        var canConnect = false, canDisconnect = false, canCancel = false
        var scanValid = false, targetVisible = false, connectedToTarget = false
        var sessionFailed = false
    }
    private(set) var phase = Phase.draining
    private var deadline: TimeInterval
    private var nextCancel = -TimeInterval.infinity
    private var nextDisconnect = -TimeInterval.infinity
    private var nextRefresh = -TimeInterval.infinity

    init(now: TimeInterval) { deadline = now + 45 }

    mutating func advance(_ state: State, now: TimeInterval) -> Action {
        guard state.enabled, state.available, !state.sleeping else { return .fail(.interrupted) }
        guard now < deadline else { return .fail(.timeout) }
        if phase == .connecting {
            if state.link && state.connectedToTarget { return .complete }
            if !state.session || state.sessionFailed { return .fail(.connectionFailed) }
            return .wait
        }
        if phase == .refreshing {
            // This is our own replacement scan. Wait for it; do not cancel it.
            if state.scanning { return .wait }
            if !state.scanValid {
                if now >= nextRefresh { nextRefresh = now + 3; return .refresh }
                return .wait
            }
            phase = .draining
        }
        if state.scanning {
            if now >= nextCancel { nextCancel = now + 2; return .cancelScan }
            return .wait
        }
        if state.session || state.link {
            // Readiness becomes false during accepted teardown. A refused
            // command may be retried at a bounded rate, never by forced reset.
            if (state.canDisconnect || state.canCancel) && now >= nextDisconnect {
                nextDisconnect = now + 2
                return .disconnect
            }
            return .wait
        }
        if !state.scanValid {
            phase = .refreshing
            nextRefresh = now + 3
            return .refresh
        }
        guard state.canConnect else { return .wait }
        guard state.targetVisible else { return .fail(.missingTarget) }
        phase = .connecting
        deadline = now + 30 // Preserve the driver's full 25-second handshake budget.
        return .connect
    }
}

enum NetworkSwitchTarget {
    static func resolve(_ requested: WiFiNetwork, in rows: [WiFiNetwork], hiddenSSIDAvailable: Bool) -> WiFiNetwork? {
        guard let row = rows.first(where: { $0.bssid == requested.bssid }), row.supported,
              row.secure == requested.secure else { return nil }
        let fresh: WiFiNetwork
        if row.hidden {
            guard hiddenSSIDAvailable, (1...32).contains(requested.name.utf8.count) else { return nil }
            fresh = WiFiNetwork(id: row.id, index: row.index, credentialID: Data(requested.name.utf8).base64EncodedString(),
                                name: requested.name, bssid: row.bssid, channel: row.channel, signal: row.signal,
                                security: row.security, secure: row.secure, supported: row.supported, hidden: true)
        } else { fresh = row }
        guard fresh.credentialID == requested.credentialID else { return nil }
        return fresh
    }
}
