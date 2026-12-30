import Foundation

/// HID++ 2.0 SmartShift: the scroll wheel's **ratchet** (notched) and **freespin** modes, and how fast the
/// wheel has to be flicked before it lets go of the ratchet by itself.
///
/// There are two versions, and a mouse has one of them:
///
/// | | `0x2110` (MX Master, 2S, 3, MX Anywhere) | `0x2111` "enhanced" (3S, 4) |
/// |---|---|---|
/// | read state | function 0 → `[mode, autoDisengage, default]` | function 1 → `[mode, autoDisengage, torque]` |
/// | write state | function 1 | function 2 |
/// | capabilities | – | function 0 → `[flags, default autoDisengage, default torque, max force]` |
///
/// A zero in a write leaves that value as it is.
public enum SmartShiftFeature {
    /// The enhanced version. `locate(on:)` finds whichever one a mouse has.
    public static let id: UInt16 = 0x2111
    public static let basicID: UInt16 = 0x2110

    public enum Mode: UInt8, Sendable, CustomStringConvertible {
        case freespin = 0x01
        case ratchet  = 0x02
        case noChange = 0x00

        public var description: String {
            switch self {
            case .freespin: return "freespin"
            case .ratchet:  return "ratchet"
            case .noChange: return "no change"
            }
        }
    }

    /// Where a mouse keeps SmartShift, and which version of it.
    public struct Endpoint: Sendable, Equatable {
        public let featureIndex: UInt8
        public let isEnhanced: Bool

        var readFunction: UInt8 { isEnhanced ? 0x1 : 0x0 }
        var writeFunction: UInt8 { isEnhanced ? 0x2 : 0x1 }
    }

    public struct Status: Sendable, Equatable {
        public let mode: Mode
        /// 1...50 → SmartShift enabled with that sensitivity, 0xFF → SmartShift OFF (fixed ratchet).
        public let autoDisengage: UInt8
        /// Firmware default threshold.
        public let defaultThreshold: UInt8

        public var smartShiftEnabled: Bool {
            mode == .ratchet && autoDisengage >= 1 && autoDisengage <= 50
        }

        public var thresholdLabel: String {
            autoDisengage == 0xFF ? "off (fixed ratchet)" : "threshold \(autoDisengage)"
        }
    }

    /// Finds SmartShift on a device, the enhanced version first. Nil when it has neither.
    public static func locate(on transport: HIDPPTransport) async throws -> Endpoint? {
        let enhanced = try await RootFeature.getFeature(on: transport, featureID: id)
        if enhanced.isPresent { return Endpoint(featureIndex: enhanced.featureIndex, isEnhanced: true) }
        let basic = try await RootFeature.getFeature(on: transport, featureID: basicID)
        return basic.isPresent ? Endpoint(featureIndex: basic.featureIndex, isEnhanced: false) : nil
    }

    public static func getStatus(on transport: HIDPPTransport, endpoint: Endpoint) async throws -> Status {
        let state = try await transport.sendLong(featureIndex: endpoint.featureIndex, function: endpoint.readFunction)
        var capabilities: [UInt8]?
        if endpoint.isEnhanced {
            capabilities = try? await transport.sendLong(featureIndex: endpoint.featureIndex, function: 0x0).params
        }
        return try parse(state: state.params, capabilities: capabilities)
    }

    /// `capabilities` is nil for the basic version, which has its default next to the state instead.
    static func parse(state: [UInt8], capabilities: [UInt8]?) throws -> Status {
        guard state.count >= 3 else { throw HIDPPError.invalidResponse }
        let reported = capabilities.map { $0.count > 1 ? $0[1] : 0 } ?? state[2]
        return Status(
            mode: Mode(rawValue: state[0]) ?? .noChange,
            autoDisengage: state[1],
            defaultThreshold: (1...50).contains(reported) ? reported : 25
        )
    }

    /// The third byte is the torque of the enhanced version and the default of the basic one. Neither is
    /// ours to change, so it stays zero.
    static func payload(mode: Mode, autoDisengage: UInt8) -> [UInt8] { [mode.rawValue, autoDisengage, 0] }

    /// Turn SmartShift on with a threshold, or off, which leaves the wheel in its ratchet.
    /// Returns what the mouse reports afterwards.
    @discardableResult
    public static func setStatus(
        on transport: HIDPPTransport,
        endpoint: Endpoint,
        enabled: Bool,
        threshold: UInt8 = 25
    ) async throws -> Status {
        _ = try await transport.sendLong(
            featureIndex: endpoint.featureIndex,
            function: endpoint.writeFunction,
            params: payload(mode: .ratchet, autoDisengage: enabled ? max(1, min(50, threshold)) : 0xFF)
        )
        return try await getStatus(on: transport, endpoint: endpoint)
    }

    /// Switch the wheel between ratchet and freespin and leave the threshold alone.
    public static func setMode(on transport: HIDPPTransport, endpoint: Endpoint, mode: Mode) async throws {
        _ = try await transport.sendLong(
            featureIndex: endpoint.featureIndex,
            function: endpoint.writeFunction,
            params: payload(mode: mode, autoDisengage: 0)
        )
    }

    /// The current state, or `nil` when the device has no SmartShift.
    public static func snapshot(on transport: HIDPPTransport) async throws -> Status? {
        guard let endpoint = try await locate(on: transport) else { return nil }
        return try await getStatus(on: transport, endpoint: endpoint)
    }
}
