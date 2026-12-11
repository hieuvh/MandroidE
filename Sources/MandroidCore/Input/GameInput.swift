import Foundation

public struct NormalizedTouchPoint: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
    public var isValid: Bool { x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y) }
}

public enum GameActionKey: String, Codable, CaseIterable, Identifiable, Sendable {
    case space, q, e, r, f
    public var id: String { rawValue }
    public var title: String { self == .space ? "Space" : rawValue.uppercased() }
    // Physical Mac key positions. Independent of IME and key repeat.
    public var keyCode: UInt16 {
        switch self { case .space: 49; case .q: 12; case .e: 14; case .r: 15; case .f: 3 }
    }
}

public struct GameActionBinding: Codable, Equatable, Sendable, Identifiable {
    public var key: GameActionKey
    public var position: NormalizedTouchPoint
    public var enabled: Bool
    public var id: String { key.rawValue }
    public init(key: GameActionKey, x: Double, y: Double, enabled: Bool = true) {
        self.key = key; position = NormalizedTouchPoint(x: x, y: y); self.enabled = enabled
    }
}

public struct GameControls: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var trackpadEnabled: Bool
    public var showOverlay: Bool
    public var joystick: NormalizedTouchPoint
    /// Fraction of the shorter screen edge, making diagonal movement circular.
    public var radius: Double
    public var actions: [GameActionBinding]
    public var fps: FPSControls
    public init(enabled: Bool = false, trackpadEnabled: Bool = false, showOverlay: Bool = true,
                joystick: NormalizedTouchPoint = .init(x: 0.18, y: 0.78), radius: Double = 0.1,
                actions: [GameActionBinding] = [.init(key: .space, x: 0.84, y: 0.78), .init(key: .e, x: 0.88, y: 0.52),
                                              .init(key: .q, x: 0.72, y: 0.52), .init(key: .r, x: 0.9, y: 0.35, enabled: false),
                                              .init(key: .f, x: 0.72, y: 0.35, enabled: false)], fps: FPSControls = FPSControls()) {
        self.enabled = enabled; self.trackpadEnabled = trackpadEnabled; self.showOverlay = showOverlay
        self.joystick = joystick; self.radius = radius; self.actions = actions; self.fps = fps
    }
    private enum CodingKeys: String, CodingKey { case enabled, trackpadEnabled, showOverlay, joystick, radius, actions, fps }
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decode(Bool.self, forKey: .enabled)
        trackpadEnabled = try values.decode(Bool.self, forKey: .trackpadEnabled)
        showOverlay = try values.decode(Bool.self, forKey: .showOverlay)
        joystick = try values.decode(NormalizedTouchPoint.self, forKey: .joystick)
        radius = try values.decode(Double.self, forKey: .radius)
        actions = try values.decode([GameActionBinding].self, forKey: .actions)
        fps = try values.decodeIfPresent(FPSControls.self, forKey: .fps) ?? FPSControls()
    }
    public func validate() throws {
        try fps.validate()
        guard joystick.isValid, radius.isFinite, (0.02...0.25).contains(radius), actions.count <= 5,
              Set(actions.map(\.key)).count == actions.count, actions.allSatisfy({ $0.position.isValid }) else {
            throw MandroidError.message("Invalid game control configuration. Positions must be from 0 to 100% and the joystick radius from 2 to 25%.")
        }
    }
}

public enum TouchPhase: UInt8, Equatable, Sendable { case down = 0, up = 1, move = 2 }

public struct TouchEvent: Equatable, Sendable {
    public let pointerID: UInt64
    public let phase: TouchPhase
    public let x: Int
    public let y: Int
    public let dimensions: VideoDimensions
    public var packet: Data { DisplayProtocol.touch(x: x, y: y, dimensions: dimensions, action: phase.rawValue, pointerID: pointerID) }
}

/// Single source of pointer ownership for mouse, virtual controls and trackpad.
/// scrcpy translates per-pointer down/up into Android ACTION_POINTER_* events.
public struct GameInputEngine: Sendable {
    public static let mouseID: UInt64 = 0
    public static let joystickID: UInt64 = 1
    public static let mirrorID: UInt64 = 2
    public static let cameraID: UInt64 = 3
    public static let fireID: UInt64 = 4
    public static let aimID: UInt64 = 5
    public private(set) var contacts: [UInt64: TouchEvent] = [:]
    private var directions: Set<UInt16> = []
    private var heldActions: [UInt16: UInt64] = [:]
    private var cameraPosition: (x: Double, y: Double)?
    public init() {}

