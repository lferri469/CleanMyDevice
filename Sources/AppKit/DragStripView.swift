import AppKit

/// A thin transparent strip at the top of the window that allows dragging
/// even when the content is a WKWebView. It leaves the traffic-light area free.
final class DragStripView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override var mouseDownCanMoveWindow: Bool { true }
}

/// Window-level drag fallback: works even if the WebView or the titlebar
/// swallow the mouse event. The traffic-light area (x < 72) is left alone.
final class DraggableWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            let point = event.locationInWindow
            let top = contentView?.bounds.height ?? frame.height
            if point.y >= top - 32 && point.x >= 72 {
                performDrag(with: event)
                return
            }
        }
        super.sendEvent(event)
    }
}
