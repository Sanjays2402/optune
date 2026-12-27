import Foundation

/// HID++ 2.0 Feature `0x2201` — Adjustable DPI.
///
/// Reads the device's current DPI, the supported DPI list (some devices return
/// a stepped list `[200, 400, 800, ...]`, others a `(min, step, max)` triple
/// encoded as `[min_hi, min_lo, 0xE0|step_hi, step_lo, max_hi, max_lo]`) and
/// pushes a new DPI down the wire. We expose both the raw list and a normalized
/// `(min, max)` pair for slider UIs.
public enum AdjustableDPIFeature {
    public static let id: UInt16 = 0x2201

    public struct DPIRange: Sendable, Equatable {
        public let min: Int
        public let max: Int
        public let step: Int?           // present when device returned a (min,step,max) triple
        public let presets: [Int]       // present when device returned an explicit list

        public var isStepped: Bool { step != nil }

        /// The device said what it can do. Otherwise this is only the usual range.
        public var isReported: Bool { step != nil || !presets.isEmpty }

        /// The closest value the sensor has.
        public func clamp(_ dpi: Int) -> Int {
            if let nearest = presets.min(by: { abs($0 - dpi) < abs($1 - dpi) }) { return nearest }
            return Swift.max(min, Swift.min(max, dpi))
        }
    }

    public struct Status: Sendable, Equatable {
        public let sensorIndex: UInt8
        public let currentDPI: Int
        public let defaultDPI: Int?
        public let range: DPIRange
    }

