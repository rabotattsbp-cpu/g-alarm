import Foundation
public enum AlarmSwipePolicy {
    /// A release beyond half of the full row width is an explicit delete gesture.
    public static func shouldDelete(distance: Double, width: Double) -> Bool {
        width.isFinite && distance.isFinite && width > 0 && distance > width / 2
    }
}
