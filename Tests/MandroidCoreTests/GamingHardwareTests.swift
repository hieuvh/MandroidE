import Foundation
import Testing
@testable import MandroidCore

@Suite("Game input and flexible hardware")
struct GamingHardwareTests {
    private let size = VideoDimensions(width: 1280, height: 720)

    @Test func joystickUsesOneHeldPointerAndNormalizesDiagonals() {
        var engine = GameInputEngine()
        let controls = GameControls(enabled: true)
        let first = engine.key(13, down: true, controls: controls, dimensions: size)!
        #expect(first.map(\.phase) == [.down, .move])
        #expect(engine.key(13, down: true, controls: controls, dimensions: size) == [])
        let diagonal = engine.key(2, down: true, controls: controls, dimensions: size)!
        #expect(diagonal.count == 1); #expect(diagonal[0].phase == .move)
        let center = GameInputEngine.point(controls.joystick, dimensions: size)
        let distance = hypot(Double(diagonal[0].x - center.x), Double(diagonal[0].y - center.y))
        #expect(abs(distance - controls.radius * 720) < 1.5)
        let remaining = engine.key(13, down: false, controls: controls, dimensions: size)!
        #expect(remaining[0].y == center.y); #expect(remaining[0].x > center.x)
        #expect(engine.key(2, down: false, controls: controls, dimensions: size)?.last?.phase == .up)
        #expect(engine.contacts.isEmpty)
    }

    @Test func mouseAndActionKeysStayIndependentOfWASD() {
        var engine = GameInputEngine(); let controls = GameControls(enabled: true)
        _ = engine.key(13, down: true, controls: controls, dimensions: size)
        _ = engine.touch(id: GameInputEngine.mouseID, phase: .down, x: 900, y: 400, dimensions: size)
        _ = engine.key(GameActionKey.space.keyCode, down: true, controls: controls, dimensions: size)
        #expect(engine.contacts.count == 3)
        let ups = engine.releaseKeyboard(dimensions: size)
        #expect(ups.count == 2); #expect(ups.allSatisfy { $0.phase == .up })
        #expect(engine.contacts.keys.sorted() == [GameInputEngine.mouseID])
        #expect(engine.releaseAll(dimensions: size).count == 1)
        #expect(engine.contacts.isEmpty)
    }

    @Test func oppositeKeysCenterWithoutReleasingAndUnknownKeysRemainText() {
        var engine = GameInputEngine(); let controls = GameControls(enabled: true)
        _ = engine.key(13, down: true, controls: controls, dimensions: size)
        let center = GameInputEngine.point(controls.joystick, dimensions: size)
        let event = engine.key(1, down: true, controls: controls, dimensions: size)!.last!
        #expect(event.x == center.x && event.y == center.y && event.phase == .move)
        #expect(engine.contacts.count == 1)
        #expect(engine.key(6, down: true, controls: controls, dimensions: size) == nil)
        _ = engine.releaseAll(dimensions: size)
        #expect(engine.key(13, down: true, controls: GameControls(), dimensions: size) == nil)
    }

