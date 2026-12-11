import AppKit
import SwiftUI

@MainActor final class DetachedDisplayWindow: NSWindowController, NSWindowDelegate {
    private weak var model: AppModel?
    init(model: AppModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 530, height: 840),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Android · \(model.selected?.name ?? "MandroidE")"
        window.minSize = NSSize(width: 420, height: 500)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("MandroidE.DetachedDisplay")
    }
    required init?(coder: NSCoder) { nil }
    func present() {
        guard let model, let window else { return }
        window.contentView = NSHostingView(rootView: EmbeddedPlayerView(model: model))
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        model?.isDisplayDetached = false
    }
}
