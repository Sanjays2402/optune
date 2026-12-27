import Foundation

/// Static information about a known Logitech device family.
/// Mirrors Solaar/logiops/Mouser per-device tables but Swift-typed and built-in.
public struct DeviceDescriptor: Sendable, Hashable, Codable {
    public let modelName: String
    public let codename: String
    public let pids: Set<Int>

    /// Capability flags. Set to `false` only when we know the family lacks the
    /// hardware (e.g. MX Vertical has no thumb wheel). HID++ probing is still
    /// the source of truth at runtime.
    public let supportsBattery: Bool
    public let supportsDPI: Bool
    public let supportsSmartShift: Bool
    public let supportsThumbWheel: Bool
    public let supportsButtonRemap: Bool
    public let supportsGestures: Bool
    public let supportsSmoothScroll: Bool
    public let supportsEasySwitch: Bool

    /// Hardware DPI bounds. We clamp slider/CLI values to these.
    public let dpiMin: Int
    public let dpiMax: Int

    /// Default sensitivity threshold for SmartShift Enhanced (1...50).
    public let defaultSmartShiftThreshold: UInt8

    public init(
        modelName: String,
        codename: String,
        pids: Set<Int>,
        supportsBattery: Bool = true,
        supportsDPI: Bool = true,
        supportsSmartShift: Bool = true,
        supportsThumbWheel: Bool = true,
        supportsButtonRemap: Bool = true,
        supportsGestures: Bool = true,
        supportsSmoothScroll: Bool = true,
        supportsEasySwitch: Bool = true,
        dpiMin: Int = 200,
        dpiMax: Int = 8000,
        defaultSmartShiftThreshold: UInt8 = 25
    ) {
        self.modelName = modelName
        self.codename = codename
        self.pids = pids
        self.supportsBattery = supportsBattery
        self.supportsDPI = supportsDPI
        self.supportsSmartShift = supportsSmartShift
        self.supportsThumbWheel = supportsThumbWheel
        self.supportsButtonRemap = supportsButtonRemap
        self.supportsGestures = supportsGestures
        self.supportsSmoothScroll = supportsSmoothScroll
        self.supportsEasySwitch = supportsEasySwitch
        self.dpiMin = dpiMin
        self.dpiMax = dpiMax
        self.defaultSmartShiftThreshold = defaultSmartShiftThreshold
    }
}

// MARK: - JSON envelope

/// Wire format for `Resources/devices.json`. PIDs are hex strings ("0xB034")
/// for human readability — translated to Int on load.
private struct DeviceRegistryFile: Decodable {
    let version: Int
    let devices: [DeviceEntry]

    struct DeviceEntry: Decodable {
        let modelName: String
        let codename: String
        let pids: [String]
        let supportsBattery: Bool
        let supportsDPI: Bool
        let supportsSmartShift: Bool
        let supportsThumbWheel: Bool
        let supportsButtonRemap: Bool
        let supportsGestures: Bool
        let supportsSmoothScroll: Bool
        let supportsEasySwitch: Bool
        let dpiMin: Int
        let dpiMax: Int
        let defaultSmartShiftThreshold: UInt8

