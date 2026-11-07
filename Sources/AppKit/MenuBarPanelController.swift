import AppKit
import WebKit

final class MenuBarPanelController: NSViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private var webView: WKWebView!
    private var pendingStatus: [String: Any]?
    var onOpenRoute: ((String) -> Void)?
    var onStartScan: ((String) -> Void)?
    var onClose: (() -> Void)?

    init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        super.init(nibName: nil, bundle: nil)
        configuration.userContentController.add(self, name: "menuBar")
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 410, height: 780), configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) non è supportato")
    }

    override func loadView() {
        view = webView
        view.frame = NSRect(x: 0, y: 0, width: 410, height: 780)
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("web/menubar.html"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/web/menubar.html")
        ]
        guard let page = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            webView.loadHTMLString("<html><body style='font:14px -apple-system;padding:24px'>Pannello barra menu non trovato. Ricompila CleanMyDevice.</body></html>", baseURL: nil)
            return
        }
        webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func update(status: [String: Any]) {
        pendingStatus = status
        guard webView.url != nil,
              JSONSerialization.isValidJSONObject(status),
              let data = try? JSONSerialization.data(withJSONObject: status),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.menuPanel && window.menuPanel.update(\(json));", completionHandler: nil)
    }

    func takeSnapshot(completion: @escaping (NSImage?, Error?) -> Void) {
        webView.takeSnapshot(with: nil, completionHandler: completion)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let pendingStatus { update(status: pendingStatus) }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "menuBar", let body = message.body as? [String: Any],
              let command = body["command"] as? String else { return }
        switch command {
        case "open":
            if let route = body["route"] as? String { onOpenRoute?(route) }
        case "scan":
            if let module = body["module"] as? String { onStartScan?(module) }
        case "close":
            onClose?()
        default:
            break
        }
    }
}
