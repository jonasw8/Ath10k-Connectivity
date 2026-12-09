import Foundation

@main
enum NetworkSwitchTests {
    static func main() {
        var connected = NetworkSwitchPolicy.State()
        connected.session = true; connected.link = true; connected.canDisconnect = true
        connected.scanValid = true; connected.targetVisible = true
        var p = NetworkSwitchPolicy(now: 0)
        precondition(p.advance(connected, now: 0) == .disconnect)
        precondition(p.advance(connected, now: 1) == .wait)
        precondition(p.advance(connected, now: 2) == .disconnect) // Refused command may retry.
        var draining = connected; draining.canDisconnect = false
        precondition(p.advance(draining, now: 3) == .wait)
        var pending = draining; pending.link = false; pending.canCancel = true
        precondition(p.advance(pending, now: 4) == .disconnect) // Cancel an in-progress old association.
        var ready = NetworkSwitchPolicy.State()
        ready.scanValid = true; ready.targetVisible = true; ready.canConnect = true
        precondition(p.advance(ready, now: 4) == .connect)
        var associating = ready; associating.session = true
        precondition(p.advance(associating, now: 5) == .wait)
        associating.link = true; associating.connectedToTarget = true
        precondition(p.advance(associating, now: 6) == .complete)

        var scan = connected; scan.scanning = true
        p = NetworkSwitchPolicy(now: 0)
        precondition(p.advance(scan, now: 0) == .cancelScan)
        precondition(p.advance(scan, now: 1) == .wait)
        precondition(p.advance(connected, now: 2) == .disconnect)
        var cold = ready; cold.scanValid = false
        precondition(p.advance(cold, now: 3) == .refresh)
        cold.scanning = true
        precondition(p.advance(cold, now: 4) == .wait) // Never cancel our own fresh scan.
        precondition(p.advance(ready, now: 5) == .connect)
        associating.sessionFailed = true; associating.link = false
        precondition(p.advance(associating, now: 6) == .fail(.connectionFailed))

        p = NetworkSwitchPolicy(now: 0)
        var missing = ready; missing.targetVisible = false
        precondition(p.advance(missing, now: 1) == .fail(.missingTarget))
        p = NetworkSwitchPolicy(now: 0)
        precondition(p.advance(connected, now: 45) == .fail(.timeout))
        p = NetworkSwitchPolicy(now: 0)
        precondition(p.advance(ready, now: 44) == .connect)
        associating.sessionFailed = false
        precondition(p.advance(associating, now: 65) == .wait) // Full handshake budget after slow teardown.
        precondition(p.advance(associating, now: 74) == .fail(.timeout))
        for blocked in 0..<3 {
            p = NetworkSwitchPolicy(now: 0)
            var state = ready
            if blocked == 0 { state.enabled = false }
            if blocked == 1 { state.available = false }
            if blocked == 2 { state.sleeping = true }
            precondition(p.advance(state, now: 1) == .fail(.interrupted))
        }
        // No combination may connect before scan, teardown and readiness gates.
        for bits in 0..<1024 {
            p = NetworkSwitchPolicy(now: 0)
            var s = NetworkSwitchPolicy.State()
            s.enabled = bits & 1 != 0; s.available = bits & 2 != 0; s.sleeping = bits & 4 != 0
            s.scanning = bits & 8 != 0; s.session = bits & 16 != 0; s.link = bits & 32 != 0
            s.canConnect = bits & 64 != 0; s.scanValid = bits & 128 != 0; s.targetVisible = bits & 256 != 0
            s.canDisconnect = bits & 512 != 0
            if p.advance(s, now: 1) == .connect {
                precondition(s.enabled && s.available && !s.sleeping && !s.scanning && !s.session && !s.link)
                precondition(s.canConnect && s.scanValid && s.targetVisible)
            }
        }
        let target = ap("same", index: 1)
        let moved = ap("same", index: 9)
        precondition(NetworkSwitchTarget.resolve(target, in: [moved], hiddenSSIDAvailable: true)?.index == 9)
        precondition(NetworkSwitchTarget.resolve(target, in: [], hiddenSSIDAvailable: true) == nil)
        precondition(NetworkSwitchTarget.resolve(target, in: [ap("different")], hiddenSSIDAvailable: true) == nil)
        precondition(NetworkSwitchTarget.resolve(target, in: [ap("same", secure: false)], hiddenSSIDAvailable: true) == nil)
        precondition(NetworkSwitchTarget.resolve(target, in: [ap("same", supported: false)], hiddenSSIDAvailable: true) == nil)
        precondition(NetworkSwitchTarget.resolve(ap("café"), in: [ap("cafe\u{301}")], hiddenSSIDAvailable: true) == nil)
        let hidden = ap("", hidden: true)
        precondition(NetworkSwitchTarget.resolve(target, in: [hidden], hiddenSSIDAvailable: false) == nil)
        precondition(NetworkSwitchTarget.resolve(target, in: [hidden], hiddenSSIDAvailable: true)?.credentialID == target.credentialID)
        print("Network switch policy passed: asynchronous teardown/scan gates, retries, own-scan wait, handshake budget, interruption, 1024 state combinations and fresh BSSID/SSID/security/index resolution.")
    }
    static func ap(_ name: String, index: Int = 0, secure: Bool = true, supported: Bool = true, hidden: Bool = false) -> WiFiNetwork {
        WiFiNetwork(id: "00:11:22:33:44:55", index: index, credentialID: Data(name.utf8).base64EncodedString(),
                    name: name, bssid: "00:11:22:33:44:55", channel: 36, signal: -50,
                    security: secure ? "WPA2 AES" : "open", secure: secure, supported: supported, hidden: hidden)
    }
}
