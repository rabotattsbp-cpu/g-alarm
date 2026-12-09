import Foundation

/// Reusable motion policy: no animation or side effect in the pure core.
public enum GMotion {
    public static let revealWidth: Double = 86
    public static let revealThreshold: Double = 28
    public static let settleDuration: Double = 0.24
    public static let axisRatio: Double = 1.15
    public enum SwipeResult: Equatable, Sendable { case closed, revealed, delete }
    public static func horizontal(dx: Double, dy: Double) -> Bool {
        dx.isFinite && dy.isFinite && abs(dx) > abs(dy) * axisRatio
    }
    public static func settle(dx: Double, dy: Double, width: Double, revealed: Bool, allowed: Bool) -> SwipeResult {
        guard allowed, width.isFinite, width > 0 else { return .closed }
        guard horizontal(dx: dx, dy: dy) else { return revealed ? .revealed : .closed }
        let base = revealed ? min(width, revealWidth) : 0
        let distance = max(0, min(width, base - dx))
        if AlarmSwipePolicy.shouldDelete(distance: distance, width: width) { return .delete }
        return revealed ? (dx < revealThreshold ? .revealed : .closed) : (dx <= -revealThreshold ? .revealed : .closed)
    }
}
