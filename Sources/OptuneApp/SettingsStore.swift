import Foundation
import OptuneCore

/// Persistent per-device preferences that should survive app relaunch.
/// Stored as JSON at `~/Library/Application Support/Optune/settings.json`.
struct DeviceSettings: Codable, Equatable {
    var productID: Int
    var serialNumber: String?
    /// User's preferred DPI — applied automatically on first reconnect after a wake/relaunch.
    var preferredDPI: Int?
    /// Re-arm SmartShift on connect with this configuration.
    var smartShiftEnabled: Bool?
    var smartShiftThreshold: UInt8?
    /// Pointer-speed multiplier (0x2205 8.8 fixed point).
    var pointerSpeedMultiplier: Double?
    /// Whether to invert the wheel.
    var wheelInverted: Bool?
    /// Per-CID button remap bindings (HID++ 0x1B04 + CGEventTap dispatch).
    var remapBindings: [RemapBinding]?
    /// Gesture-button swipe bindings (hold + drag), one per CID and direction.
    var gestureBindings: [GestureBinding]?
    /// Whether to engage ratchet on connect (only meaningful for HiResWheel-capable devices).
    var wheelRatchet: Bool?
    /// Whether to divert the side thumb wheel via 0x2150 (silences/captures it on macOS).
    var thumbWheelDiverted: Bool?
    /// Whether to invert the side thumb wheel via 0x2150.
    var thumbWheelInverted: Bool?
    /// User's nickname for this device (read from 0x0007 if none stored).
    var nickname: String?
    /// Last-seen battery percentage; we keep a small ring buffer for the sparkline.
    var batteryHistory: [BatterySample]
    /// Per-device low-battery alert threshold; falls back to the app-wide value when nil.
    var lowBatteryThreshold: Int?
    /// User-defined DPI stages for the cycle action and menu bar quick-switch.
    var dpiStages: [Int]?

    init(productID: Int, serialNumber: String? = nil) {
        self.productID = productID
        self.serialNumber = serialNumber
        self.batteryHistory = []
    }

    enum CodingKeys: String, CodingKey {
        case productID, serialNumber, preferredDPI, smartShiftEnabled, smartShiftThreshold
        case pointerSpeedMultiplier, wheelInverted, remapBindings, gestureBindings
        case wheelRatchet, thumbWheelDiverted, thumbWheelInverted, nickname
        case batteryHistory, lowBatteryThreshold, dpiStages
    }
}

extension DeviceSettings {
    /// Tolerant decoding, mirroring `OptuneAppSettings`: a settings file from
    /// an older build (or a hand-edited import) that is missing a field, or
    /// has one field of the wrong type, should lose that field only. The
    /// synthesized decoder required `batteryHistory`, so any file without it
    /// failed the whole store load and reset every setting. Out-of-range
    /// numbers are clamped or dropped rather than trusted.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        productID = try c.decode(Int.self, forKey: .productID)
        serialNumber = try? c.decodeIfPresent(String.self, forKey: .serialNumber)
        let dpi = try? c.decodeIfPresent(Int.self, forKey: .preferredDPI)
        preferredDPI = (dpi ?? nil).flatMap { $0 > 0 ? $0 : nil }
        smartShiftEnabled = try? c.decodeIfPresent(Bool.self, forKey: .smartShiftEnabled)
        let threshold = try? c.decodeIfPresent(UInt8.self, forKey: .smartShiftThreshold)
        smartShiftThreshold = (threshold ?? nil).map { min(50, max(1, $0)) }
        let speed = try? c.decodeIfPresent(Double.self, forKey: .pointerSpeedMultiplier)
        pointerSpeedMultiplier = (speed ?? nil).flatMap { $0.isFinite ? min(2.0, max(0.4, $0)) : nil }
        wheelInverted = try? c.decodeIfPresent(Bool.self, forKey: .wheelInverted)
        remapBindings = try? c.decodeIfPresent([RemapBinding].self, forKey: .remapBindings)
        gestureBindings = try? c.decodeIfPresent([GestureBinding].self, forKey: .gestureBindings)
        wheelRatchet = try? c.decodeIfPresent(Bool.self, forKey: .wheelRatchet)
        thumbWheelDiverted = try? c.decodeIfPresent(Bool.self, forKey: .thumbWheelDiverted)
        thumbWheelInverted = try? c.decodeIfPresent(Bool.self, forKey: .thumbWheelInverted)
        nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        batteryHistory = (try? c.decodeIfPresent([BatterySample].self, forKey: .batteryHistory)) ?? []
        let lowBattery = try? c.decodeIfPresent(Int.self, forKey: .lowBatteryThreshold)
        lowBatteryThreshold = (lowBattery ?? nil).map { min(100, max(1, $0)) }
        let stages = try? c.decodeIfPresent([Int].self, forKey: .dpiStages)
        dpiStages = (stages ?? nil).map { $0.filter { $0 > 0 } }
    }
}