    /// `function = 0x0` — getSensorCount. Most Logitech mice expose exactly one sensor.
    public static func getSensorCount(
        on transport: HIDPPTransport,
        featureIndex: UInt8
    ) async throws -> Int {
        let resp = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x0
        )
        return Int(resp.params.first ?? 1)
    }

    /// `function = 0x1` — getSensorDPIList(sensorIdx).
    /// Returns the device's supported DPI values OR a stepped range.
    public static func getDPIList(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        sensorIndex: UInt8 = 0
    ) async throws -> DPIRange {
        let resp = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x1,
            params: [sensorIndex]
        )
        return parseRange(params: resp.params)
    }

    /// `function = 0x2` — getSensorDPI(sensorIdx).
    /// Returns `(currentDPI, defaultDPI?)`. Default DPI is firmware-configured
    /// and present on most modern MX-family mice.
    public static func getDPI(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        sensorIndex: UInt8 = 0
    ) async throws -> (current: Int, defaultDPI: Int?) {
        let resp = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x2,
            params: [sensorIndex]
        )
        // Wire format: [sensorIdx][cur_hi][cur_lo][def_hi][def_lo]
        guard resp.params.count >= 3 else { throw HIDPPError.invalidResponse }
        let current = (Int(resp.params[1]) << 8) | Int(resp.params[2])
        var defaultDPI: Int?
        if resp.params.count >= 5 {
            let raw = (Int(resp.params[3]) << 8) | Int(resp.params[4])
            defaultDPI = raw == 0 ? nil : raw
        }
        return (current, defaultDPI)
    }

    /// `function = 0x3` — setSensorDPI(sensorIdx, dpi). Returns the DPI the device
    /// actually applied (firmware silently clamps to the supported range).
    @discardableResult
    public static func setDPI(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        dpi: Int,
        sensorIndex: UInt8 = 0
    ) async throws -> Int {
        let value = max(0, min(0xFFFF, dpi))
        let hi = UInt8((value >> 8) & 0xFF)
        let lo = UInt8(value & 0xFF)
        let resp = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x3,
            params: [sensorIndex, hi, lo]
        )
        guard resp.params.count >= 3 else { throw HIDPPError.invalidResponse }
        return (Int(resp.params[1]) << 8) | Int(resp.params[2])
    }

    /// One-shot helper that walks Root → AdjustableDPI → readSnapshot for a
    /// single sensor. UI-friendly: returns everything needed to render a slider.
    public static func snapshot(
        on transport: HIDPPTransport
    ) async throws -> Status {
        let lookup = try await RootFeature.getFeature(on: transport, featureID: id)
        guard lookup.isPresent else { throw HIDPPError.invalidResponse }
        let range = try await getDPIList(on: transport, featureIndex: lookup.featureIndex)
        let (current, fallback) = try await getDPI(on: transport, featureIndex: lookup.featureIndex)
        return Status(
            sensorIndex: 0,
            currentDPI: current,
            defaultDPI: fallback,
            range: range
        )
    }

    /// Keeps a value within what the sensor reports. The registry only has the last word for a device that
    /// does not say, so a new mouse with a better sensor is not held to an old limit.
    public static func clamp(_ dpi: Int, reported range: DPIRange?, device: LogitechDevice) -> Int {
        if let range, range.isReported { return range.clamp(dpi) }
        return DeviceRegistry.clampDPI(dpi, for: DeviceRegistry.descriptor(for: device))
    }

    // MARK: - Parser

    /// Parse the DPI list payload. Logitech encodes ranges in two ways:
    ///
    /// - **Explicit list:** `[hi1, lo1, hi2, lo2, ...]` 16-bit BE values, terminated by 0x0000.
    /// - **Stepped range:** one entry has the high bit set on `hi` (0xE0 marker) — the byte
    ///   before is the min, the byte after is the max. Layout: `[min_hi, min_lo, 0xE0|step_hi, step_lo, max_hi, max_lo]`.
    static func parseRange(params: [UInt8]) -> DPIRange {
        // Firmware may or may not echo the sensor index as a leading byte,
        // and a minimum DPI under 256 starts with a 0x00 high byte, so
        // stripping leading zeros (the old approach) misaligns every pair
        // for the common 200 DPI minimum. Try both offsets and keep the
        // interpretation that parses as a plausible range.
        var best: (score: Int, range: DPIRange)?
        for offset in [0, 1] where params.count > offset {
            guard let candidate = parseCandidate(bytes: Array(params.dropFirst(offset))) else { continue }
            if best == nil || candidate.score > best!.score { best = candidate }
        }
        return best?.range ?? DPIRange(min: 200, max: 8000, step: nil, presets: [])
    }

    /// Parse one offset interpretation. Returns nil when the bytes cannot be
    /// a DPI list: values out of the plausible 50...32000 band, a list that
    /// is not strictly increasing, or a step marker without a min and max.
    private static func parseCandidate(bytes: [UInt8]) -> (score: Int, range: DPIRange)? {
        var values: [Int] = []          // negative entry = stepped-range marker, magnitude is the step
        var terminated = false
        var i = 0
        while i + 1 < bytes.count {
            let hi = bytes[i]
            let lo = bytes[i + 1]
            if hi == 0 && lo == 0 { terminated = true; break }
            if (hi & 0xE0) == 0xE0 {
                values.append(-(((Int(hi) & 0x1F) << 8) | Int(lo)))
            } else {
                values.append((Int(hi) << 8) | Int(lo))
            }
            i += 2
        }
        guard !values.isEmpty else { return nil }
        // A clean terminator right after the values, and no dangling odd
        // byte, both say this offset is the real alignment.
        var score = terminated ? 20 : 0
        if !terminated && bytes.count % 2 == 1 { score -= 10 }

        if let markerAt = values.firstIndex(where: { $0 < 0 }) {
            guard markerAt == 1, values.count >= 3 else { return nil }
            let minVal = values[0]
            let stepVal = -values[1]
            let maxVal = values[2]
            guard (50...32_000).contains(minVal), (50...32_000).contains(maxVal),
                  minVal < maxVal, stepVal >= 1, stepVal <= 1000 else { return nil }
            score += 100
            if values.count > 3 { score -= 15 * (values.count - 3) }
            return (score, DPIRange(min: minVal, max: maxVal, step: stepVal, presets: []))
        }

        guard values.allSatisfy({ (50...32_000).contains($0) }),
              zip(values, values.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }
        score += 50 + values.count
        if values.allSatisfy({ $0 % 50 == 0 }) { score += 10 }
        return (score, DPIRange(min: values.first!, max: values.last!, step: nil, presets: values))
    }
}
