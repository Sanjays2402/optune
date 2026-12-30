import Foundation

/// Swipe direction of a gesture-button drag.
public enum GestureDirection: String, Codable, CaseIterable, Sendable, Hashable {
    case up, down, left, right

    public var label: String { rawValue.capitalized }
}

/// Turns the raw XY deltas a diverted gesture button streams while held into a
/// tap or a four-way swipe, decided when the button is released.
public struct GestureRecognizer: Sendable {
    public enum Result: Equatable, Sendable {
        case tap
        case swipe(GestureDirection)
    }

    /// How far the mouse has to move for a swipe.
    public enum SwipeDistance: String, Codable, CaseIterable, Sendable {
        case short, normal, long

        public var threshold: Int {
            switch self {
            case .short: return 25
            case .normal: return 50
            case .long: return 100
            }
        }

        public var label: String { rawValue.capitalized }
    }

    /// Minimum accumulated travel (device units) before a drag counts as a swipe.
    public let threshold: Int
    private var dx = 0
    private var dy = 0
    public private(set) var isTracking = false

    public init(threshold: Int = 50) {
        // A non-positive threshold would turn every tap, even a motionless
        // one, into a swipe (in the left direction, since dx is not > 0).
        self.threshold = max(1, threshold)
    }

    public mutating func begin() {
        dx = 0
        dy = 0
        isTracking = true
    }

    public mutating func move(dx: Int, dy: Int) {
        guard isTracking else { return }
        // Saturate instead of trapping if a misbehaving device streams
        // extreme deltas for a long hold.
        self.dx = Self.saturatingAdd(self.dx, dx)
        self.dy = Self.saturatingAdd(self.dy, dy)
    }

    private static func saturatingAdd(_ a: Int, _ b: Int) -> Int {
        let (sum, overflow) = a.addingReportingOverflow(b)
        if overflow { return b > 0 ? Int.max : Int.min }
        return sum
    }

    /// Finish the gesture. Returns nil when no gesture was in progress.
    public mutating func end() -> Result? {
        guard isTracking else { return nil }
        isTracking = false
        // magnitude, not abs: abs(Int.min) traps, and saturatingAdd can
        // legitimately produce Int.min.
        let ax = dx.magnitude, ay = dy.magnitude
        guard max(ax, ay) >= UInt(threshold) else { return .tap }
        if ax >= ay { return .swipe(dx > 0 ? .right : .left) }
        return .swipe(dy > 0 ? .down : .up)   // HID++ Y grows downward, like screen space
    }
}
