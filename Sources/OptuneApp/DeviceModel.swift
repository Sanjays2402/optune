import Combine
import Foundation
import OptuneCore

/// One snapshot of a device's HID++ telemetry. UI-bindable.
struct DeviceTelemetry: Equatable {

    enum Battery: Equatable {
        case unknown
        case unavailable(String)
        case ok(percent: UInt8, charging: Bool, externalPower: Bool)

        var percent: Int? {
            if case .ok(let p, _, _) = self { return Int(p) } else { return nil }
        }

        var isCharging: Bool {
            if case .ok(_, let c, _) = self { return c } else { return false }
        }
    }

    enum DPI: Equatable {
        case unknown
        case unavailable(String)
        case ok(current: Int, min: Int, max: Int, step: Int?, defaultDPI: Int?)

        var current: Int? {
            if case .ok(let c, _, _, _, _) = self { return c } else { return nil }
        }
    }

    enum SmartShift: Equatable {
        case unknown
        case unavailable(String)
        case ok(enabled: Bool, threshold: UInt8, defaultThreshold: UInt8)
    }

    enum Buttons: Equatable {
        case unknown
        case unavailable(String)
        case ok(controls: [SerializableControl])

        var count: Int {
            if case .ok(let cs) = self { return cs.count } else { return 0 }
        }
    }

    enum Firmware: Equatable {
        case unknown
        case unavailable(String)
        case ok(entities: [Entity], serial: String?)

        struct Entity: Equatable, Identifiable, Hashable {
            let index: UInt8
            let kind: String
            let prefix: String
            let number: String
            let revision: String
            let build: UInt16
            var id: UInt8 { index }
            var displayVersion: String { "\(prefix)\(number).\(revision).\(build)" }
        }
    }

    enum Host: Equatable {
        case unknown
        case unavailable(String)
        case ok(currentHost: UInt8, hosts: [HostInfo])

        struct HostInfo: Equatable, Identifiable, Hashable {
            let index: UInt8
            let isPaired: Bool
            let isCurrent: Bool
            let name: String
            var id: UInt8 { index }
        }
    }

    enum Wheel: Equatable {
        case unknown
        case unavailable(String)
        case ok(invert: Bool, ratchet: Bool, multiplier: UInt8)
    }

    enum PointerSpeed: Equatable {
        case unknown
        case unavailable(String)
        case ok(level: UInt8, multiplier: Double)
    }

    enum WirelessLink: Equatable {
        case unknown
        case unavailable(String)
        case ok(linkOK: Bool, isPowerSwitch: Bool)
    }

    enum Backlight: Equatable {
        case unknown
        case unavailable(String)
        case ok(enabled: Bool, mode: UInt8, level: UInt8, maxLevel: UInt8)
    }

    enum FnLock: Equatable {
        case unknown
        case unavailable(String)
        case ok(host: UInt8, fnLockOn: Bool, isInvertible: Bool)
    }

    enum Onboard: Equatable {
        case unknown
        case unavailable(String)
        case ok(mode: UInt8, activeProfile: UInt8, profileCount: Int)
    }

    enum ThumbWheel: Equatable {
        case unknown
        case unavailable(String)
        case ok(diverted: Bool, inverted: Bool)
    }

    /// Sendable, Equatable mirror of `ReprogControlsV4Feature.Control`. Lets us
    /// keep `DeviceTelemetry` Equatable and pass it through `@Published`.
    struct SerializableControl: Equatable, Identifiable, Hashable {
        var id: UInt8 { index }
        let index: UInt8
        let cid: UInt16
        let name: String
        let isReprogrammable: Bool
        let isMouseButton: Bool
        let position: UInt8
    }

    var battery: Battery = .unknown
    var dpi: DPI = .unknown
    var smartShift: SmartShift = .unknown
    var buttons: Buttons = .unknown
    var firmware: Firmware = .unknown
    var hosts: Host = .unknown
    var wheel: Wheel = .unknown
    var pointerSpeed: PointerSpeed = .unknown
    var wirelessLink: WirelessLink = .unknown
    var backlight: Backlight = .unknown
    var fnLock: FnLock = .unknown
    var onboard: Onboard = .unknown
    var thumbWheel: ThumbWheel = .unknown
    var lastUpdated: Date?
}

@MainActor
final class DeviceModel: ObservableObject {
    @Published private(set) var devices: [LogitechDevice] = []
    @Published private(set) var lastRefresh: Date = .distantPast
    @Published private(set) var telemetry: DeviceTelemetry = DeviceTelemetry()
    @Published private(set) var isPolling: Bool = false
    @Published private(set) var deviceNickname: String = ""

    /// Per-app profile manager. Owns the NSWorkspace observer and the
    /// profile rules; instantiated here so views can pull it from the model.
    let appProfileManager: AppProfileManager = AppProfileManager()

    /// True when the most recent telemetry sweep tripped the "Input Monitoring
    /// not granted" code path. Drives the orange permission banner in Settings.
    var permissionMissing: Bool {
        let reasons: [String] = [
            telemetry.battery.unavailableReason,
            telemetry.dpi.unavailableReason,
            telemetry.smartShift.unavailableReason,
            telemetry.buttons.unavailableReason
        ].compactMap { $0 }
        return reasons.contains { $0.localizedCaseInsensitiveContains("input monitoring") }
            || reasons.contains { $0.localizedCaseInsensitiveContains("no reply") }
    }

    private var refreshTask: Task<Void, Never>?
    private var telemetryTask: Task<Void, Never>?
    private var sleepObserver: SleepObserver?
    private let store = SettingsStore.shared

