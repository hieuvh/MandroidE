import Foundation
import Testing
@testable import MandroidCore

@Suite("FPS relative camera and pointer ownership")
struct FPSInputTests {
    private let size = VideoDimensions(width: 1280, height: 720)

    @Test func absoluteRemoteMouseEventsRotateWithoutNativeDeltas() {
        var motion = FPSMouseMotion(); var input = GameInputEngine()
        motion.reset(at: CGPoint(x: 400, y: 300))
        var totalX = 0.0, totalY = 0.0
        for position in [CGPoint(x: 410, y: 298), CGPoint(x: 425, y: 295), CGPoint(x: 420, y: 300)] {
            let delta = motion.resolve(deltaX: 0, deltaY: 0, position: position)
            totalX += delta.x; totalY += delta.y
            _ = input.mouseLook(deltaX: delta.x, deltaY: delta.y, controls: FPSControls(), dimensions: size)
        }
        let center = GameInputEngine.point(FPSControls().camera, dimensions: size)
        #expect(totalX == 20 && totalY == 0)
        #expect(input.contacts[GameInputEngine.cameraID]?.x == center.x + 20)
        #expect(input.contacts[GameInputEngine.cameraID]?.y == center.y)
    }

    @Test func nativeDeltasAreNeverCountedTwiceOrLostAtStationaryCursor() {
        var motion = FPSMouseMotion()
        motion.reset(at: CGPoint(x: 400, y: 300))
        let native = motion.resolve(deltaX: 0.25, deltaY: -0.5, position: CGPoint(x: 410, y: 310))
        #expect(native.x == 0.25 && native.y == -0.5)
        let stationary = motion.resolve(deltaX: 12, deltaY: 0, position: CGPoint(x: 410, y: 310))
        #expect(stationary.x == 12 && stationary.y == 0)
        let remote = motion.resolve(deltaX: 0, deltaY: 0, position: CGPoint(x: 412, y: 313))
        #expect(remote.x == 2 && remote.y == 3)
    }

    @Test func recaptureAndInvalidMouseEventsCannotReuseOldPosition() {
        var motion = FPSMouseMotion()
        motion.reset(at: CGPoint(x: 10, y: 10))
        _ = motion.resolve(deltaX: .nan, deltaY: 0, position: CGPoint(x: 900, y: 900))
        let valid = motion.resolve(deltaX: 0, deltaY: 0, position: CGPoint(x: 11, y: 12))
        #expect(valid.x == 1 && valid.y == 2)
        motion.reset()
        let first = motion.resolve(deltaX: 0, deltaY: 0, position: CGPoint(x: 1000, y: 1000))
        #expect(first.x == 0 && first.y == 0)
        motion.reset(at: CGPoint(x: 400, y: 300))
        let anchor = motion.resolve(deltaX: 0, deltaY: 0, position: CGPoint(x: 400, y: 300))
        #expect(anchor.x == 0 && anchor.y == 0)
    }

    @Test func relativeMotionUsesOneFingerAndRetainsFractionalDeltas() {
        var input = GameInputEngine(); let controls = FPSControls()
        let center = GameInputEngine.point(controls.camera, dimensions: size)
        let first = input.mouseLook(deltaX: 10, deltaY: -20, controls: controls, dimensions: size)
        #expect(first.map(\.phase) == [.down, .move])
        #expect(Set(first.map(\.pointerID)) == [GameInputEngine.cameraID])
        #expect(first.last?.x == center.x + 10); #expect(first.last?.y == center.y - 20)
        for _ in 0..<10 { _ = input.mouseLook(deltaX: 0.1, deltaY: 0, controls: controls, dimensions: size) }
        #expect(input.contacts[GameInputEngine.cameraID]?.x == center.x + 11)
        #expect(input.mouseLook(deltaX: 0, deltaY: 0, controls: controls, dimensions: size).isEmpty)
        #expect(input.contacts.count == 1)
    }

    @Test func sensitivityScalesWithResolutionAndSupportsInvertedY() {
        var input = GameInputEngine()
        let dimensions = VideoDimensions(width: 2560, height: 1440)
        let controls = FPSControls(sensitivity: 2, invertY: true)
        let center = GameInputEngine.point(controls.camera, dimensions: dimensions)
        let last = input.mouseLook(deltaX: 10, deltaY: 5, controls: controls, dimensions: dimensions).last!
        #expect(last.x - center.x == 40); #expect(last.y - center.y == -20)
    }

