import SwiftUI
import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private(set) lazy var model = NetworkModel()
    private var statusPanel: StatusPanelController?
    private var panelControllers: [AppPanel: NSWindowController] = [:]
    private var statusUpdates: AnyCancellable?
    private var launchInBackground = false

    func applicationWillFinishLaunching(_ notification: Notification) { captureLaunchOrigin() }
    func applicationDidFinishLaunching(_ notification: Notification) {
        captureLaunchOrigin()
        NSApp.setActivationPolicy(.accessory)
        _ = model
        prepareStatusPanel()
        if !launchInBackground { showMainWindow() }
        else { NSLog("Ath10k Connectivity: background launch; panel remains closed") }
    }
    private func captureLaunchOrigin() {
        launchInBackground = launchInBackground || AppLaunchPolicy.startsInBackground(
            arguments: CommandLine.arguments, event: NSAppleEventManager.shared().currentAppleEvent)
    }
    private func prepareStatusPanel() {
        guard statusPanel == nil else { return }
        let panel = StatusPanelController()
        panel.setContent(CompactNetworkPanel(model: model,
            open: { [weak self] in self?.showPanel($0) },
            showAbout: { [weak self] in self?.showAbout() }))
        panel.setEnabled(model.wifiEnabled)
        statusPanel = panel
        statusUpdates = model.$wifiEnabled.removeDuplicates().sink { [weak panel] enabled in
            Task { @MainActor in panel?.setEnabled(enabled) }
        }
        prepareApplicationMenu()
    }
    private func prepareApplicationMenu() {
        let menu = NSMenu()
        let root = NSMenuItem()
        let application = NSMenu()
        let about = NSMenuItem(title: L10n.text("Sobre Ath10k Connectivity"), action: #selector(showAboutAction(_:)), keyEquivalent: "")
        about.target = self
        application.addItem(about)
        application.addItem(.separator())
        application.addItem(NSMenuItem(title: L10n.text("Fechar janela"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        application.addItem(NSMenuItem(title: L10n.text("Sair do Ath10k Connectivity"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        root.submenu = application
        menu.addItem(root)
        NSApp.mainMenu = menu
    }
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if AppLaunchPolicy.isAutomaticEvent(NSAppleEventManager.shared().currentAppleEvent) { return false }
        showMainWindow()
        return false
    }
    func showMainWindow() {
        // Launch and Finder reopening use the actual status panel. No separate
        // transparent NSWindow, empty ScrollView or saved title-bar frame.
        prepareStatusPanel()
        statusPanel?.show()
    }
    @objc private func showAboutAction(_ sender: Any?) { showAbout() }
    func showAbout() { statusPanel?.close(); AppAbout.show() }
    func showPanel(_ panel: AppPanel) {
        statusPanel?.close()
        if panelControllers[panel] == nil {
            let size: NSSize
            switch panel {
            case .connection: size = NSSize(width: 560, height: 500)
            case .knownNetworks: size = NSSize(width: 600, height: 480)
            case .preferences: size = NSSize(width: 620, height: 620)
            case .diagnostics: size = NSSize(width: 680, height: 480)
            }
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = panel.title
            window.identifier = NSUserInterfaceItemIdentifier("Ath10kConnectivity." + panel.rawValue)
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.delegate = self
            window.contentViewController = NSHostingController(
                rootView: ContentView(model: model, panel: panel, open: showPanel))
            window.center()
            panelControllers[panel] = NSWindowController(window: window)
        }
        guard let controller = panelControllers[panel], let window = controller.window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.unhide(nil)
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === panelControllers[.connection]?.window {
            model.password = ""; model.hiddenSSID = ""; model.credentialMessage = ""
        }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !model.usesAgent && (model.canDisconnect || model.canCancel) {
            let alert = NSAlert()
            alert.messageText = L10n.text("Encerrar a conexão Wi-Fi?")
            alert.informativeText = L10n.text("O app mantém a autenticação e a renovação das chaves. Sair encerra a conexão.")
            alert.addButton(withTitle: L10n.text("Sair")); alert.addButton(withTitle: L10n.text("Cancelar"))
            if alert.runModal() != .alertFirstButtonReturn { return .terminateCancel }
        }
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) {
        statusUpdates?.cancel()
        statusPanel?.invalidate()
        model.shutdown()
    }
}

@main
enum ConnectivityMain {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--agent") { ConnectionAgentServer.run() }
        else {
            let application = NSApplication.shared
            let delegate = AppDelegate()
            application.setActivationPolicy(.accessory)
            application.delegate = delegate
            withExtendedLifetime(delegate) { application.run() }
        }
    }
}
