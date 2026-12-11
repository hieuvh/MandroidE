import Foundation

/// macOS reports relative deltas for physical mice, but remote input can supply
/// only absolute positions. Keep both streams in step without counting twice.
public struct FPSMouseMotion: Sendable {
    private var previousPosition: CGPoint?

    public init() {}

    public mutating func reset(at position: CGPoint? = nil) {
        previousPosition = position
    }

    public mutating func resolve(deltaX: Double, deltaY: Double, position: CGPoint) -> (x: Double, y: Double) {
        guard deltaX.isFinite, deltaY.isFinite, position.x.isFinite, position.y.isFinite else { return (0, 0) }
        let previous = previousPosition
        previousPosition = position
        if deltaX != 0 || deltaY != 0 { return (deltaX, deltaY) }
        guard let previous else { return (0, 0) }
        return (position.x - previous.x, position.y - previous.y)
    }
}
