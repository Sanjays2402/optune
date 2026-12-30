import Foundation

/// Preferences Optune remembers for a device and re-applies when it wakes or
/// reconnects. Mirrors the persisted per-device fields in the app's
/// `DeviceSettings`; kept here so the restore decision can be tested without
/// hardware.
public struct DevicePreferences: Equatable, Sendable {
    public var dpi: Int?
    public var smartShiftEnabled: Bool?
    public var smartShiftThreshold: UInt8?
    public var pointerSpeedMultiplier: Double?
    public var wheelInverted: Bool?
    public var wheelRatchet: Bool?
    public var thumbWheelDiverted: Bool?
    public var thumbWheelInverted: Bool?

    public init(
        dpi: Int? = nil,
        smartShiftEnabled: Bool? = nil,
        smartShiftThreshold: UInt8? = nil,
        pointerSpeedMultiplier: Double? = nil,
        wheelInverted: Bool? = nil,
        wheelRatchet: Bool? = nil,
        thumbWheelDiverted: Bool? = nil,
        thumbWheelInverted: Bool? = nil
    ) {
        self.dpi = dpi
        self.smartShiftEnabled = smartShiftEnabled
        self.smartShiftThreshold = smartShiftThreshold
        self.pointerSpeedMultiplier = pointerSpeedMultiplier
        self.wheelInverted = wheelInverted
        self.wheelRatchet = wheelRatchet
        self.thumbWheelDiverted = thumbWheelDiverted
        self.thumbWheelInverted = thumbWheelInverted
    }

    public var isEmpty: Bool {
        dpi == nil && smartShiftEnabled == nil && smartShiftThreshold == nil
            && pointerSpeedMultiplier == nil && wheelInverted == nil && wheelRatchet == nil
            && thumbWheelDiverted == nil && thumbWheelInverted == nil
    }
}

/// What the device reports right after connecting. Missing fields mean the
/// feature could not be read (or is not supported).
public struct DeviceSnapshot: Equatable, Sendable {
    public var dpi: Int?
    public var smartShiftEnabled: Bool?
    public var smartShiftThreshold: UInt8?
    public var pointerSpeedMultiplier: Double?
    public var wheelInverted: Bool?
    public var wheelRatchet: Bool?
    public var thumbWheelDiverted: Bool?
    public var thumbWheelInverted: Bool?

    public init(
        dpi: Int? = nil,
        smartShiftEnabled: Bool? = nil,
        smartShiftThreshold: UInt8? = nil,
        pointerSpeedMultiplier: Double? = nil,
        wheelInverted: Bool? = nil,
        wheelRatchet: Bool? = nil,
        thumbWheelDiverted: Bool? = nil,
        thumbWheelInverted: Bool? = nil
    ) {
        self.dpi = dpi
        self.smartShiftEnabled = smartShiftEnabled
        self.smartShiftThreshold = smartShiftThreshold
        self.pointerSpeedMultiplier = pointerSpeedMultiplier
        self.wheelInverted = wheelInverted
        self.wheelRatchet = wheelRatchet
        self.thumbWheelDiverted = thumbWheelDiverted
        self.thumbWheelInverted = thumbWheelInverted
    }
}

/// One write needed to bring a freshly connected device back in line with its
/// saved preferences. A nil thumb-wheel field means "leave that axis alone".
public enum RestoreStep: Equatable, Sendable {
    case dpi(Int)
    case smartShift(enabled: Bool, threshold: UInt8?)
    case pointerSpeed(Double)
    case wheelRatchet(Bool)
    case wheelInverted(Bool)
    case thumbWheel(diverted: Bool?, inverted: Bool?)
}

public enum DeviceRestore {
    /// The writes needed to restore `saved` onto a device currently reporting
    /// `current`. Settings that already match are skipped so a reconnect that
    /// lost nothing does not hammer the firmware.
    public static func plan(saved: DevicePreferences, current: DeviceSnapshot) -> [RestoreStep] {
        var steps: [RestoreStep] = []

        if let dpi = saved.dpi, dpi != current.dpi {
            steps.append(.dpi(dpi))
        }

        if let enabled = saved.smartShiftEnabled {
            let threshold = saved.smartShiftThreshold
            let differs: Bool
            if current.smartShiftEnabled != enabled {
                differs = true
            } else if enabled, let threshold {
                // Same on/off state: only a threshold change needs a write.
                differs = current.smartShiftThreshold.map { $0 != threshold } ?? true
            } else {
                differs = false
            }
            if differs {
                steps.append(.smartShift(enabled: enabled, threshold: threshold))
            }
        }

        if let speed = saved.pointerSpeedMultiplier, speed.isFinite {
            // Compare at the 8.8 fixed-point resolution the firmware stores:
            // a value read back after a write differs in the low bits otherwise.
            let wanted = PointerSpeedFeature.fixedPoint(speed)
            let have = current.pointerSpeedMultiplier.map(PointerSpeedFeature.fixedPoint)
            if have != wanted {
                steps.append(.pointerSpeed(speed))
            }
        }

        if let ratchet = saved.wheelRatchet, ratchet != current.wheelRatchet {
            steps.append(.wheelRatchet(ratchet))
        }
        if let inverted = saved.wheelInverted, inverted != current.wheelInverted {
            steps.append(.wheelInverted(inverted))
        }

        let divertedDiffers = saved.thumbWheelDiverted.map { $0 != current.thumbWheelDiverted } ?? false
        let invertedDiffers = saved.thumbWheelInverted.map { $0 != current.thumbWheelInverted } ?? false
        if divertedDiffers || invertedDiffers {
            steps.append(.thumbWheel(
                diverted: divertedDiffers ? saved.thumbWheelDiverted : nil,
                inverted: invertedDiffers ? saved.thumbWheelInverted : nil
            ))
        }

        return steps
    }
}