        func toDescriptor() -> DeviceDescriptor? {
            // Reject the whole entry on any malformed field. Silently
            // dropping one bad PID, or accepting inverted DPI bounds from a
            // community devices.json edit, produces a descriptor that
            // matches the wrong device or clamps every DPI to one value.
            var parsed: [Int] = []
            for pid in pids {
                let trimmed = pid.lowercased().hasPrefix("0x")
                    ? String(pid.dropFirst(2))
                    : pid
                guard !trimmed.isEmpty,
                      trimmed.allSatisfy({ $0.isHexDigit }),
                      let value = Int(trimmed, radix: 16),
                      (1...0xFFFF).contains(value) else { return nil }
                parsed.append(value)
            }
            guard !parsed.isEmpty,
                  dpiMin > 0, dpiMax > dpiMin, dpiMax <= 32_000,
                  (1...50).contains(defaultSmartShiftThreshold) else { return nil }
            return DeviceDescriptor(
                modelName: modelName,
                codename: codename,
                pids: Set(parsed),
                supportsBattery: supportsBattery,
                supportsDPI: supportsDPI,
                supportsSmartShift: supportsSmartShift,
                supportsThumbWheel: supportsThumbWheel,
                supportsButtonRemap: supportsButtonRemap,
                supportsGestures: supportsGestures,
                supportsSmoothScroll: supportsSmoothScroll,
                supportsEasySwitch: supportsEasySwitch,
                dpiMin: dpiMin,
                dpiMax: dpiMax,
                defaultSmartShiftThreshold: defaultSmartShiftThreshold
            )
        }
    }
}

/// Built-in registry of Logitech devices Optune has descriptors for.
///
/// The canonical source is `Sources/OptuneCore/Resources/devices.json` — community
/// PRs adding devices only need to edit that file. The Swift fallbacks below mirror
/// the JSON 1:1 and are used only if the bundle resource is missing (e.g. some test
/// configurations).
///
/// PIDs sourced from Solaar's `lib/logitech_receiver/descriptors.py` and Mouser's
/// `core/logi_devices.py`. When a device pairs over multiple transports
/// (Bluetooth direct vs Bolt receiver) only the **direct** PID is canonical;
/// the receiver enumerates as a separate USB device.
public enum DeviceRegistry {

    public static let mxMaster4 = DeviceDescriptor(
        modelName: "MX Master 4",
        codename: "mx-master-4",
        pids: [0xB042],
        supportsGestures: true,
        dpiMax: 8000
    )

    public static let mxMaster3S = DeviceDescriptor(
        modelName: "MX Master 3S",
        codename: "mx-master-3s",
        pids: [0xB034],
        supportsGestures: true,
        dpiMax: 8000
    )

    public static let mxMaster3 = DeviceDescriptor(
        modelName: "MX Master 3",
        codename: "mx-master-3",
        pids: [0xB023, 0x4082],
        supportsGestures: true,
        dpiMax: 4000
    )

    public static let mxMaster2S = DeviceDescriptor(
        modelName: "MX Master 2S",
        codename: "mx-master-2s",
        pids: [0xB019, 0x4069],
        supportsGestures: true,
        dpiMax: 4000
    )

    public static let mxMaster = DeviceDescriptor(
        modelName: "MX Master",
        codename: "mx-master",
        pids: [0xB012, 0x4041],
        supportsGestures: true,
        dpiMax: 4000
    )

    public static let mxVertical = DeviceDescriptor(
        modelName: "MX Vertical",
        codename: "mx-vertical",
        pids: [0xB020, 0x407B],
        supportsThumbWheel: false,
        supportsGestures: false,
        dpiMax: 4000
    )

    public static let mxAnywhere3S = DeviceDescriptor(
        modelName: "MX Anywhere 3S",
        codename: "mx-anywhere-3s",
        pids: [0xB037],
        supportsThumbWheel: false,
        supportsGestures: true,
        dpiMax: 8000
    )

    public static let mxAnywhere3 = DeviceDescriptor(
        modelName: "MX Anywhere 3",
        codename: "mx-anywhere-3",
        pids: [0xB025],
        supportsThumbWheel: false,
        supportsGestures: true,
        dpiMax: 4000
    )

    public static let mxAnywhere2S = DeviceDescriptor(
        modelName: "MX Anywhere 2S",
        codename: "mx-anywhere-2s",
        pids: [0xB01A, 0x406A],
        supportsThumbWheel: false,
        supportsGestures: true,
        dpiMax: 4000
    )

    private static let fallback: [DeviceDescriptor] = [
        mxMaster4, mxMaster3S, mxMaster3, mxMaster2S, mxMaster,
        mxVertical, mxAnywhere3S, mxAnywhere3, mxAnywhere2S,
    ]

