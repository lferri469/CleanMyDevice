import AppKit
import WebKit

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSPopoverDelegate {
    private var window: NSWindow!
    private var webView: WKWebView!
    private var bridge: WebBridge!
    private var backend: Backend!
    private var statusItem: NSStatusItem!
    private var statusPopover: NSPopover!
    private var statusPanel: MenuBarPanelController!
    private var statusRefreshTimer: Timer?
    private var workspaceVolumeObserverTokens: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        backend = Backend()
        bridge = WebBridge(backend: backend)

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(bridge, name: "app")
        configuration.preferences.setValue(true, forKey: "developerExtrasEnabled")

        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsBackForwardNavigationGestures = false
        bridge.webView = webView

        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window = DraggableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
            styleMask: style,
            backing: .buffered,
            defer: false
        )
        window.title = "CleanMyDevice"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.isOpaque = false
        window.minSize = NSSize(width: 1000, height: 680)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 1180, height: 760))
        container.autoresizingMask = [.width, .height]
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
        window.contentView = container

        window.center()
        window.makeKeyAndOrderFront(nil)

        installDragStrip(in: container)
        buildMenu()
        installMenuBarExtra()
        loadWebApp()
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applicationDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        AppLog.write("CleanMyDevice avviata")
        scheduleSnapshotIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        let workspaceNotifications = NSWorkspace.shared.notificationCenter
        workspaceVolumeObserverTokens.forEach { workspaceNotifications.removeObserver($0) }
        workspaceVolumeObserverTokens.removeAll()
        AppLog.write("CleanMyDevice terminata")
    }

    private func scheduleSnapshotIfNeeded() {
        if let menuBarPath = CommandLine.arguments.first(where: { $0.hasPrefix("--snapshot-menubar=") })?
            .replacingOccurrences(of: "--snapshot-menubar=", with: "") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                guard let self, let button = self.statusItem.button else { return }
                self.statusPanel.update(status: self.backend.menuBarStatus())
                self.toggleMenuBarPanel(button)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self.statusPanel.takeSnapshot { image, error in
                        if let error { AppLog.write("Snapshot Menu bar errore: \(error.localizedDescription)") }
                        if let image,
                           let tiff = image.tiffRepresentation,
                           let rep = NSBitmapImageRep(data: tiff),
                           let png = rep.representation(using: .png, properties: [:]) {
                            try? png.write(to: URL(fileURLWithPath: menuBarPath))
                            AppLog.write("Snapshot Menu bar: \(menuBarPath)")
                        }
                        NSApp.terminate(nil)
                    }
                }
            }
            return
        }
        guard CommandLine.arguments.contains("--snapshot") || CommandLine.arguments.contains(where: { $0.hasPrefix("--snapshot=") }) else { return }
        let route = CommandLine.arguments.first(where: { $0.hasPrefix("--route=") })?
            .replacingOccurrences(of: "--route=", with: "") ?? "dashboard"
        let path = CommandLine.arguments.first(where: { $0.hasPrefix("--snapshot=") })?
            .replacingOccurrences(of: "--snapshot=", with: "") ?? "/tmp/cleanmydevice-ui.png"
        let scanModule = CommandLine.arguments.first(where: { $0.hasPrefix("--scan=") })?
            .replacingOccurrences(of: "--scan=", with: "")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard let self else { return }
            if let scanModule {
                self.backend.handle(command: "scan", payload: ["module": scanModule])
            }
            let custom = CommandLine.arguments.first(where: { $0.hasPrefix("--wait=") })
                .flatMap { TimeInterval($0.replacingOccurrences(of: "--wait=", with: "")) }
            let wait: TimeInterval = custom ?? (scanModule == nil ? 0.7 : (scanModule == "junk" ? 9 : 32))
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                self.webView.evaluateJavaScript("window.cleanMyDevice && window.cleanMyDevice.navigate('\(route)');", completionHandler: nil)
                self.webView.evaluateJavaScript("JSON.stringify(window.cleanMyDevice && window.cleanMyDevice.debug && window.cleanMyDevice.debug())") { result, error in
                    AppLog.write("UI DEBUG: \(result ?? "nil") \(error?.localizedDescription ?? "")")
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    self.webView.takeSnapshot(with: nil) { image, error in
                        if let error {
                            AppLog.write("Snapshot errore: \(error.localizedDescription)")
                        }
                        if let image,
                           let tiff = image.tiffRepresentation,
                           let rep = NSBitmapImageRep(data: tiff),
                           let png = rep.representation(using: .png, properties: [:]) {
                            try? png.write(to: URL(fileURLWithPath: path))
                            AppLog.write("Snapshot UI: \(path)")
                        }
                        NSApp.terminate(nil)
                    }
                }
            }
        }
    }

    private func installDragStrip(in container: NSView) {
        let strip = DragStripView(
            frame: NSRect(x: 72, y: container.bounds.height - 30, width: container.bounds.width - 72, height: 30)
        )
        strip.autoresizingMask = [.width, .minYMargin]
        strip.wantsLayer = true
        strip.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(strip, positioned: .above, relativeTo: webView)
    }

    @objc private func applicationDidBecomeActive() {
        backend.refreshPermission()
    }

    private func loadWebApp() {
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("web/index.html"),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/web/index.html"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/web/index.html")
        ]
        guard let index = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            let alert = NSAlert()
            alert.messageText = "Risorse web non trovate"
            alert.informativeText = "Ricompila l'app con ./build.sh per includere l'interfaccia."
            alert.alertStyle = .critical
            alert.runModal()
            return
        }
        let directory = index.deletingLastPathComponent()
        webView.loadFileURL(index, allowingReadAccessTo: directory)
    }

    private func buildMenu() {
        let english = interfaceUsesEnglish
        func label(_ italian: String, _ en: String) -> String { english ? en : italian }
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: label("Informazioni su CleanMyDevice", "About CleanMyDevice"), action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: label("Nascondi CleanMyDevice", "Hide CleanMyDevice"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: label("Esci da CleanMyDevice", "Quit CleanMyDevice"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: label("Modifica", "Edit"))
        editMenu.addItem(withTitle: label("Annulla", "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: label("Ripristina", "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: label("Taglia", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: label("Copia", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: label("Incolla", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: label("Seleziona tutto", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: label("Vista", "View"))
        viewMenu.addItem(withTitle: label("Ricarica", "Reload"), action: #selector(reload), keyEquivalent: "r")
        viewMenu.addItem(withTitle: label("Schermo intero", "Enter Full Screen"), action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        viewItem.submenu = viewMenu

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: label("Finestra", "Window"))
        windowMenu.addItem(withTitle: label("Riduci a icona", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    func refreshMenuLanguage() {
        buildMenu()
    }

    private var interfaceUsesEnglish: Bool {
        let preference = UserDefaults.standard.string(forKey: "cleanmydevice.language") ?? "auto"
        if preference == "en" { return true }
        if preference == "it" { return false }
        return (Locale.preferredLanguages.first ?? "it").lowercased().hasPrefix("en")
    }

    private func installMenuBarExtra() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let iconURL = Bundle.main.resourceURL?.appendingPathComponent("AppIcon.icns")
            let image = iconURL.flatMap(NSImage.init(contentsOf:)) ?? NSImage(systemSymbolName: "sparkles", accessibilityDescription: "CleanMyDevice")
            image?.size = NSSize(width: 18, height: 18)
            image?.isTemplate = false
            button.image = image
            button.imagePosition = .imageOnly
            button.toolTip = "CleanMyDevice"
            button.target = self
            button.action = #selector(toggleMenuBarPanel(_:))
        }

        statusPanel = MenuBarPanelController()
        let workspaceNotifications = NSWorkspace.shared.notificationCenter
        workspaceVolumeObserverTokens.append(workspaceNotifications.addObserver(
            forName: NSWorkspace.didMountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.backend.refreshMenuBarVolumes()
        })
        workspaceVolumeObserverTokens.append(workspaceNotifications.addObserver(
            forName: NSWorkspace.didUnmountNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.backend.refreshMenuBarVolumes()
        })
        statusPanel.onOpenRoute = { [weak self] route in self?.openMainWindow(route: route) }
        statusPanel.onStartScan = { [weak self] module in
            guard let self else { return }
            self.openMainWindow(route: module == "smart" ? "dashboard" : module)
            self.backend.startScanFromMenu(module)
        }
        statusPanel.onClose = { [weak self] in self?.statusPopover.performClose(nil) }

        statusPopover = NSPopover()
        statusPopover.behavior = .transient
        statusPopover.animates = true
        let visibleHeight = statusItem.button?.window?.screen?.visibleFrame.height ?? 820
        statusPopover.contentSize = NSSize(width: 410, height: min(780, max(560, visibleHeight - 48)))
        statusPopover.contentViewController = statusPanel
        statusPopover.delegate = self
    }

    @objc private func toggleMenuBarPanel(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if statusPopover.isShown {
            statusPopover.performClose(sender)
        } else {
            statusPanel.update(status: backend.menuBarStatus())
            statusPopover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            button.highlight(true)
        }
    }

    private func openMainWindow(route: String) {
        let allowedRoutes: Set<String> = [
            "dashboard", "smart", "junk", "largeFiles", "duplicates", "applications", "privacy",
            "malware", "diskHealth", "diskUtility", "phone", "recovery", "spaceLens", "performance", "processMonitor", "fileSearch", "settings", "errorCenter"
        ]
        guard allowedRoutes.contains(route) else { return }
        statusPopover.performClose(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        guard let data = try? JSONSerialization.data(withJSONObject: [route]),
              let json = String(data: data, encoding: .utf8),
              let encodedRoute = json.dropFirst().dropLast().description.data(using: .utf8),
              let routeJSON = String(data: encodedRoute, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.cleanMyDevice && window.cleanMyDevice.navigate(\(routeJSON));", completionHandler: nil)
    }

    func popoverWillShow(_ notification: Notification) {
        backend.refreshMenuBarVolumes()
        statusPanel.update(status: backend.menuBarStatus())
        statusRefreshTimer?.invalidate()
        statusRefreshTimer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, self.statusPopover.isShown else { return }
            self.statusPanel.update(status: self.backend.menuBarStatus())
        }
        if let statusRefreshTimer {
            RunLoop.main.add(statusRefreshTimer, forMode: .common)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        statusRefreshTimer?.invalidate()
        statusRefreshTimer = nil
        statusItem.button?.highlight(false)
    }

    @objc private func showAbout() {
        let credits = interfaceUsesEnglish
            ? "Cleaning, protection, storage, and file recovery in one Mac app.\nIndependent clean-room project, with no telemetry."
            : "Pulizia, protezione, spazio e recupero dati in un'unica app.\nProgetto indipendente e clean-room, senza telemetria."
        let options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: "CleanMyDevice",
            .applicationVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0",
            .version: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1",
            .credits: NSAttributedString(
                string: credits,
                attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
            )
        ]
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    @objc private func reload() {
        webView.reload()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        AppLog.write("Interfaccia web caricata")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, url.scheme == "http" || url.scheme == "https" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
