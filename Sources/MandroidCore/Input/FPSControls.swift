import Foundation

public struct FPSControls: Codable, Equatable, Sendable {
    public var camera: NormalizedTouchPoint
    /// Fraction of the shorter Android screen edge.
    public var radius: Double
    /// Android pixels per mouse delta at a 720-pixel short edge.
    public var sensitivity: Double
    public var invertY: Bool
    public var fire: NormalizedTouchPoint
    public var aim: NormalizedTouchPoint
    public var aimEnabled: Bool
    public init(camera: NormalizedTouchPoint = .init(x: 0.65, y: 0.45), radius: Double = 0.18,
                sensitivity: Double = 1, invertY: Bool = false,
                fire: NormalizedTouchPoint = .init(x: 0.88, y: 0.76),
                aim: NormalizedTouchPoint = .init(x: 0.88, y: 0.55), aimEnabled: Bool = true) {
        self.camera = camera; self.radius = radius; self.sensitivity = sensitivity; self.invertY = invertY
        self.fire = fire; self.aim = aim; self.aimEnabled = aimEnabled
    }
    public func validate() throws {
        guard camera.isValid, fire.isValid, aim.isValid, radius.isFinite, (0.05...0.4).contains(radius),
              sensitivity.isFinite, (0.1...5).contains(sensitivity) else {
            throw MandroidError.message("Invalid FPS configuration. Positions must be from 0 to 100%, the camera region from 5 to 40%, and sensitivity from 0.1 to 5×.")
        }
    }
}

public enum FPSMouseButton: Sendable { case fire, aim }
