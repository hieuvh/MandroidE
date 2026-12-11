import AppKit
import CoreGraphics
import MandroidCore

/// Owns exactly one cursor hide and one relative-mouse association change.
@MainActor final class PointerCapture {
    private(set) var isActive = false
    private weak var window: NSWindow?
    private var previousMouseMoved = false
    private var savedPosition = CGPoint.zero

    func start(in view: NSView) throws {
        guard !isActive else { return }
        guard NSApp.isActive, let window = view.window, window.isKeyWindow, window.attachedSheet == nil,
              !view.isHiddenOrHasHiddenAncestor, view.bounds.width > 1, view.bounds.height > 1 else {
            throw MandroidError.message("Chọn cửa sổ Android đang hiển thị để khóa chuột.")
        }
        let height = CGDisplayBounds(CGMainDisplayID()).height
        let old = NSEvent.mouseLocation
        savedPosition = CGPoint(x: old.x, y: height - old.y)
        let center = window.convertPoint(toScreen: view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil))
        guard CGAssociateMouseAndMouseCursorPosition(0) == .success else {
            throw MandroidError.message("macOS không khóa được chuột. Chọn lại cửa sổ Android rồi thử F9.")
        }
        guard CGWarpMouseCursorPosition(CGPoint(x: center.x, y: height - center.y)) == .success else {
            CGAssociateMouseAndMouseCursorPosition(1)
            throw MandroidError.message("Không đặt được con trỏ vào vùng Android.")
        }
        guard CGDisplayHideCursor(CGMainDisplayID()) == .success else {
            CGAssociateMouseAndMouseCursorPosition(1); CGWarpMouseCursorPosition(savedPosition)
            throw MandroidError.message("macOS không ẩn được con trỏ.")
        }
        self.window = window; previousMouseMoved = window.acceptsMouseMovedEvents
        window.acceptsMouseMovedEvents = true
        isActive = true
    }
    func stop() {
        guard isActive else { return }
        isActive = false
        CGAssociateMouseAndMouseCursorPosition(1)
        CGWarpMouseCursorPosition(savedPosition)
        CGDisplayShowCursor(CGMainDisplayID())
        window?.acceptsMouseMovedEvents = previousMouseMoved
        window = nil
    }
    deinit {
        // The C APIs also provide a last-resort cleanup if the view is destroyed.
        if isActive {
            CGAssociateMouseAndMouseCursorPosition(1)
            CGWarpMouseCursorPosition(savedPosition)
            CGDisplayShowCursor(CGMainDisplayID())
        }
    }
}