    public mutating func touch(id: UInt64, phase: TouchPhase, x: Int, y: Int, dimensions: VideoDimensions) -> [TouchEvent] {
        guard dimensions.width > 0, dimensions.height > 0 else { return [] }
        switch phase {
        case .down: guard contacts[id] == nil, contacts.count < 10 else { return [] }
        case .up, .move: guard contacts[id] != nil else { return [] }
        }
        let event = TouchEvent(pointerID: id, phase: phase, x: min(max(0, x), dimensions.width - 1),
                               y: min(max(0, y), dimensions.height - 1), dimensions: dimensions)
        if phase == .move, let old = contacts[id], old.x == event.x, old.y == event.y, old.dimensions == dimensions { return [] }
        if phase == .up { contacts.removeValue(forKey: id) } else { contacts[id] = event }
        return [event]
    }

    /// nil means an ordinary text/navigation key. [] is an already-handled repeat.
    public mutating func key(_ key: UInt16, down: Bool, controls: GameControls, dimensions: VideoDimensions, isRepeat: Bool = false) -> [TouchEvent]? {
        let wasDirection = directions.contains(key)
        let wasAction = heldActions[key] != nil
        guard controls.enabled || wasDirection || wasAction else { return nil }
        if [UInt16(13), 0, 1, 2].contains(key) {
            if down { guard !isRepeat, directions.insert(key).inserted else { return [] } }
            else { guard directions.remove(key) != nil else { return [] } }
            var events: [TouchEvent] = []
            let center = Self.point(controls.joystick, dimensions: dimensions)
            if !directions.isEmpty {
                if contacts[Self.joystickID] == nil {
                    events += touch(id: Self.joystickID, phase: .down, x: center.x, y: center.y, dimensions: dimensions)
                }
                let dx = (directions.contains(2) ? 1.0 : 0) - (directions.contains(0) ? 1.0 : 0)
                let dy = (directions.contains(1) ? 1.0 : 0) - (directions.contains(13) ? 1.0 : 0)
                let divisor = max(1, hypot(dx, dy)), radius = controls.radius * Double(min(dimensions.width, dimensions.height))
                events += touch(id: Self.joystickID, phase: .move, x: center.x + Int((dx / divisor * radius).rounded()),
                                y: center.y + Int((dy / divisor * radius).rounded()), dimensions: dimensions)
            } else { events += release(id: Self.joystickID, dimensions: dimensions) }
            return events
        }
        if !down, let id = heldActions.removeValue(forKey: key) { return release(id: id, dimensions: dimensions) }
        guard let index = controls.actions.firstIndex(where: { $0.enabled && $0.key.keyCode == key }) else { return nil }
        guard down, !isRepeat, heldActions[key] == nil else { return [] }
        let id = UInt64(10 + index), point = Self.point(controls.actions[index].position, dimensions: dimensions)
        let events = touch(id: id, phase: .down, x: point.x, y: point.y, dimensions: dimensions)
        if !events.isEmpty { heldActions[key] = id }
        return events
    }
    public mutating func release(id: UInt64, dimensions: VideoDimensions) -> [TouchEvent] {
        if id == Self.cameraID { cameraPosition = nil }
        guard let contact = contacts[id] else { return [] }
        let x = Int((Double(contact.x) / Double(max(1, contact.dimensions.width - 1)) * Double(max(0, dimensions.width - 1))).rounded())
        let y = Int((Double(contact.y) / Double(max(1, contact.dimensions.height - 1)) * Double(max(0, dimensions.height - 1))).rounded())
        return touch(id: id, phase: .up, x: x, y: y, dimensions: dimensions)
    }
    public mutating func releaseKeyboard(dimensions: VideoDimensions) -> [TouchEvent] {
        let ids = Set(heldActions.values).union([Self.joystickID])
        directions.removeAll(); heldActions.removeAll()
        return ids.sorted().flatMap { release(id: $0, dimensions: dimensions) }
    }
    public mutating func releaseAll(dimensions: VideoDimensions) -> [TouchEvent] {
        let ids = contacts.keys.sorted()
        directions.removeAll(); heldActions.removeAll()
        return ids.flatMap { release(id: $0, dimensions: dimensions) }
    }
    public static func point(_ point: NormalizedTouchPoint, dimensions: VideoDimensions) -> (x: Int, y: Int) {
        guard point.isValid else { return (0, 0) }
        return (Int((point.x * Double(max(0, dimensions.width - 1))).rounded()), Int((point.y * Double(max(0, dimensions.height - 1))).rounded()))
    }