/// Top-level app preferences (notifications, login item).
struct OptuneAppSettings: Codable, Equatable {
    /// Notify when any device drops below this %. Default 20.
    var lowBatteryThreshold: Int = 20
    /// Whether the user opted into low-battery notifications.
    var lowBatteryNotificationsEnabled: Bool = true
    /// Notify when a device connects/disconnects.
    var connectionNotificationsEnabled: Bool = true
    /// Notify when the host changes (multi-host devices).
    var hostSwitchNotificationsEnabled: Bool = true
    /// Whether Optune launches at login (mirror of SMAppService state).
    var launchAtLogin: Bool = false
    /// Whether to auto-apply persisted DPI/SmartShift on reconnect.
    var autoApplyOnReconnect: Bool = true
    /// Whether per-app profiles are active.
    var appProfilesEnabled: Bool = true
    /// User-configured per-app profile list.
    var appProfiles: [AppProfile] = []
    /// Auto-update check toggle (Sparkle uses this).
    var autoUpdateEnabled: Bool = true
    /// Whether the welcome window has been completed once.
    var welcomeCompleted: Bool = false
    /// Whether ⌃⌥D cycles DPI stages system-wide.
    var dpiHotkeyEnabled: Bool = false
    /// Whether ⌃⌥1/2/3 switch Easy-Switch hosts system-wide.
    var hostHotkeysEnabled: Bool = false
    /// Whether `optune://` URLs may control the device (off by default — any web page can open a URL).
    var urlSchemeEnabled: Bool = false
    /// Automatic settings backup to a user-chosen folder.
    var backupEnabled: Bool = false
    var backupFolderPath: String?
    /// How far a gesture-button swipe has to go.
    var swipeDistance: GestureRecognizer.SwipeDistance = .normal
    /// Notify when charging reaches 100 %.
    var chargedNotificationsEnabled: Bool = false

    init() {}

    enum CodingKeys: String, CodingKey {
        case lowBatteryThreshold, lowBatteryNotificationsEnabled
        case connectionNotificationsEnabled, hostSwitchNotificationsEnabled
        case launchAtLogin, autoApplyOnReconnect
        case appProfilesEnabled, appProfiles, autoUpdateEnabled, welcomeCompleted, dpiHotkeyEnabled
        case hostHotkeysEnabled, urlSchemeEnabled, backupEnabled, backupFolderPath, swipeDistance, chargedNotificationsEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lowBatteryThreshold              = (try? c.decodeIfPresent(Int.self,    forKey: .lowBatteryThreshold))              ?? 20
        lowBatteryNotificationsEnabled   = (try? c.decodeIfPresent(Bool.self,   forKey: .lowBatteryNotificationsEnabled))   ?? true
        connectionNotificationsEnabled   = (try? c.decodeIfPresent(Bool.self,   forKey: .connectionNotificationsEnabled))   ?? true
        hostSwitchNotificationsEnabled   = (try? c.decodeIfPresent(Bool.self,   forKey: .hostSwitchNotificationsEnabled))   ?? true
        launchAtLogin                    = (try? c.decodeIfPresent(Bool.self,   forKey: .launchAtLogin))                    ?? false
        autoApplyOnReconnect             = (try? c.decodeIfPresent(Bool.self,   forKey: .autoApplyOnReconnect))             ?? true
        appProfilesEnabled               = (try? c.decodeIfPresent(Bool.self,   forKey: .appProfilesEnabled))               ?? true
        appProfiles                      = (try? c.decodeIfPresent([AppProfile].self, forKey: .appProfiles))                ?? []
        autoUpdateEnabled                = (try? c.decodeIfPresent(Bool.self,   forKey: .autoUpdateEnabled))                ?? true
        welcomeCompleted                 = (try? c.decodeIfPresent(Bool.self,   forKey: .welcomeCompleted))                 ?? false
        dpiHotkeyEnabled                 = (try? c.decodeIfPresent(Bool.self,   forKey: .dpiHotkeyEnabled))                 ?? false
        hostHotkeysEnabled               = (try? c.decodeIfPresent(Bool.self,   forKey: .hostHotkeysEnabled))               ?? false
        urlSchemeEnabled                 = (try? c.decodeIfPresent(Bool.self,   forKey: .urlSchemeEnabled))                 ?? false
        backupEnabled                    = (try? c.decodeIfPresent(Bool.self,   forKey: .backupEnabled))                    ?? false
        backupFolderPath                 = try? c.decodeIfPresent(String.self,  forKey: .backupFolderPath)
        chargedNotificationsEnabled      = (try? c.decodeIfPresent(Bool.self,   forKey: .chargedNotificationsEnabled))      ?? false
        swipeDistance                    = (try? c.decodeIfPresent(GestureRecognizer.SwipeDistance.self, forKey: .swipeDistance)) ?? .normal
    }
}

