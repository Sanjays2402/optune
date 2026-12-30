import Foundation

/// HID++ 2.0 Feature 0x1004 — Unified Battery.
/// Reports state of charge, charging state, and external power presence
/// for modern Logitech devices (MX Master 3S included).
public enum UnifiedBatteryFeature {
    public static let id: UInt16 = 0x1004

    public enum ChargingState: UInt8, Sendable, CustomStringConvertible {
        case discharging = 0
        case charging = 1
        case chargingNearlyFull = 2
        case chargingComplete = 3
        case chargingError = 4
        case slowRecharge = 5
        case invalidBattery = 6
        case thermalError = 7
        case unknown = 0xFF

        public var description: String {
            switch self {
            case .discharging: return "discharging"
            case .charging: return "charging"
            case .chargingNearlyFull: return "charging (nearly full)"
            case .chargingComplete: return "charging complete"
            case .chargingError: return "charging error"
            case .slowRecharge: return "slow recharge"
            case .invalidBattery: return "invalid battery"
            case .thermalError: return "thermal error"
            case .unknown: return "unknown"
            }
        }
    }

    public struct Status: Sendable, Equatable {
        /// State of charge in percent (0...100).
        public let percent: UInt8
        /// Estimated remaining battery level in minutes (0 if unknown).
        public let chargingState: ChargingState
        /// Whether the device is on an external charger right now.
        public let externalPower: Bool

        public var description: String {
            let plug = externalPower ? " (on charger)" : ""
            return "\(percent)% — \(chargingState)\(plug)"
        }
    }

    /// `function = 0x1` GetStatus. Uses long reports for BLE-paired devices.
    public static func getStatus(
        on transport: HIDPPTransport,
        featureIndex: UInt8
    ) async throws -> Status {
        let resp = try await transport.sendLong(
            featureIndex: featureIndex,
            function: 0x1
        )
        return try parse(params: resp.params)
    }

    /// Decode a GetStatus payload: `[percent][level][chargingState][flags]`.
    /// Percent is clamped to 100; some firmwares report over during charge.
    static func parse(params: [UInt8]) throws -> Status {
        guard params.count >= 3 else { throw HIDPPError.invalidResponse }
        // Some devices only know a coarse level: a bit each for critical, low, good and full.
        var percent = min(100, params[0])
        if percent == 0 {
            switch params[1] {
            case 8...: percent = 90
            case 4..<8: percent = 50
            case 2..<4: percent = 20
            case 1: percent = 5
            default: break
            }
        }
        let state = ChargingState(rawValue: params[2]) ?? .unknown
        let flags = params.count > 3 ? params[3] : 0
        // Bit 7 of batteryFlags is "external power present" on most firmwares.
        let externalPower = (flags & 0x80) != 0 || state == .charging
            || state == .chargingNearlyFull || state == .chargingComplete
        return Status(percent: percent, chargingState: state, externalPower: externalPower)
    }
}

/// HID++ 2.0 Feature `0x1000` — Battery Level Status, what mice before the MX Master 3 generation have.
/// Function 0 → `[percent, next percent, state]`.
public enum BatteryLevelStatusFeature {
    public static let id: UInt16 = 0x1000

    static func parse(params: [UInt8]) throws -> UnifiedBatteryFeature.Status {
        guard params.count >= 3 else { throw HIDPPError.invalidResponse }
        let states: [UnifiedBatteryFeature.ChargingState] = [
            .discharging, .charging, .chargingNearlyFull, .chargingComplete, .slowRecharge, .invalidBattery, .thermalError,
        ]
        let state = Int(params[2]) < states.count ? states[Int(params[2])] : .unknown
        let powered = [.charging, .chargingNearlyFull, .chargingComplete, .slowRecharge].contains(state)
        return .init(percent: min(100, params[0]), chargingState: state, externalPower: powered)
    }
}

/// Reads the battery with whichever feature a device has.
public enum BatteryReader {
    /// Nil when it has neither. A charging device with the older feature may not know its level, which is
    /// `invalidResponse`: 0 % would raise a low battery alert.
    public static func read(on transport: HIDPPTransport) async throws -> UnifiedBatteryFeature.Status? {
        let unified = try await RootFeature.getFeature(on: transport, featureID: UnifiedBatteryFeature.id)
        if unified.isPresent {
            return try await UnifiedBatteryFeature.getStatus(on: transport, featureIndex: unified.featureIndex)
        }
        let older = try await RootFeature.getFeature(on: transport, featureID: BatteryLevelStatusFeature.id)
        guard older.isPresent else { return nil }
        let reply = try await transport.sendLong(featureIndex: older.featureIndex, function: 0x0)
        let status = try BatteryLevelStatusFeature.parse(params: reply.params)
        if status.percent == 0, status.externalPower { throw HIDPPError.invalidResponse }
        return status
    }
}
