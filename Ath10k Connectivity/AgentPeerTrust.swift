// Owned by one ConnectionAgentClient on its main actor. A new XPC connection,
// interruption or invalidation always resets this cache, even if the PID repeats.
struct AgentPeerTrust {
    private var verifiedProcessID: Int32?

    mutating func reset() { verifiedProcessID = nil }

    mutating func validate(processID: Int32, sameUser: Bool, force: Bool = false,
                           check: () -> Bool) -> Bool {
        guard sameUser, processID > 0 else { reset(); return false }
        if !force, verifiedProcessID == processID { return true }
        guard check() else { reset(); return false }
        verifiedProcessID = processID
        return true
    }
}