    init() {
        refresh()
        OptuneNotifications.shared.requestAuthorizationIfNeeded()
        appProfileManager.deviceModel = self
        installRemapDispatcher()
        syncDPIHotkey()
        AutomationController.shared.attach(self)
        sleepObserver = SleepObserver { [weak self] in
            Task { @MainActor [weak self] in
                self?.refresh()
                self?.refreshTelemetryNow()
            }
        }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                self?.refresh()
            }
        }
        telemetryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            while !Task.isCancelled {
                await self?.pollTelemetry()
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
    }

    /// Wire the global `RemapActionDispatcher` so the lower-level
    /// `RemapEngine` can fire `cycleDPI`, `toggleSmartShift`, and
    /// `toggleScrollMode` without holding a reference to us.
    /// Each closure captures `self` weakly so the dispatcher (singleton)
    /// doesn't keep us alive past app exit.
    private func installRemapDispatcher() {
        let d = RemapActionDispatcher()
        d.onCycleDPI = { [weak self] in self?.cycleDPIPreset() }
        d.onToggleSmartShift = { [weak self] in self?.toggleSmartShiftFromRemap() }
        d.onToggleScrollMode = { [weak self] in self?.toggleScrollModeFromRemap() }
        RemapActionDispatcher.shared = d
    }

    // MARK: - DPI stages

    /// User-saved stages (empty → use range-derived defaults).
    @Published private(set) var storedDPIStages: [Int] = []
    @Published private(set) var dpiHotkeyEnabled: Bool = SettingsStore.shared.app.dpiHotkeyEnabled

    /// Effective stages: the user's list, or low/mid/high for the device's range.
    var dpiStages: [Int] {
        guard case let .ok(_, lo, hi, step, _) = telemetry.dpi else { return storedDPIStages }
        let base = storedDPIStages.isEmpty ? DPIStages.defaults(min: lo, max: hi, step: step) : storedDPIStages
        return DPIStages.normalize(base, min: lo, max: hi, step: step)
    }

    func setDPIStages(_ stages: [Int]) {
        guard case let .ok(_, lo, hi, step, _) = telemetry.dpi else { return }
        let clean = DPIStages.normalize(stages, min: lo, max: hi, step: step)
        storedDPIStages = clean
        if let device = primaryDevice {
            store.update(for: device) { $0.dpiStages = clean.isEmpty ? nil : clean }
        }
    }

    func addCurrentDPIStage() {
        guard case let .ok(current, _, _, _, _) = telemetry.dpi else { return }
        setDPIStages(dpiStages + [current])
    }

    func removeDPIStage(_ value: Int) {
        // Keep at least one stage; an empty list would silently revert to defaults.
        let remaining = dpiStages.filter { $0 != value }
        if !remaining.isEmpty { setDPIStages(remaining) }
    }

    func resetDPIStages() {
        storedDPIStages = []
        if let device = primaryDevice { store.update(for: device) { $0.dpiStages = nil } }
    }

    /// Enable/disable the ⌃⌥D system-wide "next DPI stage" hotkey.
    func setDPIHotkeyEnabled(_ enabled: Bool) {
        dpiHotkeyEnabled = enabled
        store.updateApp { $0.dpiHotkeyEnabled = enabled }
        syncDPIHotkey()
    }

    private func syncDPIHotkey() {
        if dpiHotkeyEnabled {
            GlobalHotkey.shared.register(id: 1, keyCode: 2) { [weak self] in   // kVK_ANSI_D: next stage
                Task { @MainActor in self?.cycleDPIPreset() }
            }
            GlobalHotkey.shared.register(id: 2, keyCode: 33) { [weak self] in  // kVK_ANSI_LeftBracket: previous stage
                Task { @MainActor in self?.cycleDPIPreviousPreset() }
            }
        } else {
            GlobalHotkey.shared.unregister(id: 1)
            GlobalHotkey.shared.unregister(id: 2)
        }
    }

    /// Jump to the next DPI stage (wraps). Used by the remap action, the hotkey,
    /// and the menu bar.
    func cycleDPIPreset() {
        guard case let .ok(current, _, _, _, _) = telemetry.dpi,
              let next = DPIStages.next(after: current, in: dpiStages) else { return }
        applyDPI(next)
    }

    /// Jump to the previous DPI stage (wraps). Bound to ⌃⌥[ and `optune://dpi/prev`.
    func cycleDPIPreviousPreset() {
        guard case let .ok(current, _, _, _, _) = telemetry.dpi,
              let previous = DPIStages.previous(before: current, in: dpiStages) else { return }
        applyDPI(previous)
    }

    /// Flip SmartShift on/off — keeps current threshold.
    private func toggleSmartShiftFromRemap() {
        guard case let .ok(enabled, threshold, _) = telemetry.smartShift else { return }
        setSmartShiftEnabled(!enabled, threshold: threshold)
    }

    /// Flip wheel ratchet/free-spin without touching invert.
    private func toggleScrollModeFromRemap() {
        guard case let .ok(_, ratchet, _) = telemetry.wheel else { return }
        setWheelRatchet(!ratchet)
    }

    deinit {
        refreshTask?.cancel()
        telemetryTask?.cancel()
    }

    func refresh() {
        let previous = devices
        let next = HIDEnumerator.logitechDevices()
        let appearing = Set(next.map { $0.productID }).subtracting(devices.map { $0.productID })
        let gone = Set(devices.map { $0.productID }).subtracting(next.map { $0.productID })
        for device in next where appearing.contains(device.productID) {
            OptuneLog.protect(device.serialNumber)   // keep serials out of the log
            OptuneLog.write(.info, "devices", "connected \(String(format: "0x%04X", device.productID)) via \(device.transport ?? "unknown")")
        }
        for pid in gone {
            OptuneLog.write(.info, "devices", "disconnected \(String(format: "0x%04X", pid))")
        }
        self.devices = next
        self.lastRefresh = Date()
        for device in previous where gone.contains(device.productID) {
            // Record the down edge so the next successful poll fires the
            // "reconnected" notification instead of being suppressed as first sight.
            OptuneNotifications.shared.notifyConnectionChange(
                deviceKey: connectionKey(for: device),
                deviceLabel: displayLabel(for: device),
                connected: false,
                enabled: store.app.connectionNotificationsEnabled
            )
        }
        syncSession()
    }

    /// Stable per-device key for notification dedup.
    private func connectionKey(for device: LogitechDevice) -> String {
        "\(device.productID):\(device.serialNumber ?? "?")"
    }

    /// Name to show in notifications: user's nickname, else the model name.
    private func displayLabel(for device: LogitechDevice) -> String {
        if let stored = store.settings(for: device).nickname, !stored.isEmpty { return stored }
        if let primary = primaryDevice,
           primary.registryID == device.registryID,
           primary.productID == device.productID,
           !deviceNickname.isEmpty { return deviceNickname }
        return DeviceRegistry.resolved(for: device).modelName
    }

    /// Which connection the saved settings, remaps and open transport belong to.
    private struct Session: Equatable {
        let productID: Int
        let registryID: UInt64?
    }
    private var session: Session?

    /// Starts over when the primary device changed or came back. A mouse that slept or was switched to
    /// another computer returns as a new connection: the old transport is dead, and the mouse has
    /// forgotten which buttons were diverted.
    private func syncSession() {
        let primary = primaryDevice
        let now = primary.map { Session(productID: $0.productID, registryID: $0.registryID) }
        guard now != session else { return }
        session = now
        remapEngine = nil
        remapTransport?.close()
        remapTransport = nil
        identifyToken = nil
        pressedCIDs = []
        guard let primary else {
            telemetry = DeviceTelemetry()
            return
        }
        let settings = store.settings(for: primary)
        storedDPIStages = settings.dpiStages ?? []
        remapBindings = Dictionary((settings.remapBindings ?? []).map { ($0.cid, $0.action) }, uniquingKeysWith: { $1 })
        var gestures: [UInt16: [GestureDirection: RemapAction]] = [:]
        for g in settings.gestureBindings ?? [] { gestures[g.cid, default: [:]][g.direction] = g.action }
        gestureActions = gestures
        Task { [weak self] in
            guard let self else { return }
            if self.store.app.autoApplyOnReconnect {
                await self.restoreSavedPreferences(for: primary)
            }
            await self.reconcileRemapEngine(for: primary)
            await self.pollTelemetry()
        }
    }

    func refreshTelemetryNow() {
        Task { await pollTelemetry() }
    }

    // MARK: - Restore saved preferences on reconnect

    /// Re-apply the settings remembered for this device (DPI, SmartShift, pointer
    /// speed, wheel, thumb wheel) after it wakes, reconnects or the app relaunches.
    private func restoreSavedPreferences(for device: LogitechDevice) async {
        let saved = store.settings(for: device)
        let preferences = DevicePreferences(
            dpi: saved.preferredDPI,
            smartShiftEnabled: saved.smartShiftEnabled,
            smartShiftThreshold: saved.smartShiftThreshold,
            pointerSpeedMultiplier: saved.pointerSpeedMultiplier,
            wheelInverted: saved.wheelInverted,
            wheelRatchet: saved.wheelRatchet,
            thumbWheelDiverted: saved.thumbWheelDiverted,
            thumbWheelInverted: saved.thumbWheelInverted
        )
        guard !preferences.isEmpty else { return }
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }

        let current = await Self.readRestoreSnapshot(on: transport)
        let plan = DeviceRestore.plan(saved: preferences, current: current)
        guard !plan.isEmpty else { return }
        OptuneLog.write(.info, "restore", "re-applying \(plan.count) saved setting(s) after reconnect")
        for step in plan {
            do {
                try await Self.applyRestoreStep(step, on: transport, device: device)
            } catch {
                OptuneLog.write(.warning, "restore", "could not re-apply \(step): \(error)")
            }
        }
    }

    /// Re-apply the saved settings on demand (General → On reconnect → Apply now).
    func restoreSavedSettingsNow() {
        guard let device = primaryDevice else { return }
        Task { [weak self] in
            guard let self else { return }
            await self.restoreSavedPreferences(for: device)
            await self.pollTelemetry()
        }
    }

    private static func readRestoreSnapshot(on transport: HIDPPTransport) async -> DeviceSnapshot {
        var snapshot = DeviceSnapshot()
        if let dpi = try? await AdjustableDPIFeature.snapshot(on: transport) {
            snapshot.dpi = dpi.currentDPI
        }
        if let shift = try? await SmartShiftFeature.snapshot(on: transport) {
            snapshot.smartShiftEnabled = shift.smartShiftEnabled
            snapshot.smartShiftThreshold = shift.autoDisengage == 0xFF ? shift.defaultThreshold : shift.autoDisengage
        }
        if let lookup = try? await RootFeature.getFeature(on: transport, featureID: PointerSpeedFeature.id),
           lookup.isPresent,
           let speed = try? await PointerSpeedFeature.getSpeed(on: transport, featureIndex: lookup.featureIndex) {
            snapshot.pointerSpeedMultiplier = speed
        }
        if let wheel = try? await HiResWheelFeature.snapshot(on: transport) {
            snapshot.wheelInverted = wheel.mode.contains(.inverted)
            snapshot.wheelRatchet = wheel.isRatchet
        }
        if let thumb = try? await ThumbWheelFeature.snapshot(on: transport) {
            snapshot.thumbWheelDiverted = thumb.diverted
            snapshot.thumbWheelInverted = thumb.inverted
        }
        return snapshot
    }

    private static func applyRestoreStep(_ step: RestoreStep, on transport: HIDPPTransport, device: LogitechDevice) async throws {
        switch step {
        case .dpi(let value):
            let lookup = try await RootFeature.getFeature(on: transport, featureID: AdjustableDPIFeature.id)
            guard lookup.isPresent else { return }
            let range = try? await AdjustableDPIFeature.getDPIList(on: transport, featureIndex: lookup.featureIndex)
            let clamped = AdjustableDPIFeature.clamp(value, reported: range, device: device)
            _ = try await AdjustableDPIFeature.setDPI(on: transport, featureIndex: lookup.featureIndex, dpi: clamped)

        case .smartShift(let enabled, let threshold):
            guard let endpoint = try await SmartShiftFeature.locate(on: transport) else { return }
            let effective: UInt8
            if let threshold {
                effective = threshold
            } else {
                let status = try await SmartShiftFeature.getStatus(on: transport, endpoint: endpoint)
                effective = (1...50).contains(status.autoDisengage) ? status.autoDisengage : status.defaultThreshold
            }
            _ = try await SmartShiftFeature.setStatus(
                on: transport,
                endpoint: endpoint,
                enabled: enabled,
                threshold: effective
            )

        case .pointerSpeed(let multiplier):
            let lookup = try await RootFeature.getFeature(on: transport, featureID: PointerSpeedFeature.id)
            guard lookup.isPresent else { return }
            _ = try await PointerSpeedFeature.setSpeed(
                on: transport,
                featureIndex: lookup.featureIndex,
                multiplier: multiplier
            )

        case .wheelRatchet(let ratchet):
            _ = try await HiResWheelFeature.setRatchet(on: transport, engaged: ratchet)

        case .wheelInverted(let inverted):
            let lookup = try await RootFeature.getFeature(on: transport, featureID: HiResWheelFeature.id)
            guard lookup.isPresent else { return }
            var mode = try await HiResWheelFeature.getMode(on: transport, featureIndex: lookup.featureIndex)
            if inverted {
                mode.insert(.inverted)
            } else {
                mode.remove(.inverted)
            }
            _ = try await HiResWheelFeature.setMode(on: transport, featureIndex: lookup.featureIndex, mode: mode)

        case .thumbWheel(let diverted, let inverted):
            let lookup = try await RootFeature.getFeature(on: transport, featureID: ThumbWheelFeature.id)
            guard lookup.isPresent else { return }
            let current = try await ThumbWheelFeature.getStatus(on: transport, featureIndex: lookup.featureIndex)
            _ = try await ThumbWheelFeature.setStatus(
                on: transport,
                featureIndex: lookup.featureIndex,
                diverted: diverted ?? current.diverted,
                inverted: inverted ?? current.inverted
            )
        }
    }

    /// Push a new DPI to the device, then refresh telemetry. UI calls this
    /// when the slider commits a value. `recordPreference` remembers the value
    /// for reconnect restore; per-app profiles pass false so they don't overwrite it.
    func applyDPI(_ value: Int, recordPreference: Bool = true) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeDPI(value, to: device)
            if recordPreference, value > 0 {
                self.store.update(for: device) { $0.preferredDPI = value }
            }
            await self.pollTelemetry()
        }
    }

    /// Toggle SmartShift on/off (keeps the current threshold).
    /// `recordPreference: false` is for per-app profiles, which must not overwrite
    /// the saved preference that reconnect restore reads.
    func setSmartShiftEnabled(_ enabled: Bool, threshold: UInt8? = nil, recordPreference: Bool = true) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            // A nil threshold means "keep what the mouse is using" — fall back to the
            // stored threshold, and inside writeSmartShift to the device's own value.
            let wanted = threshold ?? self.store.settings(for: device).smartShiftThreshold
            await Self.writeSmartShift(enabled: enabled, threshold: wanted, on: device)
            if recordPreference {
                self.store.update(for: device) { settings in
                    settings.smartShiftEnabled = enabled
                    if let wanted { settings.smartShiftThreshold = wanted }
                }
            }
            await self.pollTelemetry()
        }
    }

    /// Switch wheel ratchet/freespin without touching invert.
    func setWheelRatchet(_ ratchet: Bool, recordPreference: Bool = true) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeWheelRatchet(ratchet, on: device)
            if recordPreference {
                self.store.update(for: device) { $0.wheelRatchet = ratchet }
            }
            await self.pollTelemetry()
        }
    }

    /// Toggle invert on the wheel.
    func setWheelInverted(_ inverted: Bool, recordPreference: Bool = true) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeWheelInverted(inverted, on: device)
            if recordPreference {
                self.store.update(for: device) { $0.wheelInverted = inverted }
            }
            await self.pollTelemetry()
        }
    }

    /// Apply pointer-speed multiplier (0x2205) — clamps 0.4–2.0.
    func setPointerSpeed(_ multiplier: Double, recordPreference: Bool = true) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writePointerSpeed(multiplier, on: device)
            if recordPreference {
                self.store.update(for: device) { $0.pointerSpeedMultiplier = multiplier }
            }
            await self.pollTelemetry()
        }
    }

    // MARK: - Report rate (0x8060)

    /// Polling-rate info for the primary device; nil when unsupported or not read yet.
    @Published private(set) var reportRate: ReportRateInfo?

    func refreshReportRate() {
        Task { [weak self] in
            guard let self, let device = self.primaryDevice else { return }
            self.reportRate = await Self.readReportRate(device)
        }
    }

    func setReportRate(hz: Int) {
        Task { [weak self] in
            guard let self, let device = self.primaryDevice else { return }
            await Self.writeReportRate(hz: hz, to: device)
            self.reportRate = await Self.readReportRate(device)
        }
    }

    private static func readReportRate(_ device: LogitechDevice) async -> ReportRateInfo? {
        guard let transport = try? HIDPPTransport(matching: device) else { return nil }
        defer { transport.close() }
        guard let lookup = try? await RootFeature.getFeature(on: transport, featureID: ReportRateFeature.id),
              lookup.isPresent,
              let status = try? await ReportRateFeature.getStatus(on: transport, featureIndex: lookup.featureIndex)
        else { return nil }
        return ReportRateInfo(currentHz: status.currentHz, supportedHz: status.supportedHz)
    }

    private static func writeReportRate(hz: Int, to device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        guard let lookup = try? await RootFeature.getFeature(on: transport, featureID: ReportRateFeature.id),
              lookup.isPresent,
              let status = try? await ReportRateFeature.getStatus(on: transport, featureIndex: lookup.featureIndex),
              let ms = ReportRateFeature.intervalMs(forHertz: hz, supported: status.supportedMs)
        else { return }
        _ = try? await ReportRateFeature.setInterval(on: transport, featureIndex: lookup.featureIndex, ms: ms)
    }

    /// Switch host (0x1814) — moves the device to a different paired host.
    func switchHost(to index: UInt8) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeHostSwitch(to: index, on: device)
            // After switch the device drops from this host — re-enumerate.
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self.refresh()
        }
    }

    /// Set the device's nickname (0x0007). Truncated to 14 ASCII chars.
    func setNickname(_ name: String) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            let written = await Self.writeNickname(name, on: device)
            self.deviceNickname = written
            self.store.update(for: device) { $0.nickname = written }
        }
    }

    /// Toggle keyboard backlight (0x1982). Mode: 0=off, 1=auto, 2=manual.
    func setBacklight(enabled: Bool, mode: UInt8, level: UInt8) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeBacklight(enabled: enabled, mode: mode, level: level, on: device)
            await self.pollTelemetry()
        }
    }

    /// Toggle Fn-lock (0x40A3) for the active host (0xFF = current).
    func setFnLock(_ on: Bool) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeFnLock(on: on, host: 0xFF, on: device)
            await self.pollTelemetry()
        }
    }

    /// Switch onboard-profile mode (0x8100). 1 = onboard, 2 = host-driven.
    func setOnboardMode(_ mode: UInt8) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeOnboardMode(mode: mode, on: device)
            await self.pollTelemetry()
        }
    }

    /// Switch the active onboard profile slot (1...profileCount).
    func setOnboardActiveProfile(_ slot: UInt8) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeOnboardActiveProfile(slot: slot, on: device)
            await self.pollTelemetry()
        }
    }

    /// Toggle ThumbWheel diversion (0x2150). When diverted the firmware stops
    /// emitting native horizontal scroll and sends HID++ notifications instead
    /// (we don't bind those yet — diversion alone silences a side-wheel that
    /// was double-firing or sending unwanted scroll on macOS).
    func setThumbWheelDiverted(_ diverted: Bool) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeThumbWheel(diverted: diverted, inverted: nil, on: device)
            self.store.update(for: device) { $0.thumbWheelDiverted = diverted }
            await self.pollTelemetry()
        }
    }

    /// Invert ThumbWheel scroll direction (0x2150).
    func setThumbWheelInverted(_ inverted: Bool, recordPreference: Bool = true) {
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            await Self.writeThumbWheel(diverted: nil, inverted: inverted, on: device)
            if recordPreference {
                self.store.update(for: device) { $0.thumbWheelInverted = inverted }
            }
            await self.pollTelemetry()
        }
    }

    // MARK: - Button remap (HID++ 0x1B04 + CGEvent dispatch)

    /// In-memory engine. Allocated on first remap apply, torn down on disconnect.
    @Published private(set) var remapBindings: [UInt16: RemapAction] = [:]
    private var remapEngine: RemapEngine?
    private var remapTransport: HIDPPTransport?

    /// Swipe actions per gesture-capable CID (UI + persistence mirror).
    @Published private(set) var gestureActions: [UInt16: [GestureDirection: RemapAction]] = [:]

    func gestureAction(for cid: UInt16, _ direction: GestureDirection) -> RemapAction {
        gestureActions[cid]?[direction] ?? .none
    }

    /// Set or clear one swipe direction of a gesture button.
    func setGesture(cid: UInt16, direction: GestureDirection, action: RemapAction) {
        if action == .none {
            gestureActions[cid]?.removeValue(forKey: direction)
            if gestureActions[cid]?.isEmpty == true { gestureActions.removeValue(forKey: cid) }
        } else {
            gestureActions[cid, default: [:]][direction] = action
        }
        Task { [weak self] in
            guard let self, let device = self.primaryDevice else { return }
            let list = self.gestureActions.flatMap { cid, dirs in
                dirs.map { GestureBinding(cid: cid, direction: $0.key, action: $0.value) }
            }
            self.store.update(for: device) { $0.gestureBindings = list.isEmpty ? nil : list }
            await self.reconcileRemapEngine(for: device)
        }
    }

    /// Look up the current action for a CID (UI helper).
    func remapAction(for cid: UInt16) -> RemapAction? {
        remapBindings[cid]
    }

    /// Set or clear a remap binding. Persists immediately, reconciles firmware
    /// divert flags, and starts the dispatch engine if there's now a non-`.none`
    /// binding.
    func setRemap(cid: UInt16, action: RemapAction) {
        // Update in-memory state first so UI is immediately responsive.
        if action == .none {
            remapBindings.removeValue(forKey: cid)
        } else {
            remapBindings[cid] = action
        }
        Task { [weak self] in
            guard let self else { return }
            guard let device = self.primaryDevice else { return }
            // Persist to disk.
            let bindings = self.remapBindings.map { RemapBinding(cid: $0.key, action: $0.value) }
            self.store.update(for: device) { $0.remapBindings = bindings.isEmpty ? nil : bindings }
            // Reconcile with firmware + engine.
            await self.reconcileRemapEngine(for: device)
        }
    }

    /// Stand up (or refresh) the RemapEngine for a device. Idempotent — safe
    /// to call multiple times. Pulls the persisted bindings from store.
    private func reconcileRemapEngine(for device: LogitechDevice) async {
        let bindings = store.settings(for: device).remapBindings ?? []
        let gestureBindings = store.settings(for: device).gestureBindings ?? []
        let nonEmpty = bindings.contains { $0.action != .none } || !gestureBindings.isEmpty

        // Tear down if there are no active bindings — unless identify mode is using the
        // transport; stopIdentify() reconciles again once it is done.
        guard nonEmpty else {
            if identifyToken != nil { return }
            if let engine = remapEngine {
                if let t = remapTransport,
                   let lookup = try? await RootFeature.getFeature(on: t, featureID: ReprogControlsV4Feature.id),
                   lookup.isPresent {
                    await engine.teardown(featureIndex: lookup.featureIndex)
                }
                remapEngine = nil
                remapTransport?.close()
                remapTransport = nil
            } else if let t = remapTransport {
                // Opened by identify mode with no engine behind it.
                t.close()
                remapTransport = nil
            }
            return
        }

        // Open a transport (or reuse existing one).
        if remapTransport == nil {
            remapTransport = try? HIDPPTransport(matching: device)
        }
        guard let transport = remapTransport else { return }

        let lookup = try? await RootFeature.getFeature(on: transport, featureID: ReprogControlsV4Feature.id)
        guard let lookup, lookup.isPresent else { return }

        if remapEngine == nil {
            remapEngine = RemapEngine(transport: transport)
        }
        remapEngine?.paused = identifyToken != nil
        // The device may have gone away while it was being asked.
        guard remapTransport === transport else { return }
        await remapEngine?.apply(bindings: bindings, gestures: gestureBindings, featureIndex: lookup.featureIndex)
        // apply() un-diverts controls without a binding; identify mode needs them all diverted.
        if identifyToken != nil {
            await setAllDiverted(true, on: transport, featureIndex: lookup.featureIndex)
        }
    }

    /// Divert (or release) every reprogrammable control on `transport`.
    private func setAllDiverted(_ diverted: Bool, on transport: HIDPPTransport, featureIndex: UInt8) async {
        let controls = (try? await ReprogControlsV4Feature.snapshot(on: transport)) ?? []
        for control in controls where control.isDivertable {
            _ = try? await ReprogControlsV4Feature.setReporting(
                on: transport,
                featureIndex: featureIndex,
                reporting: .init(cid: control.cid, diverted: diverted, rawXYDiverted: control.supportsRawXY ? false : nil)
            )
        }
    }

    // MARK: - Identify mode ("press a button to find it")

    /// Controls currently held down on the mouse, while identify mode is on.
    @Published private(set) var pressedCIDs: Set<UInt16> = []
    private var identifyWanted = false
    private var identifyToken: UInt64?
    private var identifyFeatureIndex: UInt8?

    /// Divert every reprogrammable control so presses reach Optune, and publish them in
    /// `pressedCIDs`. Remap actions are paused until `stopIdentify()`.
    func startIdentify() {
        identifyWanted = true
        OptuneLog.write(.info, "identify", "started")
        Task { [weak self] in
            guard let self, self.identifyToken == nil, let device = self.primaryDevice else { return }
            if self.remapTransport == nil { self.remapTransport = try? HIDPPTransport(matching: device) }
            guard let transport = self.remapTransport,
                  let lookup = try? await RootFeature.getFeature(on: transport, featureID: ReprogControlsV4Feature.id),
                  lookup.isPresent else { return }
            self.identifyFeatureIndex = lookup.featureIndex
            self.remapEngine?.paused = true
            self.identifyToken = transport.addEventSubscriber { [weak self] response in
                guard let event = ReprogControlsV4Feature.decodeButtonEvent(response, featureIndex: lookup.featureIndex)
                else { return }
                Task { @MainActor in self?.pressedCIDs = event.pressedCIDs }
            }
            await self.setAllDiverted(true, on: transport, featureIndex: lookup.featureIndex)
            // The pane may have closed while we were setting up.
            if !self.identifyWanted { self.stopIdentify() }
        }
    }

    /// Hand the controls back: un-divert everything, resume remaps, and re-apply saved bindings.
    func stopIdentify() {
        identifyWanted = false
        OptuneLog.write(.info, "identify", "stopped")
        Task { [weak self] in
            guard let self, let token = self.identifyToken else { return }
            self.identifyToken = nil
            self.pressedCIDs = []
            if let transport = self.remapTransport, let index = self.identifyFeatureIndex {
                transport.removeEventSubscriber(token)
                await self.setAllDiverted(false, on: transport, featureIndex: index)
            }
            self.remapEngine?.paused = false
            if let device = self.primaryDevice { await self.reconcileRemapEngine(for: device) }
        }
    }

    /// Mice and keyboards Optune can talk to, best known first. Models without a registry entry count too.
    var recognizedDevices: [LogitechDevice] {
        DeviceRegistry.configurable(in: devices)
    }

    var recognizedCount: Int {
        recognizedDevices.count
    }

    var primaryDevice: LogitechDevice? {
        recognizedDevices.first
    }

    var primaryDescriptor: DeviceDescriptor? {
        primaryDevice.map(DeviceRegistry.resolved(for:))
    }

    // MARK: - Telemetry

    private func pollTelemetry() async {
        guard let device = primaryDevice else {
            telemetry = DeviceTelemetry()
            return
        }
        isPolling = true
        defer { isPolling = false }

        // One transport per poll keeps things simple — we close it on every cycle.
        // If transport open fails (TCC denied, device gone) all four telemetry
        // slots get marked .unavailable with the same reason.
        do {
            let transport = try HIDPPTransport(matching: device)
            defer { transport.close() }

            async let battery = Self.readBattery(transport)
            async let dpi = Self.readDPI(transport)
            async let smart = Self.readSmartShift(transport)
            async let buttons = Self.readButtons(transport)
            async let firmware = Self.readFirmware(transport)
            async let hosts = Self.readHosts(transport)
            async let wheel = Self.readWheel(transport)
            async let pointerSpeed = Self.readPointerSpeed(transport)
            async let nickname = Self.readNickname(transport)
            async let backlight = Self.readBacklight(transport)
            async let fnLock = Self.readFnLock(transport)
            async let onboard = Self.readOnboard(transport)
            async let thumb = Self.readThumbWheel(transport)

            let (b, d, s, btn, fw, hs, wh, ps, nick, bl, fnl, ob, tw) = await (
                battery, dpi, smart, buttons, firmware, hosts, wheel, pointerSpeed, nickname,
                backlight, fnLock, onboard, thumb
            )

            let snapshot = DeviceTelemetry(
                battery: b,
                dpi: d,
                smartShift: s,
                buttons: btn,
                firmware: fw,
                hosts: hs,
                wheel: wh,
                pointerSpeed: ps,
                wirelessLink: .unknown,
                backlight: bl,
                fnLock: fnl,
                onboard: ob,
                thumbWheel: tw,
                lastUpdated: Date()
            )
            telemetry = snapshot
            if !nick.isEmpty { deviceNickname = nick }

            // Persist battery sample + fire low-battery notification.
            if case .ok(let percent, let charging, _) = b {
                store.recordBattery(percent: Int(percent), charging: charging, for: device)
                let key = connectionKey(for: device)
                let label = displayLabel(for: device)
                OptuneNotifications.shared.notifyLowBattery(
                    deviceKey: key,
                    deviceLabel: label,
                    percent: Int(percent),
                    threshold: store.lowBatteryThreshold(for: device),
                    enabled: store.app.lowBatteryNotificationsEnabled
                )
                OptuneNotifications.shared.notifyFullyCharged(
                    deviceKey: key,
                    deviceLabel: label,
                    percent: Int(percent),
                    charging: charging,
                    enabled: store.app.chargedNotificationsEnabled
                )
                // Connection up event — battery readout means the device is talking.
                OptuneNotifications.shared.notifyConnectionChange(
                    deviceKey: key,
                    deviceLabel: label,
                    connected: true,
                    enabled: store.app.connectionNotificationsEnabled
                )
                // Host-switch event.
                if case .ok(let currentHost, let hostList) = hs {
                    let hostName = hostList.first(where: { $0.index == currentHost })?.name
                        ?? "Host \(currentHost + 1)"
                    OptuneNotifications.shared.notifyHostSwitch(
                        deviceKey: key,
                        deviceLabel: label,
                        hostIndex: currentHost,
                        hostName: hostName,
                        enabled: store.app.hostSwitchNotificationsEnabled
                    )
                }
            }
        } catch HIDPPError.deviceNotFound {
            telemetry = DeviceTelemetry(
                battery: .unavailable("Device not in registry"),
                dpi: .unavailable("Device not in registry"),
                smartShift: .unavailable("Device not in registry"),
                buttons: .unavailable("Device not in registry"),
                firmware: .unavailable("Device not in registry"),
                hosts: .unavailable("Device not in registry"),
                wheel: .unavailable("Device not in registry"),
                pointerSpeed: .unavailable("Device not in registry"),
                wirelessLink: .unavailable("Device not in registry"),
                backlight: .unavailable("Device not in registry"),
                fnLock: .unavailable("Device not in registry"),
                onboard: .unavailable("Device not in registry"),
                thumbWheel: .unavailable("Device not in registry"),
                lastUpdated: Date()
            )
        } catch HIDPPError.openFailed(let r) {
            let msg = "Open failed (IOReturn=\(String(format: "0x%08X", r))) — grant Input Monitoring"
            telemetry = DeviceTelemetry(
                battery: .unavailable(msg),
                dpi: .unavailable(msg),
                smartShift: .unavailable(msg),
                buttons: .unavailable(msg),
                firmware: .unavailable(msg),
                hosts: .unavailable(msg),
                wheel: .unavailable(msg),
                pointerSpeed: .unavailable(msg),
                wirelessLink: .unavailable(msg),
                backlight: .unavailable(msg),
                fnLock: .unavailable(msg),
                onboard: .unavailable(msg),
                thumbWheel: .unavailable(msg),
                lastUpdated: Date()
            )
        } catch {
            let msg = "\(error)"
            telemetry = DeviceTelemetry(
                battery: .unavailable(msg),
                dpi: .unavailable(msg),
                smartShift: .unavailable(msg),
                buttons: .unavailable(msg),
                firmware: .unavailable(msg),
                hosts: .unavailable(msg),
                wheel: .unavailable(msg),
                pointerSpeed: .unavailable(msg),
                wirelessLink: .unavailable(msg),
                backlight: .unavailable(msg),
                fnLock: .unavailable(msg),
                onboard: .unavailable(msg),
                thumbWheel: .unavailable(msg),
                lastUpdated: Date()
            )
        }
    }

    // MARK: - Per-feature readers

    private static func readBattery(_ transport: HIDPPTransport) async -> DeviceTelemetry.Battery {
        do {
            guard let status = try await BatteryReader.read(on: transport) else {
                return .unavailable("No battery feature (0x1004, 0x1000)")
            }
            let charging = [
                .charging, .chargingNearlyFull, .chargingComplete, .slowRecharge
            ].contains(status.chargingState)
            return .ok(percent: status.percent, charging: charging, externalPower: status.externalPower)
        } catch HIDPPError.timeout {
            return .unavailable("No reply — grant Input Monitoring to optune")
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readDPI(_ transport: HIDPPTransport) async -> DeviceTelemetry.DPI {
        do {
            let snap = try await AdjustableDPIFeature.snapshot(on: transport)
            return .ok(
                current: snap.currentDPI,
                min: snap.range.min,
                max: snap.range.max,
                step: snap.range.step,
                defaultDPI: snap.defaultDPI
            )
        } catch HIDPPError.invalidResponse {
            return .unavailable("0x2201 not exposed")
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readSmartShift(_ transport: HIDPPTransport) async -> DeviceTelemetry.SmartShift {
        do {
            guard let status = try await SmartShiftFeature.snapshot(on: transport) else {
                return .unavailable("SmartShift (0x2111, 0x2110) not exposed")
            }
            return .ok(
                enabled: status.smartShiftEnabled,
                threshold: status.autoDisengage == 0xFF ? status.defaultThreshold : status.autoDisengage,
                defaultThreshold: status.defaultThreshold
            )
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readButtons(_ transport: HIDPPTransport) async -> DeviceTelemetry.Buttons {
        do {
            let controls = try await ReprogControlsV4Feature.snapshot(on: transport)
            guard !controls.isEmpty else { return .unavailable("0x1B04 not exposed") }
            let serial = controls.map { c in
                DeviceTelemetry.SerializableControl(
                    index: c.index,
                    cid: c.cid,
                    name: c.friendlyName,
                    isReprogrammable: c.isReprogrammable,
                    isMouseButton: c.isMouseButton,
                    position: c.position
                )
            }
            return .ok(controls: serial)
        } catch {
            return .unavailable("\(error)")
        }
    }

    // MARK: - Writers

    private static func writeDPI(_ value: Int, to device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: AdjustableDPIFeature.id)
            guard lookup.isPresent else { return }
            let range = try? await AdjustableDPIFeature.getDPIList(on: transport, featureIndex: lookup.featureIndex)
            let clamped = AdjustableDPIFeature.clamp(value, reported: range, device: device)
            _ = try await AdjustableDPIFeature.setDPI(
                on: transport,
                featureIndex: lookup.featureIndex,
                dpi: clamped
            )
        } catch { OptuneLog.write(.warning, "write", "writeDPI failed: \(error)") }
    }

    private static func writeSmartShift(enabled: Bool, threshold: UInt8?, on device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            guard let endpoint = try await SmartShiftFeature.locate(on: transport) else { return }
            let effective: UInt8
            if let threshold {
                effective = threshold
            } else {
                // Keep the threshold the mouse is using; 0xFF means SmartShift is off,
                // in which case fall back to the firmware default. Never reset to 25.
                let status = try await SmartShiftFeature.getStatus(on: transport, endpoint: endpoint)
                effective = (1...50).contains(status.autoDisengage) ? status.autoDisengage : status.defaultThreshold
            }
            try await SmartShiftFeature.setStatus(
                on: transport,
                endpoint: endpoint,
                enabled: enabled,
                threshold: effective
            )
        } catch { OptuneLog.write(.warning, "write", "writeSmartShift failed: \(error)") }
    }

    // MARK: - v0.4 readers

    private static func readFirmware(_ transport: HIDPPTransport) async -> DeviceTelemetry.Firmware {
        do {
            let entities = try await FirmwareInfoFeature.snapshot(on: transport)
            guard !entities.isEmpty else { return .unavailable("0x0003 not exposed") }
            let mapped = entities.map {
                DeviceTelemetry.Firmware.Entity(
                    index: $0.index,
                    kind: $0.type.label,
                    prefix: $0.prefix,
                    number: String(format: "%02X", $0.major),
                    revision: String(format: "%02X", $0.minor),
                    build: $0.build
                )
            }
            return .ok(entities: mapped, serial: nil)
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readHosts(_ transport: HIDPPTransport) async -> DeviceTelemetry.Host {
        do {
            let hosts = try await HostsInfoFeature.snapshot(on: transport)
            guard !hosts.isEmpty else { return .unavailable("0x1815 not exposed") }
            let current = UInt8(hosts.first(where: \.isCurrent)?.index ?? hosts[0].index)
            let mapped = hosts.map {
                DeviceTelemetry.Host.HostInfo(
                    index: UInt8($0.index),
                    isPaired: $0.isPaired,
                    isCurrent: $0.isCurrent,
                    name: $0.name.isEmpty ? "Host \($0.index + 1)" : $0.name
                )
            }
            return .ok(currentHost: current, hosts: mapped)
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readWheel(_ transport: HIDPPTransport) async -> DeviceTelemetry.Wheel {
        do {
            guard let status = try await HiResWheelFeature.snapshot(on: transport) else {
                return .unavailable("0x2121 not exposed")
            }
            return .ok(
                invert: status.mode.contains(.inverted),
                ratchet: status.isRatchet,
                multiplier: UInt8(clamping: status.multiplier)
            )
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readPointerSpeed(_ transport: HIDPPTransport) async -> DeviceTelemetry.PointerSpeed {
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: PointerSpeedFeature.id)
            guard lookup.isPresent else { return .unavailable("0x2205 not exposed") }
            let multiplier = try await PointerSpeedFeature.getSpeed(on: transport, featureIndex: lookup.featureIndex)
            // We don't store discrete level here — UI surfaces the multiplier directly.
            return .ok(level: 0, multiplier: multiplier)
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readNickname(_ transport: HIDPPTransport) async -> String {
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: DeviceFriendlyNameFeature.id)
            guard lookup.isPresent else { return "" }
            return try await DeviceFriendlyNameFeature.getName(on: transport, featureIndex: lookup.featureIndex)
        } catch {
            return ""
        }
    }

    private static func readBacklight(_ transport: HIDPPTransport) async -> DeviceTelemetry.Backlight {
        do {
            guard let s = try await Backlight2Feature.snapshot(on: transport) else {
                return .unavailable("0x1982 not exposed")
            }
            return .ok(enabled: s.enabled, mode: s.mode.rawValue, level: s.level, maxLevel: s.maxLevel)
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readFnLock(_ transport: HIDPPTransport) async -> DeviceTelemetry.FnLock {
        do {
            guard let s = try await FnInversionFeature.snapshot(on: transport, host: 0xFF) else {
                return .unavailable("0x40A3 not exposed")
            }
            return .ok(host: s.host, fnLockOn: s.fnLockOn, isInvertible: s.isInvertible)
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readOnboard(_ transport: HIDPPTransport) async -> DeviceTelemetry.Onboard {
        do {
            guard let s = try await OnboardProfilesFeature.snapshot(on: transport) else {
                return .unavailable("0x8100 not exposed")
            }
            let count = s.description?.profileCount ?? 0
            return .ok(mode: s.mode.rawValue, activeProfile: s.activeProfile, profileCount: count)
        } catch {
            return .unavailable("\(error)")
        }
    }

    private static func readThumbWheel(_ transport: HIDPPTransport) async -> DeviceTelemetry.ThumbWheel {
        do {
            guard let status = try await ThumbWheelFeature.snapshot(on: transport) else {
                return .unavailable("0x2150 not exposed")
            }
            return .ok(diverted: status.diverted, inverted: status.inverted)
        } catch {
            return .unavailable("\(error)")
        }
    }

    // MARK: - v0.4 writers

    private static func writeWheelRatchet(_ ratchet: Bool, on device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            try await HiResWheelFeature.setRatchet(on: transport, engaged: ratchet)
        } catch { OptuneLog.write(.warning, "write", "writeWheelRatchet failed: \(error)") }
    }

    private static func writeWheelInverted(_ inverted: Bool, on device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: HiResWheelFeature.id)
            guard lookup.isPresent else { return }
            // Read current mode, flip the inverted bit, write back.
            let current = try await HiResWheelFeature.getMode(
                on: transport,
                featureIndex: lookup.featureIndex
            )
            var next = current
            if inverted {
                next.insert(.inverted)
            } else {
                next.remove(.inverted)
            }
            _ = try await HiResWheelFeature.setMode(
                on: transport,
                featureIndex: lookup.featureIndex,
                mode: next
            )
        } catch { OptuneLog.write(.warning, "write", "writeWheelInverted failed: \(error)") }
    }

    private static func writePointerSpeed(_ multiplier: Double, on device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: PointerSpeedFeature.id)
            guard lookup.isPresent else { return }
            _ = try await PointerSpeedFeature.setSpeed(
                on: transport,
                featureIndex: lookup.featureIndex,
                multiplier: multiplier
            )
        } catch { OptuneLog.write(.warning, "write", "writePointerSpeed failed: \(error)") }
    }

    private static func writeHostSwitch(to index: UInt8, on device: LogitechDevice) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: ChangeHostFeature.id)
            guard lookup.isPresent else { return }
            _ = try await ChangeHostFeature.setHost(
                on: transport,
                featureIndex: lookup.featureIndex,
                host: index
            )
        } catch { OptuneLog.write(.warning, "write", "writeHostSwitch failed: \(error)") }
    }

    private static func writeNickname(_ name: String, on device: LogitechDevice) async -> String {
        guard let transport = try? HIDPPTransport(matching: device) else { return name }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: DeviceFriendlyNameFeature.id)
            guard lookup.isPresent else { return name }
            return try await DeviceFriendlyNameFeature.setName(
                on: transport,
                featureIndex: lookup.featureIndex,
                name: name
            )
        } catch {
            return name
        }
    }

    private static func writeBacklight(
        enabled: Bool,
        mode: UInt8,
        level: UInt8,
        on device: LogitechDevice
    ) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: Backlight2Feature.id)
            guard lookup.isPresent else { return }
            let m = Backlight2Feature.Mode(rawValue: mode) ?? .auto
            try await Backlight2Feature.setStatus(
                on: transport,
                featureIndex: lookup.featureIndex,
                enabled: enabled,
                mode: m,
                level: level
            )
        } catch { OptuneLog.write(.warning, "write", "writeBacklight failed: \(error)") }
    }

    private static func writeFnLock(
        on: Bool,
        host: UInt8,
        on device: LogitechDevice
    ) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: FnInversionFeature.id)
            guard lookup.isPresent else { return }
            try await FnInversionFeature.setStatus(
                on: transport,
                featureIndex: lookup.featureIndex,
                host: host,
                fnLockOn: on
            )
        } catch { OptuneLog.write(.warning, "write", "writeFnLock failed: \(error)") }
    }

    private static func writeOnboardMode(
        mode: UInt8,
        on device: LogitechDevice
    ) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: OnboardProfilesFeature.id)
            guard lookup.isPresent else { return }
            let m = OnboardProfilesFeature.Mode(rawValue: mode) ?? .host
            try await OnboardProfilesFeature.setMode(
                on: transport,
                featureIndex: lookup.featureIndex,
                mode: m
            )
        } catch { OptuneLog.write(.warning, "write", "writeOnboardMode failed: \(error)") }
    }

    private static func writeOnboardActiveProfile(
        slot: UInt8,
        on device: LogitechDevice
    ) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: OnboardProfilesFeature.id)
            guard lookup.isPresent else { return }
            try await OnboardProfilesFeature.setActiveProfile(
                on: transport,
                featureIndex: lookup.featureIndex,
                profile: slot
            )
        } catch { OptuneLog.write(.warning, "write", "writeOnboardActiveProfile failed: \(error)") }
    }

    /// Read current ThumbWheel state, optionally override `diverted` and/or `inverted`,
    /// then write back. Both nil-args fall through to the current firmware value so a
    /// single-axis caller doesn't accidentally clobber the other axis.
    private static func writeThumbWheel(
        diverted: Bool?,
        inverted: Bool?,
        on device: LogitechDevice
    ) async {
        guard let transport = try? HIDPPTransport(matching: device) else { return }
        defer { transport.close() }
        do {
            let lookup = try await RootFeature.getFeature(on: transport, featureID: ThumbWheelFeature.id)
            guard lookup.isPresent else { return }
            let current = try await ThumbWheelFeature.getStatus(
                on: transport,
                featureIndex: lookup.featureIndex
            )
            _ = try await ThumbWheelFeature.setStatus(
                on: transport,
                featureIndex: lookup.featureIndex,
                diverted: diverted ?? current.diverted,
                inverted: inverted ?? current.inverted
            )
        } catch { OptuneLog.write(.warning, "write", "writeThumbWheel failed: \(error)") }
    }
}

// MARK: - Unavailable-reason helpers (used by DeviceModel.permissionMissing)

extension DeviceTelemetry.Battery {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.DPI {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.SmartShift {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.Buttons {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.Backlight {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.FnLock {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.Onboard {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

extension DeviceTelemetry.ThumbWheel {
    var unavailableReason: String? {
        if case .unavailable(let why) = self { return why } else { return nil }
    }
}

/// Polling-rate state shown in the Pointer pane.
struct ReportRateInfo: Equatable {
    var currentHz: Int
    var supportedHz: [Int]
}