    @Test func rebasingKeepsMotionDirectionAndLeavesOtherFingersHeld() {
        var input = GameInputEngine(); let controls = GameControls(enabled: true)
        _ = input.key(13, down: true, controls: controls, dimensions: size)
        _ = input.key(49, down: true, controls: controls, dimensions: size)
        _ = input.fpsButton(.fire, down: true, controls: controls.fps, dimensions: size)
        _ = input.fpsButton(.aim, down: true, controls: controls.fps, dimensions: size)
        let held = input.contacts
        let events = input.mouseLook(deltaX: 800, deltaY: 0, controls: controls.fps, dimensions: size)
        #expect(events.filter { $0.phase == .up }.count >= 3)
        var lastX = 0, distance = 0
        for event in events {
            #expect(event.pointerID == GameInputEngine.cameraID)
            if event.phase == .move { #expect(event.x >= lastX); distance += event.x - lastX }
            lastX = event.x
        }
        #expect(abs(distance - 800) <= 2)
        #expect(input.contacts.count == 5)
        for (id, contact) in held { #expect(input.contacts[id] == contact) }
        #expect(input.releaseKeyboard(dimensions: size).count == 2)
        #expect(input.contacts.count == 3)
        #expect(input.releaseAll(dimensions: size).count == 3)
        #expect(input.contacts.isEmpty)
        let restarted = input.mouseLook(deltaX: 1, deltaY: 0, controls: controls.fps, dimensions: size)
        #expect(restarted.first?.phase == .down)
        #expect(restarted.first?.x == GameInputEngine.point(controls.fps.camera, dimensions: size).x)
    }

    @Test func mouseButtonsUseConfiguredPositionsAndIgnoreRepeatedDowns() {
        var input = GameInputEngine()
        var controls = FPSControls(fire: .init(x: 0.8, y: 0.7), aim: .init(x: 0.9, y: 0.4))
        let fire = input.fpsButton(.fire, down: true, controls: controls, dimensions: size)
        #expect(fire.first?.x == GameInputEngine.point(controls.fire, dimensions: size).x)
        #expect(input.fpsButton(.fire, down: true, controls: controls, dimensions: size).isEmpty)
        #expect(input.fpsButton(.aim, down: true, controls: controls, dimensions: size).first?.pointerID == GameInputEngine.aimID)
        controls.aimEnabled = false
        #expect(input.fpsButton(.aim, down: false, controls: controls, dimensions: size).first?.phase == .up)
        #expect(input.fpsButton(.aim, down: true, controls: controls, dimensions: size).isEmpty)
        #expect(input.fpsButton(.fire, down: false, controls: controls, dimensions: size).count == 1)
        #expect(input.contacts.isEmpty)
    }

    @Test func malformedDeltasAndTouchQuotaNeverCreateOrphanMotion() {
        var input = GameInputEngine(); let controls = FPSControls()
        for value in [Double.nan, .infinity, -.infinity] {
            #expect(input.mouseLook(deltaX: value, deltaY: 0, controls: controls, dimensions: size).isEmpty)
        }
        for id in 100..<110 { _ = input.touch(id: UInt64(id), phase: .down, x: 1, y: 1, dimensions: size) }
        #expect(input.mouseLook(deltaX: 10, deltaY: 5, controls: controls, dimensions: size).isEmpty)
        #expect(input.contacts.count == 10)
        _ = input.release(id: 100, dimensions: size)
        #expect(input.mouseLook(deltaX: 10, deltaY: 5, controls: controls, dimensions: size).first?.phase == .down)
    }

    @Test func hugeDeltasAndBoundaryAnchorsAreBounded() {
        for camera in [NormalizedTouchPoint(x: 0, y: 0), .init(x: 1, y: 1)] {
            var input = GameInputEngine()
            let events = input.mouseLook(deltaX: Double.greatestFiniteMagnitude, deltaY: -1e200,
                                         controls: FPSControls(camera: camera), dimensions: size)
            #expect(!events.isEmpty && events.count <= 97)
            #expect(events.allSatisfy { (0..<size.width).contains($0.x) && (0..<size.height).contains($0.y) })
        }
    }

    @Test func oldGamingProfileKeepsBindingsAndDefaultsFPS() throws {
        var controls = GameControls(enabled: true, trackpadEnabled: true, joystick: .init(x: 0.3, y: 0.8))
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(controls)) as? [String: Any])
        object.removeValue(forKey: "fps")
        let old = try JSONDecoder().decode(GameControls.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old == controls)
        controls.fps.sensitivity = 2.5; controls.fps.invertY = true; controls.fps.camera.x = 0.6
        #expect(try JSONDecoder().decode(GameControls.self, from: JSONEncoder().encode(controls)) == controls)
    }

    @Test func validatesFPSSettings() {
        for controls in [FPSControls(radius: 0), FPSControls(sensitivity: .nan), FPSControls(sensitivity: 6),
                         FPSControls(camera: .init(x: 1.1, y: 0.5)), FPSControls(fire: .init(x: 0.1, y: -1))] {
            #expect(throws: (any Error).self) { try controls.validate() }
            #expect(throws: (any Error).self) { try GameControls(fps: controls).validate() }
        }
    }

    @Test func keyboardRepeatCannotReacquireContactsAfterEscapeOrFocusRelease() {
        var input = GameInputEngine(); let controls = GameControls(enabled: true)
        for key: UInt16 in [13, 49] { _ = input.key(key, down: true, controls: controls, dimensions: size) }
        #expect(input.releaseAll(dimensions: size).count == 2)
        for key: UInt16 in [13, 49] {
            #expect(input.key(key, down: true, controls: controls, dimensions: size, isRepeat: true) == [])
            #expect(input.contacts.isEmpty)
            #expect(input.key(key, down: false, controls: controls, dimensions: size) == [])
        }
        #expect(input.key(13, down: true, controls: controls, dimensions: size)?.first?.phase == .down)
    }
}