/// Loads and saves Optune persistent state. Single source of truth — `DeviceModel`
/// wraps a `SettingsStore` and observes its writes to keep behaviour consistent
/// across app, CLI, and showcase invocations.
@MainActor
final class SettingsStore {
    static let shared = SettingsStore()

    private let storeURL: URL
    internal var app: OptuneAppSettings
    internal var devices: [DeviceSettings]

    init() {
        let fm = FileManager.default
        let support = (try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fm.homeDirectoryForCurrentUser
        let dir = support.appendingPathComponent("Optune", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        storeURL = dir.appendingPathComponent("settings.json")

        // `save()` writes dates as ISO-8601 strings, so the loader must use a
        // matching strategy. The default decoder expects a numeric timestamp
        // and fails on the first battery sample, which silently reset every
        // setting on the next launch. Accept the legacy numeric form too, in
        // case a settings file predates the ISO-8601 encoder.
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let string = try? container.decode(String.self),
               let date = ISO8601DateFormatter().date(from: string) {
                return date
            }
            let seconds = try container.decode(Double.self)
            return Date(timeIntervalSinceReferenceDate: seconds)
        }
        if let data = try? Data(contentsOf: storeURL),
           let payload = try? decoder.decode(StorePayload.self, from: data) {
            self.app = payload.app
            self.devices = payload.devices
        } else {
            self.app = OptuneAppSettings()
            self.devices = []
        }
    }

    private struct StorePayload: Codable {
        var app: OptuneAppSettings
        var devices: [DeviceSettings]
    }

    private func save() {
        let payload = StorePayload(app: app, devices: devices)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(payload) {
            try? data.write(to: storeURL, options: .atomic)
        }
        SettingsBackup.shared.scheduleWrite()
    }

    func updateApp(_ mutate: (inout OptuneAppSettings) -> Void) {
        mutate(&app)
        save()
    }

    func settings(for device: LogitechDevice) -> DeviceSettings {
        if let existing = devices.first(where: { matches($0, device: device) }) {
            return existing
        }
        return DeviceSettings(productID: device.productID, serialNumber: device.serialNumber)
    }

    func update(for device: LogitechDevice, _ mutate: (inout DeviceSettings) -> Void) {
        var current = settings(for: device)
        mutate(&current)
        if let idx = devices.firstIndex(where: { matches($0, device: device) }) {
            devices[idx] = current
        } else {
            devices.append(current)
        }
        save()
    }

    /// Returns the persisted battery samples for this device (newest last).
    func batteryHistory(for device: LogitechDevice) -> [BatterySample] {
        settings(for: device).batteryHistory
    }

    /// Append a battery reading to this device's history. Unchanged readings are
    /// collapsed and entries older than two weeks are pruned (see `BatteryHistoryPolicy`).
    func recordBattery(percent: Int, charging: Bool, for device: LogitechDevice) {
        update(for: device) { settings in
            settings.batteryHistory = BatteryHistoryPolicy.appending(
                BatterySample(timestamp: Date(), percent: percent, charging: charging),
                to: settings.batteryHistory
            )
        }
    }

    /// Effective low-battery threshold for a device (per-device override, else global).
    func lowBatteryThreshold(for device: LogitechDevice) -> Int {
        settings(for: device).lowBatteryThreshold ?? app.lowBatteryThreshold
    }

    private func matches(_ stored: DeviceSettings, device: LogitechDevice) -> Bool {
        if let s1 = stored.serialNumber, let s2 = device.serialNumber, !s1.isEmpty, !s2.isEmpty {
            return s1 == s2 && stored.productID == device.productID
        }
        return stored.productID == device.productID
    }
}