    public mutating func fpsButton(_ button: FPSMouseButton, down: Bool, controls: FPSControls, dimensions: VideoDimensions) -> [TouchEvent] {
        let id = button == .fire ? Self.fireID : Self.aimID
        if !down { return release(id: id, dimensions: dimensions) }
        guard button != .aim || controls.aimEnabled else { return [] }
        let location = Self.point(button == .fire ? controls.fire : controls.aim, dimensions: dimensions)
        return touch(id: id, phase: .down, x: location.x, y: location.y, dimensions: dimensions)
    }

    /// Relative mouse motion becomes a separate held Android finger. Rebase with
    /// UP/DOWN before an edge; never drag backwards from the edge to the center.
    public mutating func mouseLook(deltaX: Double, deltaY: Double, controls: FPSControls, dimensions: VideoDimensions) -> [TouchEvent] {
        guard deltaX.isFinite, deltaY.isFinite, deltaX != 0 || deltaY != 0,
              dimensions.width >= 2, dimensions.height >= 2, (try? controls.validate()) != nil else { return [] }
        let center = Self.point(controls.camera, dimensions: dimensions)
        let radius = controls.radius * Double(min(dimensions.width, dimensions.height))
        // Keep a useful region even when the configured anchor is at an edge.
        let origin = (x: min(max(Double(center.x), 1), Double(dimensions.width - 2)),
                      y: min(max(Double(center.y), 1), Double(dimensions.height - 2)))
        let minX = max(0, origin.x - radius), maxX = min(Double(dimensions.width - 1), origin.x + radius)
        let minY = max(0, origin.y - radius), maxY = min(Double(dimensions.height - 1), origin.y + radius)
        // Bound malformed/extreme input and packet count while preserving direction.
        let scale = controls.sensitivity * Double(min(dimensions.width, dimensions.height)) / 720
        let limit = min(1, (radius * 16 / scale) / max(abs(deltaX), abs(deltaY)))
        let dx = deltaX * limit * scale, dy = deltaY * limit * scale * (controls.invertY ? -1 : 1)
        let steps = min(32, max(1, Int(ceil(max(abs(dx), abs(dy)) / (radius * 0.5)))))
        var events: [TouchEvent] = []
        if let contact = contacts[Self.cameraID], contact.dimensions != dimensions {
            events += release(id: Self.cameraID, dimensions: dimensions)
        }
        func rounded(_ value: Double) -> Int { Int(value.rounded()) }
        if contacts[Self.cameraID] == nil {
            events += touch(id: Self.cameraID, phase: .down, x: rounded(origin.x), y: rounded(origin.y), dimensions: dimensions)
            guard contacts[Self.cameraID] != nil else { return events }
            cameraPosition = origin
        }
        for _ in 0..<steps {
            var position = cameraPosition ?? origin
            let next = (x: position.x + dx / Double(steps), y: position.y + dy / Double(steps))
            if next.x < minX || next.x > maxX || next.y < minY || next.y > maxY {
                events += release(id: Self.cameraID, dimensions: dimensions)
                events += touch(id: Self.cameraID, phase: .down, x: rounded(origin.x), y: rounded(origin.y), dimensions: dimensions)
                position = origin
            }
            position.x = min(max(position.x + dx / Double(steps), minX), maxX)
            position.y = min(max(position.y + dy / Double(steps), minY), maxY)
            cameraPosition = position
            events += touch(id: Self.cameraID, phase: .move, x: rounded(position.x), y: rounded(position.y), dimensions: dimensions)
        }
        return events
    }
}
