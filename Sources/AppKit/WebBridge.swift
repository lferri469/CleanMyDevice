import Foundation
import AppKit
import WebKit

final class WebBridge: NSObject, WKScriptMessageHandler {
    let backend: Backend
    weak var webView: WKWebView?

    init(backend: Backend) {
        self.backend = backend
        super.init()
        backend.bridge = self
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "app",
              let body = message.body as? [String: Any],
              let command = body["command"] as? String else { return }
        let payload = body["payload"] as? [String: Any] ?? [:]
        AppLog.write("Comando UI: \(command)")
        backend.handle(command: command, payload: payload)
    }

    func send(_ object: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(object) else {
            AppLog.write("Stato UI non serializzabile")
            return
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: []),
              let json = String(data: data, encoding: .utf8) else {
            AppLog.write("Errore di codifica JSON dello stato UI")
            return
        }
        let script = "window.cleanMyDevice && window.cleanMyDevice.receive(\(json));"
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(script) { _, error in
                if let error {
                    AppLog.write("Errore JavaScript: \(error.localizedDescription)")
                }
            }
        }
    }
}
