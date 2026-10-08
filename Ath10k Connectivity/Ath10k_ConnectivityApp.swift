import SwiftUI
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // One GUI model, shared by the status menu and the retained main window.
    private(set) lazy var model = NetworkModel()
    private var mainWindowController: NSWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        showMainWindow()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showMainWindow()
        // The explicit window above has handled the Finder's reopen event.
        return false
    }
    func showMainWindow() {
        if mainWindowController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 700),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false)
            window.title = "Ath10k Connectivity"
            window.identifier = NSUserInterfaceItemIdentifier("Ath10kConnectivityMainWindow")
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.contentViewController = NSHostingController(rootView: ContentView(model: model))
            window.contentMinSize = NSSize(width: 760, height: 640)
            if !window.setFrameUsingName("Ath10kConnectivityMainWindow") { window.center() }
            window.setFrameAutosaveName("Ath10kConnectivityMainWindow")
            mainWindowController = NSWindowController(window: window)
        }
        guard let controller = mainWindowController, let window = controller.window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.unhide(nil)
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        NSLog("Ath10k Connectivity: GUI window visible=%d", window.isVisible ? 1 : 0)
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
    func applicationWillTerminate(_ notification: Notification) { model.shutdown() }
}

@MainActor
struct Ath10k_ConnectivityApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        MenuBarExtra {
            AthMenu(model: delegate.model, openMain: delegate.showMainWindow)
        } label: {
            AthMenuLabel(model: delegate.model)
        }
    }
}

@MainActor
struct AthMenuLabel: View {
    @ObservedObject var model: NetworkModel
    var body: some View {
        Label("Ath10k Connectivity", systemImage: model.linkUp ? "wifi" : "wifi.slash")
            .labelStyle(.iconOnly)
    }
}

@main
enum ConnectivityMain {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--agent") { ConnectionAgentServer.run() }
        else {
            NSLog("Ath10k Connectivity: starting GUI")
            Ath10k_ConnectivityApp.main()
        }
    }
}

@MainActor
struct AthMenu: View {
    @ObservedObject var model: NetworkModel
    let openMain: @MainActor () -> Void
    var body: some View {
        Text(model.linkUp ? model.connectedSSID : L10n.text("Wi-Fi desconectado"))
        if model.linkUp {
            Text(model.addresses.ipv4.first ?? (model.addresses.ipv6.first ?? L10n.text("Aguardando endereço IP…")))
            Text(model.internet.localizedDescription)
            Button(L10n.text("Desconectar")) { model.disconnect() }.disabled(!model.canDisconnect)
        } else if model.canCancel { Button(L10n.text("Cancelar conexão")) { model.cancel() } }
        Divider()
        ForEach(Array(model.sortedNetworks.prefix(20))) { network in
            Button {
                if !model.connectFromMenu(network) { openMain() }
            } label: {
                Label(L10n.format("%@ · %@ · canal %ld", network.name, network.band, network.channel), systemImage: network.secure ? "lock.fill" : "wifi")
            }.disabled(!network.connectable)
        }
        if model.networks.isEmpty { Text(model.scanning ? L10n.text("Pesquisando redes…") : L10n.text("Nenhuma rede disponível")) }
        Button(model.scanning ? L10n.text("Cancelar busca") : L10n.text("Pesquisar redes")) { model.refresh() }.disabled(!model.available)
        if model.autoJoinPaused { Button(L10n.text("Retomar conexão automática")) { model.resumeAutoJoin() } }
        Divider()
        Button(L10n.text("Redes, preferências e diagnóstico…")) { openMain() }
        Button(L10n.text("Sobre Ath10k Connectivity")) { NSApp.orderFrontStandardAboutPanel(nil); NSApp.activate(ignoringOtherApps: true) }
        Button(L10n.text("Sair do Ath10k Connectivity")) { NSApp.terminate(nil) }
    }
}