    @Test func capsAtTenPointersAndNeverSendsOrphanMovesOrUps() {
        var engine = GameInputEngine()
        #expect(engine.touch(id: 99, phase: .move, x: 10, y: 10, dimensions: size).isEmpty)
        for id in 100..<110 { #expect(engine.touch(id: UInt64(id), phase: .down, x: id, y: 100, dimensions: size).count == 1) }
        #expect(engine.touch(id: 110, phase: .down, x: 1, y: 1, dimensions: size).isEmpty)
        let ups = engine.releaseAll(dimensions: size)
        #expect(ups.count == 10); #expect(Set(ups.map(\.pointerID)).count == 10)
        #expect(engine.releaseAll(dimensions: size).isEmpty)
        #expect(engine.touch(id: 100, phase: .up, x: 1, y: 1, dimensions: size).isEmpty)
    }

    @Test func rotationReleasesAllContactsInTheNewCoordinateSpace() {
        var engine = GameInputEngine()
        _ = engine.touch(id: 0, phase: .down, x: 1279, y: 719, dimensions: size)
        let events = engine.releaseAll(dimensions: VideoDimensions(width: 720, height: 1280))
        #expect(events[0].x == 719 && events[0].y == 1279)
        #expect(events[0].phase == .up)
        #expect(engine.contacts.isEmpty)
    }

    @Test func serializesIndependentPointerIDsAndUpPressure() {
        let packet = DisplayProtocol.touch(x: 1, y: 2, dimensions: size, action: 0, pointerID: 0x123456789abcdef)
        #expect(packet.count == 32)
        #expect(packet.bigEndianInteger(at: 2, count: 8) == 0x123456789abcdef)
        #expect(DisplayProtocol.touch(x: 1, y: 2, dimensions: size, action: 1, pointerID: 22).bigEndianInteger(at: 22, count: 2) == 0)
    }

    @Test func validatesPositionsDuplicatesAndHardwareBounds() {
        var controls = GameControls(); controls.radius = .nan
        #expect(throws: (any Error).self) { try controls.validate() }
        controls = GameControls(); controls.actions.append(controls.actions[0])
        #expect(throws: (any Error).self) { try controls.validate() }
        controls = GameControls(); controls.joystick.x = -0.1
        #expect(throws: (any Error).self) { try controls.validate() }
        #expect(throws: (any Error).self) { try DeviceHardware(width: 721).validate() }
        #expect(throws: (any Error).self) { try DeviceHardware(dataDiskGB: 1).validate() }
        for preset in DevicePreset.allCases where preset != .custom {
            #expect(throws: Never.self) { try preset.hardware!.validate() }
        }
    }

    @Test func oldProfilesKeepTheirOriginalHardwareAndTextInput() throws {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(DeviceProfile())) as? [String: Any])
        object.removeValue(forKey: "hardware"); object.removeValue(forKey: "gameControls")
        let migrated = try JSONDecoder().decode(DeviceProfile.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(migrated.hardware == DeviceHardware())
        #expect(!migrated.gameControls.enabled && !migrated.gameControls.trackpadEnabled)
        var custom = migrated; custom.hardware = DevicePreset.gaming.hardware!
        custom.gameControls = GameControls(enabled: true, trackpadEnabled: true)
        let decoded = try JSONDecoder().decode(DeviceProfile.self, from: JSONEncoder().encode(custom))
        #expect(decoded == custom)
    }

    @Test func writesFlexibleHardwareAndRefusesToResizeExistingData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-hardware-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        var profile = DeviceProfile(hardware: DevicePreset.gaming.hardware!)
        try AVDConfiguration.write(profile, paths: paths)
        let avd = paths.avds.appendingPathComponent(profile.avdName + ".avd")
        let config = try String(contentsOf: avd.appendingPathComponent("config.ini"), encoding: .utf8)
        #expect(config.contains("hw.lcd.width=1280\nhw.lcd.height=720\nhw.lcd.density=240"))
        #expect(config.contains("disk.dataPartition.size=32G")); #expect(config.contains("hw.screen=multi-touch"))
        let userdata = avd.appendingPathComponent("userdata-qemu.img")
        try Data("keep data".utf8).write(to: userdata)
        profile.hardware.dataDiskGB = 64
        #expect(throws: (any Error).self) { try AVDConfiguration.write(profile, paths: paths) }
        #expect(try String(contentsOf: userdata, encoding: .utf8) == "keep data")
        #expect(DeviceStorage.partitionBytes("6G") == DeviceStorage.partitionBytes("6442450944"))
        #expect(DeviceStorage.partitionBytes("8192MB") == DeviceStorage.partitionBytes("8GB"))
        profile.hardware.dataDiskGB = 32; profile.hardware.density = 320
        try AVDConfiguration.write(profile, paths: paths)
        #expect(try String(contentsOf: userdata, encoding: .utf8) == "keep data")
    }
}
