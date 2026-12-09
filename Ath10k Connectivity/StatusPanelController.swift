import AppKit
import CoreGraphics
import SwiftUI

@MainActor
final class StatusPanelController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = WiFiStatusPanel(contentRect: NSRect(x: 0, y: 0, width: PanelSizePolicy.width, height: 160),
                                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let container = NSView(frame: NSRect(x: 0, y: 0, width: PanelSizePolicy.width, height: 160))
    private let hosting = PanelHostingView(rootView: AnyView(EmptyView()))
    private var layoutScheduled = false
    private var invalidated = false
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var trackingMenus = 0
    private var watching = false

    override init() {
        super.init()
        // Auto Layout gives the host its content's natural height. Pin it to
        // the top of a separate container so a delayed window resize can never
        // center/crop the Wi-Fi header. Do not constrain the host's bottom.
        hosting.sizingOptions = [.intrinsicContentSize]
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.identifier = NSUserInterfaceItemIdentifier("Ath10kConnectivity.StatusPanel")
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.contentView = container
        container.wantsLayer = true
        container.layer?.cornerRadius = 12
        container.layer?.masksToBounds = true
        hosting.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hosting)
        hosting.setContentHuggingPriority(.required, for: .vertical)
        hosting.setContentCompressionResistancePriority(.required, for: .vertical)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor)
        ])
        hosting.layoutChanged = { [weak self] in self?.scheduleLayout() }
        panel.dismiss = { [weak self] in self?.close() }
        if let button = item.button {
            button.title = "10K"
            button.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            button.imagePosition = .imageLeading
            button.imageScaling = .scaleProportionallyDown
            button.target = self
            button.action = #selector(toggle(_:))
            button.setAccessibilityLabel("Ath10k Connectivity")
        }
        setEnabled(true)
    }
    func setContent<Content: View>(_ content: Content) {
        hosting.rootView = AnyView(content)
        refreshLayout()
    }
    func setEnabled(_ enabled: Bool) {
        let image = NSImage(systemSymbolName: enabled ? "wifi" : "wifi.slash", accessibilityDescription: nil)
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 16)
        item.button?.image = image
    }
    private func scheduleLayout() {
        guard !invalidated, !layoutScheduled else { return }
        layoutScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.invalidated else { return }
            self.layoutScheduled = false
            self.refreshLayout()
        }
    }
    func refreshLayout() {
        guard !invalidated else { return }
        container.layoutSubtreeIfNeeded()
        let measured = hosting.frame.height
        let height = PanelSizePolicy.height(Double(measured.isFinite && measured > 0 ? measured : panel.frame.height))
        let frame: NSRect
        if let anchor = anchorRect, let screen = item.button?.window?.screen {
            frame = PanelSizePolicy.frame(anchor: anchor, visibleFrame: screen.visibleFrame, proposedHeight: height)
        } else {
            frame = NSRect(origin: panel.frame.origin, size: NSSize(width: PanelSizePolicy.width, height: height))
        }
        if panel.frame != frame {
            panel.setFrame(frame, display: panel.isVisible)
            panel.invalidateShadow()
        }
        container.layoutSubtreeIfNeeded()
        // No show/orderFront here: hidden panels stay hidden after sleep.
    }
    func show() { show(retry: true) }
    private func show(retry: Bool) {
        guard let button = item.button else { return }
        guard button.window != nil else {
            // One run-loop turn lets a newly created status button attach.
            // This is only requested by an explicit launch/reopen/click.
            if retry { DispatchQueue.main.async { [weak self] in self?.show(retry: false) } }
            return
        }
        refreshLayout()
        NSApp.unhide(nil)
        panel.makeKeyAndOrderFront(nil)
        button.highlight(true)
        startWatching()
    }
    private var anchorRect: NSRect? {
        guard let button = item.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }
    func close() {
        stopWatching()
        panel.orderOut(nil)
        item.button?.highlight(false)
    }
    private func dismissIfOutside() {
        guard panel.isVisible, trackingMenus == 0 else { return }
        let point = NSEvent.mouseLocation
        // Let the status button's own action toggle the panel on mouse-up.
        if panel.frame.contains(point) || anchorRect?.contains(point) == true { return }
        close()
    }
    private func startWatching() {
        guard !watching else { return }
        watching = true
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // AppKit documents that both monitor handlers run on the main thread.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            let consume = MainActor.assumeIsolated {
                guard let self else { return false }
                if event.type == .keyDown {
                    if event.window === self.panel && event.keyCode == 53 { self.close(); return true }
                } else { self.dismissIfOutside() }
                return false
            }
            return consume ? nil : event
        }
        // Mouse events only: no global keyboard capture/accessibility prompt.
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismissIfOutside() }
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(dismissForNotification(_:)), name: NSApplication.didResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(dismissForNotification(_:)), name: NSWindow.didResignKeyNotification, object: panel)
        center.addObserver(self, selector: #selector(repositionForNotification(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(self, selector: #selector(repositionForNotification(_:)), name: NSWindow.didChangeScreenNotification, object: item.button?.window)
        center.addObserver(self, selector: #selector(menuBegan(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(self, selector: #selector(menuEnded(_:)), name: NSMenu.didEndTrackingNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(dismissForNotification(_:)), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(dismissForNotification(_:)), name: NSWorkspace.willSleepNotification, object: nil)
    }
    private func stopWatching() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil; globalMonitor = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        watching = false; trackingMenus = 0
    }
    @objc private func dismissForNotification(_ notification: Notification) {
        if notification.name == NSWorkspace.willSleepNotification || trackingMenus == 0 { close() }
    }
    @objc private func repositionForNotification(_ notification: Notification) {
        guard panel.isVisible else { return }
        guard anchorRect != nil else { close(); return }
        refreshLayout()
    }
    @objc private func menuBegan(_ notification: Notification) { trackingMenus += 1 }
    @objc private func menuEnded(_ notification: Notification) { trackingMenus = max(0, trackingMenus - 1) }
    @objc private func toggle(_ sender: Any?) {
        if panel.isVisible { close() } else { show() }
    }
    func invalidate() {
        close()
        invalidated = true
        hosting.layoutChanged = nil
        hosting.rootView = AnyView(EmptyView())
        NSStatusBar.system.removeStatusItem(item)
    }
}

@MainActor
private final class PanelHostingView: NSHostingView<AnyView> {
    var layoutChanged: (() -> Void)?
    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        layoutChanged?()
    }
    override func layout() {
        super.layout()
        layoutChanged?()
    }
}

@MainActor
private final class WiFiStatusPanel: NSPanel {
    var dismiss: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { dismiss?() }
    override func performClose(_ sender: Any?) { dismiss?() }
}

@MainActor
enum AppAbout {
    static func show() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let credits = NSMutableAttributedString(
            string: "Jonas Wander\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor,
                         .paragraphStyle: paragraph])
        if let url = URL(string: "https://github.com/jonasw8") {
            credits.append(NSAttributedString(string: "github.com/jonasw8",
                attributes: [.link: url, .font: NSFont.systemFont(ofSize: 12),
                             .paragraphStyle: paragraph]))
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