    /// Whether `devices.json` came along with the program.
    public static var isBundled: Bool { OptuneResources.url("devices", "json", in: "OptuneCore") != nil }

    /// Lazily loaded from the bundled `devices.json`, with the hardcoded
    /// fallbacks above as a safety net.
    public static let all: [DeviceDescriptor] = {
        guard let url = OptuneResources.url("devices", "json", in: "OptuneCore"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(DeviceRegistryFile.self, from: data),
              file.version == 1
        else {
            return fallback
        }
        let parsed = file.devices.compactMap { $0.toDescriptor() }
        return parsed.isEmpty ? fallback : parsed
    }()

    /// Match an enumerated device against the registry.
    public static func descriptor(for device: LogitechDevice) -> DeviceDescriptor? {
        all.first { $0.pids.contains(device.productID) }
    }

    /// The registry entry, or for a model it does not know yet, one made up from what the device says about
    /// itself. What it can really do is asked over HID++ either way.
    public static func resolved(for device: LogitechDevice) -> DeviceDescriptor {
        descriptor(for: device) ?? DeviceDescriptor(
            modelName: device.displayName,
            codename: String(format: "pid-%04x", device.productID),
            pids: [device.productID]
        )
    }

    /// USB receivers. They answer HID++ themselves but have no sensor, wheel or battery.
    static func isReceiver(_ device: LogitechDevice) -> Bool {
        (0xC500...0xC5FF).contains(device.productID)
            || device.productName.localizedCaseInsensitiveContains("receiver")
    }

    /// Mice and keyboards that can be configured, known models first. One entry per product, however many
    /// interfaces it has.
    public static func configurable(in devices: [LogitechDevice]) -> [LogitechDevice] {
        func rank(_ d: LogitechDevice) -> Int? {
            if d.isMXMaster3S { return 0 }
            if descriptor(for: d) != nil { return 1 }
            if isReceiver(d) { return nil }
            // Generic desktop page: 2 is a mouse, 6 a keyboard. Over Bluetooth HID++ shares that interface.
            if d.usagePage == 0x01, d.usage == 0x02 { return 2 }
            if d.usagePage == 0x01, d.usage == 0x06 { return 3 }
            return d.speaksHIDPP ? 4 : nil
        }
        var best: [Int: (rank: Int, device: LogitechDevice)] = [:]
        for device in devices {
            guard let r = rank(device) else { continue }
            guard let had = best[device.productID] else { best[device.productID] = (r, device); continue }
            // The interface that speaks HID++ stands for the device, with the better rank of the two.
            let better = device.speaksHIDPP && !had.device.speaksHIDPP
            best[device.productID] = (min(r, had.rank), better ? device : had.device)
        }
        return best.values.sorted { ($0.rank, $0.device.productID) < ($1.rank, $1.device.productID) }.map(\.device)
    }

    /// Clamp a DPI value to the device's hardware range.
    public static func clampDPI(_ value: Int, for descriptor: DeviceDescriptor?) -> Int {
        let a = descriptor?.dpiMin ?? 200
        let b = descriptor?.dpiMax ?? 8000
        return max(min(a, b), min(max(a, b), value))
    }
}

// MARK: - Convenience flags on LogitechDevice

extension LogitechDevice {
    /// Heuristic: does this entry look like an MX Master 3S across transports?
    public var isMXMaster3S: Bool {
        DeviceRegistry.mxMaster3S.pids.contains(productID)
    }

    /// Any of the MX Master family — useful for screenshot/UI defaulting.
    public var isMXMaster: Bool {
        let pids = DeviceRegistry.mxMaster.pids
            .union(DeviceRegistry.mxMaster2S.pids)
            .union(DeviceRegistry.mxMaster3.pids)
            .union(DeviceRegistry.mxMaster3S.pids)
            .union(DeviceRegistry.mxMaster4.pids)
        return pids.contains(productID)
    }
}
