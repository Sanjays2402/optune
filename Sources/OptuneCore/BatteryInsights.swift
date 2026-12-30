import Foundation

/// A single battery reading persisted for trend and drain analysis.
public struct BatterySample: Codable, Equatable, Sendable {
    public let timestamp: Date
    public let percent: Int
    public let charging: Bool

    public init(timestamp: Date, percent: Int, charging: Bool) {
        self.timestamp = timestamp
        self.percent = percent
        self.charging = charging
    }
}

/// Retention rules for the on-disk battery history.
public enum BatteryHistoryPolicy {
    /// Samples older than this are dropped.
    public static let maxAge: TimeInterval = 14 * 24 * 3600
    /// Hard cap so the settings file stays small.
    public static let maxSamples = 2000
    /// An unchanged reading is only re-recorded after this long.
    public static let minInterval: TimeInterval = 10 * 60

    /// Append `sample` to `history`, collapsing unchanged readings and
    /// pruning by age and count. Returns the new history (newest last).
    public static func appending(_ sample: BatterySample, to history: [BatterySample]) -> [BatterySample] {
        // Firmware occasionally reports over 100; never persist that.
        let sample = BatterySample(
            timestamp: sample.timestamp,
            percent: min(100, max(0, sample.percent)),
            charging: sample.charging
        )
        // Keep the history sorted even when a sample arrives out of order
        // (clock rollback, restored backup). The old code appended blindly,
        // breaking the newest-last invariant, and its duplicate check used a
        // negative interval, dropping unchanged readings from before the
        // last sample no matter how old they were.
        var out = history.sorted { $0.timestamp < $1.timestamp }
        let insertAt = out.firstIndex { $0.timestamp > sample.timestamp } ?? out.count
        if insertAt < out.count {
            let next = out[insertAt]
            if next.percent == sample.percent,
               next.charging == sample.charging,
               next.timestamp.timeIntervalSince(sample.timestamp) < minInterval {
                return out
            }
        }
        if insertAt > 0 {
            let previous = out[insertAt - 1]
            let interval = sample.timestamp.timeIntervalSince(previous.timestamp)
            if previous.percent == sample.percent,
               previous.charging == sample.charging,
               interval < minInterval {
                return out
            }
            // Same instant, new reading: replace rather than keep both.
            if interval == 0 { out.remove(at: insertAt - 1) }
        }
        out.insert(sample, at: out.firstIndex { $0.timestamp > sample.timestamp } ?? out.count)
        // Prune relative to the newest sample we hold, not the incoming one,
        // so an old out-of-order sample cannot resurrect pruned history.
        if let newest = out.last {
            let cutoff = newest.timestamp.addingTimeInterval(-maxAge)
            out.removeAll { $0.timestamp < cutoff }
        }
        if out.count > maxSamples { out.removeFirst(out.count - maxSamples) }
        return out
    }
}

/// Derived statistics for a device's battery history.
public struct BatteryInsights: Equatable, Sendable {
    /// Average drain over the current discharge run, in percentage points per hour.
    public let drainPerHour: Double?
    /// Estimated hours until empty at the current drain rate.
    public let hoursRemaining: Double?
    /// When the battery was last seen at (or near) full, or when charging last ended.
    public let lastChargedAt: Date?
    /// Number of distinct charging sessions in the history.
    public let chargeSessions: Int

    /// Minimum span and drop before we trust a drain estimate.
    static let minRunSeconds: TimeInterval = 30 * 60
    static let minDropPercent = 2

    public static func analyze(_ samples: [BatterySample]) -> BatteryInsights {
        let sorted = samples.sorted { $0.timestamp < $1.timestamp }

        var sessions = 0
        var wasCharging = false
        var lastChargedAt: Date?
        for s in sorted {
            if s.charging {
                if !wasCharging { sessions += 1 }
                lastChargedAt = s.timestamp
            }
            wasCharging = s.charging
        }

        // Current discharge run: everything after the latest charging sample,
        // also split at any upward jump (charged while unplugged readings, e.g. battery swap).
        var run: [BatterySample] = []
        for s in sorted {
            if s.charging { run = []; continue }
            if let prev = run.last, s.percent > prev.percent + 1 { run = [] }
            run.append(s)
        }

        var rate: Double?
        var remaining: Double?
        if let first = run.first, let last = run.last,
           last.timestamp.timeIntervalSince(first.timestamp) >= minRunSeconds,
           first.percent - last.percent >= minDropPercent,
           let slope = slopePerHour(run), slope > 0 {
            rate = slope
            remaining = Double(last.percent) / slope
        }

        return BatteryInsights(
            drainPerHour: rate,
            hoursRemaining: remaining,
            lastChargedAt: lastChargedAt,
            chargeSessions: sessions
        )
    }

    /// Least-squares drain (percentage points lost per hour) over `run`.
    private static func slopePerHour(_ run: [BatterySample]) -> Double? {
        guard run.count >= 2, let t0 = run.first?.timestamp else { return nil }
        let xs = run.map { $0.timestamp.timeIntervalSince(t0) / 3600 }
        let ys = run.map { Double($0.percent) }
        let n = Double(run.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        let denom = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard denom > 0 else { return nil }
        let num = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        return -(num / denom)
    }

    /// Human-readable estimate, e.g. "~3 days", "~14 hr", "~40 min".
    /// Thresholds apply to the rounded value, so 47.6 hr reads "~2 days"
    /// (not "~48 hr") and 59.7 min reads "~1 hr" (not "~60 min").
    /// Non-finite or non-positive input reads "~0 min" instead of trapping
    /// on the `Int` conversion.
    public static func formatRemaining(hours: Double) -> String {
        guard hours.isFinite, hours > 0 else { return "~0 min" }
        if hours >= 47.5 {
            let days = Int(min(999, (hours / 24).rounded()))
            return "~\(days) days"
        }
        if hours >= 59.5 / 60 {
            return "~\(max(1, Int(hours.rounded()))) hr"
        }
        return "~\(max(1, Int((hours * 60).rounded()))) min"
    }
}

/// Battery history as a spreadsheet can read it.
public enum BatteryCSV {
    public static func make(_ samples: [BatterySample]) -> String {
        let format = ISO8601DateFormatter()
        let rows = samples.sorted { $0.timestamp < $1.timestamp }
            .map { "\(format.string(from: $0.timestamp)),\($0.percent),\($0.charging ? "yes" : "no")" }
        return (["time,percent,charging"] + rows).joined(separator: "\n") + "\n"
    }
}

/// Decides when to say that a device has finished charging: once per charge, and only if it was seen
/// filling up, so that opening the app next to a full mouse says nothing.
public struct ChargeAlert: Sendable {
    private var armed = false

    public init() {}

    public mutating func update(percent: Int, charging: Bool) -> Bool {
        guard charging else {
            armed = false
            return false
        }
        if percent < 100 {
            armed = true
            return false
        }
        defer { armed = false }
        return armed
    }
}
