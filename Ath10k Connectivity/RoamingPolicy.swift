import Foundation
enum RoamingPolicy {
    // RSSI is estimated from SNR. Conservative hysteresis avoids AP ping-pong.
    static func eligible(current: Int, candidate: Int) -> Bool {
        current != Int(Int32.min) && candidate != Int(Int32.min) && current <= -70 &&
            candidate >= -75 && candidate - current >= 12
    }
}
