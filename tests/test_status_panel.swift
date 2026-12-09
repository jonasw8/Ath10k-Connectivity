import AppKit
import CoreGraphics
import SwiftUI

@MainActor
private final class Fixture: ObservableObject {
    @Published var paused = false
}

@MainActor
private struct FixtureView: View {
    @ObservedObject var fixture: Fixture
    var body: some View {
        Text(fixture.paused ? "Paused" : "Networks")
            .frame(width: 320, height: fixture.paused ? 124 : 420)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@main
enum StatusPanelTests {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let fixture = Fixture()
        let controller = StatusPanelController()
        controller.setContent(FixtureView(fixture: fixture))
        defer { controller.invalidate() }
        settle()
        controller.show()
        settle()
        guard let panel = app.windows.first(where: { $0.identifier?.rawValue == "Ath10kConnectivity.StatusPanel" }) else {
            fatalError("Panel not found; run from a graphical macOS session.")
        }
        precondition(panel.isVisible && !panel.styleMask.contains(.titled))
        expectHeight(420, panel: panel)
        let top = panel.frame.maxY
        for paused in [true, false, true, false, true] {
            fixture.paused = paused
            // No manual resize/refresh: the production host must react to the
            // changed SwiftUI intrinsic size while the panel remains open.
            expectHeight(paused ? 124 : 420, panel: panel)
            precondition(abs(panel.frame.maxY - top) < 1)
        }
        controller.close()
        fixture.paused = false
        expectHeight(420, panel: panel)
        precondition(!panel.isVisible)
        controller.show(); settle()
        precondition(panel.isVisible)
        expectHeight(420, panel: panel)
        panel.performClose(nil); settle()
        precondition(!panel.isVisible)
        controller.show(); settle()
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: panel)
        precondition(!panel.isVisible)
        controller.show(); settle()
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        fixture.paused = true
        expectHeight(124, panel: panel)
        fixture.paused = false
        expectHeight(420, panel: panel)
        precondition(!panel.isVisible)
        controller.show(); settle()
        precondition(panel.isVisible)
        expectHeight(420, panel: panel)
        print("Native status panel passed: automatic intrinsic resizing, top-pinned host, pause/resume, stable top, hidden updates, reopen, close/key loss and sleep dismissal.")
    }
    @MainActor private static func expectHeight(_ height: CGFloat, panel: NSWindow) {
        let deadline = Date().addingTimeInterval(2)
        while abs(panel.frame.height - height) >= 1 && Date() < deadline { settle() }
        precondition(abs(panel.frame.height - height) < 1, "Panel did not follow the intrinsic height")
        guard let container = panel.contentView, let host = container.subviews.first else { fatalError("Missing host") }
        precondition(abs(host.frame.height - height) < 1, "Host must retain its natural height")
        let rect = host.convert(host.bounds, to: container)
        precondition(abs(rect.maxY - container.bounds.maxY) < 1, "Wi-Fi header must stay at the top")
    }
    @MainActor private static func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }
}
