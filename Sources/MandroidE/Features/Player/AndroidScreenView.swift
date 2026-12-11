import AppKit
import AVFoundation
import CoreMedia
import MandroidCore
import SwiftUI

struct AndroidScreenView: NSViewRepresentable {
    let view: AndroidVideoView
    func makeNSView(context: Context) -> AndroidVideoView {
        view
    }
    func updateNSView(_ nsView: AndroidVideoView, context: Context) {}
}

// AppKit invokes this legacy text-input protocol on the main thread.
@MainActor final class AndroidVideoView: NSView, @preconcurrency NSTextInputClient {
    private let videoLayer = AVSampleBufferDisplayLayer()
    private let display: AndroidDisplaySession
    private let onError: (String) -> Void
    private var format: CMVideoFormatDescription?
    private var sps: Data?
    private var pps: Data?
    private var marked = NSAttributedString(string: "")
    private var dragging = false
    private var lastPoint = (x: 0, y: 0)
    private var frameGate = VideoFrameGate()
    private var input = GameInputEngine()
    private var controls = GameControls()
    private var mirrorTouch = false
    private var inputSuppressed = false
    private var trackpadActive = false
    private var touchIdentities: [(identity: any NSObjectProtocol, id: UInt64)] = []
    private var nextTouchID: UInt64 = 100
    private let pointerCapture = PointerCapture()
    private var mouseMotion = FPSMouseMotion()
    var onToggleGameControls: (() -> Void)?
    var onTogglePointerCapture: (() -> Void)?
    var onPointerCaptureChanged: ((Bool) -> Void)?
    var isPointerCaptured: Bool { pointerCapture.isActive }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(display: AndroidDisplaySession, onError: @escaping (String) -> Void) {
        self.display = display; self.onError = onError
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        videoLayer.videoGravity = .resizeAspect
        videoLayer.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(videoLayer)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Interactive Android display")
        setAccessibilityHelp("Click to tap and drag to swipe. Type with the keyboard and press Command-V to paste into Android.")
        display.onVideoEvent = { [weak self] event in self?.consume(event) }
        display.onReset = { [weak self] in self?.reset() }
        display.onReleaseInput = { [weak self] in self?.releasePackets() ?? [] }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .enabledDuringMouseDrag], owner: self, userInfo: nil))
        wantsRestingTouches = false
        NotificationCenter.default.addObserver(self, selector: #selector(focusLost(_:)), name: NSWindow.didResignKeyNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(focusLost(_:)), name: NSWindow.willCloseNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(focusLost(_:)), name: NSApplication.didResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(focusLost(_:)), name: NSApplication.willResignActiveNotification, object: nil)
        for name in [NSWindow.willMiniaturizeNotification, NSWindow.willBeginSheetNotification,
                     NSWindow.willMoveNotification, NSWindow.willStartLiveResizeNotification,
                     NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification,
                     NSWindow.willEnterFullScreenNotification, NSWindow.willExitFullScreenNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(focusLost(_:)), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(menuOpened(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuOpened(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }
    deinit { NotificationCenter.default.removeObserver(self) }
    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        videoLayer.frame = bounds
        CATransaction.commit()
    }
    func reset() {
        releaseInput()
        format = nil; sps = nil; pps = nil; dragging = false
        frameGate = VideoFrameGate()
        videoLayer.flushAndRemoveImage()
    }
    func configure(controls: GameControls, editing: Bool = false) {
        if self.controls != controls || inputSuppressed != editing { releaseInput() }
        if controls.enabled != self.controls.enabled { inputContext?.discardMarkedText(); marked = NSAttributedString(string: "") }
        self.controls = controls; inputSuppressed = editing
        allowedTouchTypes = controls.trackpadEnabled && !editing ? [.indirect] : []
        if editing, window?.firstResponder === self { window?.makeFirstResponder(nil) }
    }
    override func resignFirstResponder() -> Bool { releaseInput(); return super.resignFirstResponder() }
    override func viewWillMove(toWindow newWindow: NSWindow?) { releaseInput(); super.viewWillMove(toWindow: newWindow) }
    @objc private func focusLost(_ notification: Notification) {
        if notification.name == NSApplication.didResignActiveNotification || notification.name == NSApplication.willResignActiveNotification || notification.object as? NSWindow === window { releaseInput() }
    }
    @objc private func menuOpened(_ notification: Notification) { if isPointerCaptured { releaseInput() } }
    func togglePointerCapture() throws {
        if isPointerCaptured { releaseInput(); return }
        guard controls.enabled, display.acceptsInput, !inputSuppressed else { return }
        releaseInput()
        guard window?.makeFirstResponder(self) == true else { return }
        inputContext?.discardMarkedText(); marked = NSAttributedString(string: "")
        try pointerCapture.start(in: self)
        mouseMotion.reset(at: CGPoint(x: bounds.midX, y: bounds.midY))
        allowedTouchTypes = []
        onPointerCaptureChanged?(true)
    }
    private func releasePackets() -> [Data] {
        mouseMotion.reset()
        if isPointerCaptured {
            pointerCapture.stop()
            allowedTouchTypes = controls.trackpadEnabled && !inputSuppressed ? [.indirect] : []
            onPointerCaptureChanged?(false)
        }
        dragging = false; mirrorTouch = false; trackpadActive = false
        touchIdentities.removeAll(); nextTouchID = 100
        return input.releaseAll(dimensions: display.dimensions).map(\.packet)
    }
    func releaseInput() { for packet in releasePackets() { display.send(packet) } }
    private func emit(_ events: [TouchEvent]) {
        guard !events.isEmpty else { return }
        var data = Data()
        for event in events { data.append(event.packet) }
        display.send(data)
    }
    func consume(_ event: VideoStreamEvent) {
        switch event {
        case .dimensions: reset()
        case .packet(let packet):
            do { try enqueue(packet) }
            catch { onError(error.localizedDescription) }
        }
    }

    private func enqueue(_ packet: EncodedVideoPacket) throws {
        let wasWaiting = frameGate.awaitingKeyFrame
        guard frameGate.accepts(packet, rendererReady: videoLayer.sampleBufferRenderer.isReadyForMoreMediaData) else {
            if !wasWaiting { videoLayer.flush() }
            return
        }
        let nals = DisplayProtocol.annexBNALUnits(packet.data)
        guard !nals.isEmpty else { throw MandroidError.message("The H.264 stream contains no valid NAL units.") }
        var parametersChanged = false
        for nal in nals {
            switch (nal.first ?? 0) & 0x1f {
            case 7: if sps != nal { sps = nal; parametersChanged = true }
            case 8: if pps != nal { pps = nal; parametersChanged = true }
            default: break
            }
        }
        if parametersChanged, let sps, let pps {
            let status = sps.withUnsafeBytes { spsBuffer in
                pps.withUnsafeBytes { ppsBuffer in
                    let pointers = [spsBuffer.baseAddress!.assumingMemoryBound(to: UInt8.self), ppsBuffer.baseAddress!.assumingMemoryBound(to: UInt8.self)]
                    let sizes = [sps.count, pps.count]
                    return CMVideoFormatDescriptionCreateFromH264ParameterSets(allocator: kCFAllocatorDefault,
                        parameterSetCount: 2, parameterSetPointers: pointers, parameterSetSizes: sizes,
                        nalUnitHeaderLength: 4, formatDescriptionOut: &format)
                }
            }
            guard status == noErr else { throw MandroidError.message("Unable to initialize the H.264 decoder (\(status)).") }
        }
        if packet.isConfiguration { return }
        guard let format else { return }
        var avcc = Data()
        avcc.reserveCapacity(packet.data.count)
        for nal in nals where ![7, 8].contains((nal.first ?? 0) & 0x1f) {
            var size = UInt32(nal.count).bigEndian
            withUnsafeBytes(of: &size) { avcc.append(contentsOf: $0) }
            avcc.append(nal)
        }
        guard !avcc.isEmpty else { return }
        var block: CMBlockBuffer?
        let allocation = CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil,
            blockLength: avcc.count, blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
            offsetToData: 0, dataLength: avcc.count, flags: 0, blockBufferOut: &block)
        guard allocation == noErr, let block else { throw MandroidError.message("Unable to allocate the video buffer.") }
        let copied = avcc.withUnsafeBytes {
            CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: avcc.count)
        }
        guard copied == noErr else { throw MandroidError.message("Unable to read the H.264 frame.") }
        var timing = CMSampleTimingInfo(duration: .invalid,
            presentationTimeStamp: CMTime(value: Int64(clamping: packet.timestamp), timescale: 1_000_000), decodeTimeStamp: .invalid)
        var size = avcc.count
        var sample: CMSampleBuffer?
        let status = CMSampleBufferCreateReady(allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
        guard status == noErr, let sample else { throw MandroidError.message("Unable to render the Android frame (\(status)).") }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) {
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dictionary, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                  Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
            CFDictionarySetValue(dictionary, Unmanaged.passUnretained(kCMSampleAttachmentKey_NotSync).toOpaque(),
                                  Unmanaged.passUnretained(packet.isKeyFrame ? kCFBooleanFalse : kCFBooleanTrue).toOpaque())
        }
        if videoLayer.status == .failed {
            let message = videoLayer.error?.localizedDescription ?? "The video decoder needs to reconnect."
            videoLayer.flushAndRemoveImage()
            throw MandroidError.message(message)
        }
        videoLayer.sampleBufferRenderer.enqueue(sample)
    }

    override func mouseDown(with event: NSEvent) {
        if isPointerCaptured { emit(input.fpsButton(.fire, down: true, controls: controls.fps, dimensions: display.dimensions)); return }
        guard display.acceptsInput, !inputSuppressed, !trackpadActive, let point = androidPoint(event) else { return }
        window?.makeFirstResponder(self)
        dragging = true; lastPoint = point
        mirrorTouch = event.modifierFlags.contains(.option)
        sendTouch(point, phase: .down)
    }
    override func mouseDragged(with event: NSEvent) {
        if isPointerCaptured { mouseMoved(with: event); return }
        guard dragging else { return }
        if let point = androidPoint(event) { lastPoint = point; sendTouch(point, phase: .move) }
    }
    override func mouseUp(with event: NSEvent) {
        if isPointerCaptured { emit(input.fpsButton(.fire, down: false, controls: controls.fps, dimensions: display.dimensions)); return }
        guard dragging else { return }
        dragging = false
        sendTouch(androidPoint(event) ?? lastPoint, phase: .up)
        mirrorTouch = false
    }
    override func mouseMoved(with event: NSEvent) {
        guard isPointerCaptured else { return }
        guard display.acceptsInput, window?.isKeyWindow == true, NSApp.isActive else { releaseInput(); return }
        let motion = mouseMotion.resolve(deltaX: event.deltaX, deltaY: event.deltaY,
                                         position: convert(event.locationInWindow, from: nil))
        emit(input.mouseLook(deltaX: motion.x, deltaY: motion.y, controls: controls.fps, dimensions: display.dimensions))
    }
    override func rightMouseDown(with event: NSEvent) {
        if isPointerCaptured { emit(input.fpsButton(.aim, down: true, controls: controls.fps, dimensions: display.dimensions)); return }
        guard !inputSuppressed else { return }; releaseInput(); display.key(4)
    }
    override func rightMouseUp(with event: NSEvent) {
        if isPointerCaptured { emit(input.fpsButton(.aim, down: false, controls: controls.fps, dimensions: display.dimensions)) }
    }
    override func rightMouseDragged(with event: NSEvent) { if isPointerCaptured { mouseMoved(with: event) } }
    override func otherMouseDragged(with event: NSEvent) { if isPointerCaptured { mouseMoved(with: event) } }
    override func scrollWheel(with event: NSEvent) {
        guard !isPointerCaptured, !inputSuppressed, !trackpadActive, !(controls.trackpadEnabled && event.hasPreciseScrollingDeltas) else { return }
        guard let point = androidPoint(event) else { return }
        let scale = event.hasPreciseScrollingDeltas ? 0.05 : 1.0
        display.send(DisplayProtocol.scroll(x: point.x, y: point.y, dimensions: display.dimensions,
            horizontal: Double(event.scrollingDeltaX) * scale, vertical: Double(event.scrollingDeltaY) * scale))
    }
    private func androidPoint(_ event: NSEvent) -> (x: Int, y: Int)? {
        ScreenCoordinates.androidPoint(convert(event.locationInWindow, from: nil), bounds: bounds, dimensions: display.dimensions)
    }
    private func sendTouch(_ point: (x: Int, y: Int), phase: TouchPhase) {
        emit(input.touch(id: GameInputEngine.mouseID, phase: phase, x: point.x, y: point.y, dimensions: display.dimensions))
        if mirrorTouch {
            emit(input.touch(id: GameInputEngine.mirrorID, phase: phase,
                             x: display.dimensions.width - 1 - point.x, y: display.dimensions.height - 1 - point.y, dimensions: display.dimensions))
        }
    }
    override func keyDown(with event: NSEvent) {
        guard !inputSuppressed else { super.keyDown(with: event); return }
        if event.keyCode == 53, isPointerCaptured { releaseInput(); return }
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        if event.keyCode == 100 { if !event.isARepeat { releaseInput(); onToggleGameControls?() }; return }
        if event.keyCode == 101 { if !event.isARepeat { onTogglePointerCapture?() }; return }
        if event.modifierFlags.intersection([.control, .option]).isEmpty,
           let events = input.key(event.keyCode, down: true, controls: controls, dimensions: display.dimensions, isRepeat: event.isARepeat) {
            if display.acceptsInput { emit(events) } else { releaseInput() }
            return
        }
        if hasMarkedText(), inputContext?.handleEvent(event) == true { return }
        let keys: [UInt16: UInt32] = [36: 66, 76: 66, 51: 67, 117: 112, 48: 61, 53: 4,
                                     123: 21, 124: 22, 125: 20, 126: 19, 115: 122, 119: 123, 116: 92, 121: 93]
        if let code = keys[event.keyCode] { if code == 4 { releaseInput() }; display.key(code); return }
        if event.modifierFlags.contains(.control), let value = event.charactersIgnoringModifiers?.lowercased().utf8.first,
           (97...122).contains(value) {
            display.key(UInt32(value - 97 + 29), meta: 0x1000); return
        }
        if inputContext?.handleEvent(event) != true, let text = event.characters { insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)) }
    }
    override func keyUp(with event: NSEvent) {
        if let events = input.key(event.keyCode, down: false, controls: controls, dimensions: display.dimensions) { emit(events) }
        else { super.keyUp(with: event) }
    }
    override func flagsChanged(with event: NSEvent) {
        if isPointerCaptured, event.modifierFlags.contains(.command) { releaseInput() }
        if !event.modifierFlags.intersection([.command, .control]).isEmpty { emit(input.releaseKeyboard(dimensions: display.dimensions)) }
        super.flagsChanged(with: event)
    }
    override func touchesBegan(with event: NSEvent) { updateTrackpad(event) }
    override func touchesMoved(with event: NSEvent) { updateTrackpad(event) }
    override func touchesEnded(with event: NSEvent) { updateTrackpad(event) }
    override func touchesCancelled(with event: NSEvent) {
        for entry in touchIdentities { emit(input.release(id: entry.id, dimensions: display.dimensions)) }
        touchIdentities.removeAll(); trackpadActive = false
    }
    private func updateTrackpad(_ event: NSEvent) {
        guard !isPointerCaptured, display.acceptsInput, controls.trackpadEnabled, !inputSuppressed, window?.isKeyWindow == true else { return }
        let touches = event.touches(matching: .touching, in: self).filter { !$0.isResting && $0.type == .indirect }
        guard trackpadActive || touches.count >= 2 else { return }
        if !trackpadActive {
            emit(input.release(id: GameInputEngine.mouseID, dimensions: display.dimensions))
            emit(input.release(id: GameInputEngine.mirrorID, dimensions: display.dimensions))
            dragging = false; mirrorTouch = false
            window?.makeFirstResponder(self)
            trackpadActive = true
        }
        let ended = touchIdentities.filter { entry in !touches.contains(where: { entry.identity.isEqual($0.identity) }) }
        for entry in ended { emit(input.release(id: entry.id, dimensions: display.dimensions)) }
        touchIdentities.removeAll { entry in ended.contains(where: { $0.id == entry.id }) }
        for touch in touches {
            let id: UInt64, phase: TouchPhase
            if let known = touchIdentities.first(where: { $0.identity.isEqual(touch.identity) }) { id = known.id; phase = input.contacts[id] == nil ? .down : .move }
            else {
                id = nextTouchID; nextTouchID += 1; phase = .down
                touchIdentities.append((touch.identity, id))
            }
            let point = GameInputEngine.point(.init(x: touch.normalizedPosition.x, y: 1 - touch.normalizedPosition.y), dimensions: display.dimensions)
            emit(input.touch(id: id, phase: phase, x: point.x, y: point.y, dimensions: display.dimensions))
        }
        if touches.isEmpty { trackpadActive = false; nextTouchID = 100 }
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self, event.modifierFlags.contains(.command),
              let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        switch key {
        case "v": if let text = NSPasteboard.general.string(forType: .string) { display.paste(text) }; return true
        case "c": display.copy(); return true
        case "x": display.copy(cut: true); return true
        case "a": display.key(29, meta: 0x1000); return true
        case "z": display.key(54, meta: event.modifierFlags.contains(.shift) ? 0x1001 : 0x1000); return true
        default: return false
        }
    }

    func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? (string as? String) ?? ""
        marked = NSAttributedString(string: "")
        // Paste committed Unicode via Android's clipboard when KeyCharacterMap cannot represent it.
        if text.unicodeScalars.contains(where: { $0.value > 127 }) { display.paste(text) }
        else { display.send(DisplayProtocol.text(text)) }
    }
    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        marked = (string as? NSAttributedString) ?? NSAttributedString(string: (string as? String) ?? "")
    }
    func unmarkText() { marked = NSAttributedString(string: "") }
    func hasMarkedText() -> Bool { marked.length > 0 }
    func markedRange() -> NSRange { NSRange(location: marked.length > 0 ? 0 : NSNotFound, length: marked.length) }
    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func characterIndex(for point: NSPoint) -> Int { 0 }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        window?.convertToScreen(convert(CGRect(x: bounds.midX, y: bounds.maxY - 30, width: 1, height: 20), to: nil)) ?? .zero
    }
}
