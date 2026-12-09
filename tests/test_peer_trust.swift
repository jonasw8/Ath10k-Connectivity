@main enum PeerTrustTests {
    static func main() {
        var trust = AgentPeerTrust()
        var checks = 0
        func allowed(_ pid: Int32 = 42, sameUser: Bool = true, force: Bool = false,
                     valid: Bool = true) -> Bool {
            trust.validate(processID: pid, sameUser: sameUser, force: force) {
                checks += 1
                return valid
            }
        }
        for _ in 0..<240 { precondition(allowed()) }
        precondition(checks == 1, "Stable connection must validate its signature once")
        precondition(allowed(force: true)); precondition(checks == 2)
        precondition(!allowed(force: true, valid: false)); precondition(checks == 3)
        precondition(!allowed(valid: false)); precondition(checks == 4)
        precondition(allowed()); precondition(checks == 5)
        precondition(!allowed(sameUser: false)); precondition(checks == 5)
        precondition(allowed()); precondition(checks == 6)
        precondition(!allowed(0)); precondition(checks == 6)
        precondition(!allowed(-1)); precondition(checks == 6)
        precondition(allowed(43)); precondition(checks == 7)
        precondition(!allowed(44, valid: false)); precondition(checks == 8)
        precondition(allowed(43)); precondition(checks == 9)
        trust.reset()
        precondition(allowed(43)); precondition(checks == 10)
        trust.reset()
        precondition(!allowed(43, valid: false)); precondition(checks == 11)
        print("Peer trust passed: cached reads, forced commands, changed UID/PID, failures and connection reset.")
    }
}
