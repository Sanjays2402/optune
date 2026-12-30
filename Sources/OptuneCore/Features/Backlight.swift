import Foundation

/// HID++ 2.0 Feature `0x1982` — Backlight2.
///
/// Keyboard backlight on devices like MX Keys. Function 0 reads and function 1 writes, multi-byte values
/// little-endian:
///
/// - read: `[enabled, options, supported, effects ×2, level, hands-out ×2, hands-in ×2, powered ×2]`
/// - write: `[enabled, options, 0xFF, level, hands-out ×2, hands-in ×2, powered ×2]`
///
/// Bits 3 and 4 of the options are the mode.
public enum Backlight2Feature {
    public static let id: UInt16 = 0x1982

    /// The values Optune stores and shows. `wire` has the ones the keyboard uses.
    public enum Mode: UInt8, Sendable {
        case off    = 0
        case auto   = 1
        case manual = 2
        case unknown = 0xFF

        /// 1 = automatic, 3 = manual. (2 is manual until the next power cycle.)
        var wire: UInt8 { self == .manual ? 3 : 1 }

        public var label: String {
            switch self {
            case .off: return "Off"
            case .auto: return "Auto (proximity)"
            case .manual: return "Always on"
            case .unknown: return "Unknown"
            }
        }
    }

    public struct Status: Sendable, Equatable {
        public let enabled: Bool
        public let mode: Mode
        public let level: UInt8         // 0...maxLevel
        public let maxLevel: UInt8
    }

    public static func getStatus(
        on transport: HIDPPTransport,
        featureIndex: UInt8
    ) async throws -> Status {
        // function 0x0 — getBacklightConfig
        let resp = try await transport.sendLong(featureIndex: featureIndex, function: 0x0)
        // function 0x2 → [number of levels, …]
        let levels = try? await transport.sendLong(featureIndex: featureIndex, function: 0x2).params.first
        return try parse(resp.params, levels: levels ?? 0)
    }

    static func parse(_ p: [UInt8], levels: UInt8) throws -> Status {
        guard p.count >= 12 else { throw HIDPPError.invalidResponse }
        let mode: Mode
        switch (p[1] >> 3) & 0x03 {
        case 1: mode = .auto
        case 2, 3: mode = .manual
        default: mode = .unknown
        }
        return Status(enabled: p[0] != 0, mode: mode, level: p[5], maxLevel: levels > 1 ? levels - 1 : 7)
    }

    /// What to write so that only the switch, the mode and the level change.
    static func payload(current p: [UInt8], enabled: Bool, mode: Mode, level: UInt8) throws -> [UInt8] {
        guard p.count >= 12 else { throw HIDPPError.invalidResponse }
        return [enabled ? 1 : 0, (p[1] & 0x07) | (mode.wire << 3), 0xFF, mode == .manual ? level : 0] + p[6..<12]
    }

    public static func setStatus(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        enabled: Bool,
        mode: Mode,
        level: UInt8
    ) async throws {
        let current = try await transport.sendLong(featureIndex: featureIndex, function: 0x0).params
        _ = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x1,
            params: try payload(current: current, enabled: enabled, mode: mode, level: level)
        )
    }

    public static func snapshot(on transport: HIDPPTransport) async throws -> Status? {
        let lookup = try await RootFeature.getFeature(on: transport, featureID: id)
        guard lookup.isPresent else { return nil }
        return try await getStatus(on: transport, featureIndex: lookup.featureIndex)
    }
}

/// HID++ 2.0 Feature `0x40A3` — Fn Inversion (Multi-host).
///
/// Controls whether the F-row keys default to media/system actions (Fn-lock OFF,
/// the macOS default) or to F1–F12 (Fn-lock ON). Most modern Logitech keyboards
/// implement this as a per-host setting indexed 1...N.
public enum FnInversionFeature {
    public static let id: UInt16 = 0x40A3

    public struct Status: Sendable, Equatable {
        public let host: UInt8
        /// True = F-keys produce F1...F12. False = media/system (default).
        public let fnLockOn: Bool
        public let isInvertible: Bool
    }

    public static func getStatus(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        host: UInt8
    ) async throws -> Status {
        // function 0x0 — getGlobalFnInversion (host-aware)
        var params = [UInt8](repeating: 0, count: 16)
        params[0] = host
        let resp = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x0,
            params: params
        )
        let p = resp.params
        guard p.count >= 3 else { throw HIDPPError.invalidResponse }
        let inverted = (p[1] & 0x01) != 0
        let invertible = (p[2] & 0x01) != 0
        return Status(host: p[0], fnLockOn: inverted, isInvertible: invertible)
    }

    public static func setStatus(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        host: UInt8,
        fnLockOn: Bool
    ) async throws {
        // function 0x1 — setGlobalFnInversion
        var params = [UInt8](repeating: 0, count: 16)
        params[0] = host
        params[1] = fnLockOn ? 0x01 : 0x00
        _ = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x1,
            params: params
        )
    }

    public static func snapshot(
        on transport: HIDPPTransport,
        host: UInt8
    ) async throws -> Status? {
        let lookup = try await RootFeature.getFeature(on: transport, featureID: id)
        guard lookup.isPresent else { return nil }
        return try await getStatus(
            on: transport,
            featureIndex: lookup.featureIndex,
            host: host
        )
    }
}
