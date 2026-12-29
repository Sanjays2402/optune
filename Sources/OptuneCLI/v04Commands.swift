import ArgumentParser
import Foundation
import OptuneCore

// MARK: - fw

struct FirmwareCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "fw",
        abstract: "Read firmware/bootloader/hardware version (HID++ feature 0x0003)."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex, e.g. 0xB034).")
    var pid: String?

    @Flag(name: .shortAndLong, help: "Output JSON.")
    var json: Bool = false

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let entities = try await FirmwareInfoFeature.snapshot(on: transport)
        guard !entities.isEmpty else { throw CLIError.featureMissing("FirmwareInfo (0x0003)") }

        if json {
            try CLISupport.writeJSON([
                "device": device.displayName,
                "productId": String(format: "0x%04X", device.productID),
                "entities": entities.map { e in
                    [
                        "index": e.index,
                        "type": e.type.label,
                        "version": e.versionString
                    ] as [String: Any]
                }
            ])
            return
        }

        print("\(device.displayName) — \(entities.count) firmware entities")
        for e in entities {
            print(String(format: "  [%d] %-10s %@", e.index, (e.type.label as NSString).utf8String!, e.versionString))
        }
    }
}

// MARK: - name

struct NameCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "name",
        abstract: "Read or set the device's friendly name (HID++ feature 0x0007)."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex, e.g. 0xB034).")
    var pid: String?

    @Argument(help: "New name to write. Omit to read current.")
    var newName: String?

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let lookup = try await RootFeature.getFeature(on: transport, featureID: DeviceFriendlyNameFeature.id)
        guard lookup.isPresent else { throw CLIError.featureMissing("DeviceFriendlyName (0x0007)") }

        if let newName {
            let applied = try await DeviceFriendlyNameFeature.setName(
                on: transport,
                featureIndex: lookup.featureIndex,
                name: newName
            )
            print("\(device.displayName) — renamed to \"\(applied)\"")
        } else {
            let name = try await DeviceFriendlyNameFeature.getName(
                on: transport,
                featureIndex: lookup.featureIndex
            )
            print("\(device.displayName) — \"\(name)\"")
        }
    }
}

// MARK: - host

struct HostCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "host",
        abstract: "List paired hosts or switch the device to a different host (HID++ 0x1815/0x1814).",
        subcommands: [HostList.self, HostSwitch.self],
        defaultSubcommand: HostList.self
    )
}

struct HostList: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List paired hosts and show which is active."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Flag(name: .shortAndLong, help: "Output JSON.")
    var json: Bool = false

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let hosts = try await HostsInfoFeature.snapshot(on: transport)
        if hosts.isEmpty { throw CLIError.featureMissing("HostsInfo (0x1815)") }

        if json {
            try CLISupport.writeJSON([
                "device": device.displayName,
                "hosts": hosts.map { h in
                    [
                        "index": h.index,
                        "current": h.isCurrent,
                        "paired": h.isPaired,
                        "name": h.name
                    ] as [String: Any]
                }
            ])
            return
        }

        print("\(device.displayName) — \(hosts.count) host slot(s)")
        for h in hosts {
            let marker = h.isCurrent ? "●" : "○"
            let state = h.isPaired ? "paired" : "empty"
            let display = h.name.isEmpty ? "<no name>" : h.name
            print("  \(marker) [\(h.index)] \(display)  \(state)")
        }
    }
}

struct HostSwitch: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "switch",
        abstract: "Switch the device to a paired host slot."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Argument(help: "Host slot to activate (0, 1, 2).")
    var slot: Int

    func validate() throws {
        guard (0...2).contains(slot) else {
            throw ValidationError("Host slot must be 0, 1, or 2 (got \(slot)).")
        }
    }

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let lookup = try await RootFeature.getFeature(on: transport, featureID: ChangeHostFeature.id)
        guard lookup.isPresent else { throw CLIError.featureMissing("ChangeHost (0x1814)") }

        _ = try await ChangeHostFeature.setHost(
            on: transport,
            featureIndex: lookup.featureIndex,
            host: UInt8(slot)
        )
        print("\(device.displayName) — switched to host slot \(slot). Device will reconnect on the new host.")
    }
}

// MARK: - profile

struct ProfileCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "profile",
        abstract: "Inspect onboard profile state (HID++ feature 0x8100, read-only)."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Flag(name: .shortAndLong, help: "Output JSON.")
    var json: Bool = false

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        guard let status = try await OnboardProfilesFeature.snapshot(on: transport) else {
            throw CLIError.featureMissing("OnboardProfiles (0x8100)")
        }

        if json {
            var payload: [String: Any] = [
                "device": device.displayName,
                "mode": status.mode.label,
                "activeProfile": status.activeProfile
            ]
            if let d = status.description {
                payload["description"] = [
                    "profileCount": d.profileCount,
                    "buttonCount": d.buttonCount,
                    "sectorCount": d.sectorCount,
                    "sectorSize": d.sectorSize
                ] as [String: Any]
            }
            try CLISupport.writeJSON(payload)
            return
        }

        print("\(device.displayName) — \(status.mode.label) mode, active profile #\(status.activeProfile)")
        if let d = status.description {
            print(String(format: "  profiles: %d (OOB %d)  buttons: %d  flash: %d × %dB",
                         d.profileCount, d.profileCountOOB, d.buttonCount, d.sectorCount, d.sectorSize))
        }
    }
}

// MARK: - wheel

struct WheelCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "wheel",
        abstract: "Read or toggle the scroll-wheel mode (HID++ feature 0x2121)."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Flag(help: "Engage ratchet (clicky) mode.")
    var ratchet: Bool = false

    @Flag(help: "Engage freespin (smooth) mode.")
    var freespin: Bool = false

    @Flag(help: "Toggle inversion.")
    var invert: Bool = false

    @Flag(name: .shortAndLong, help: "Output JSON.")
    var json: Bool = false

    func validate() throws {
        if ratchet && freespin {
            throw ValidationError("Pass only one of --ratchet and --freespin.")
        }
    }

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let lookup = try await RootFeature.getFeature(on: transport, featureID: HiResWheelFeature.id)
        guard lookup.isPresent else { throw CLIError.featureMissing("HiResWheel (0x2121)") }

        if ratchet || freespin {
            guard try await HiResWheelFeature.setRatchet(on: transport, engaged: ratchet) else {
                throw CLIError.featureMissing("SmartShift (0x2111 or 0x2110)")
            }
        }
        if invert {
            var mode = try await HiResWheelFeature.getMode(on: transport, featureIndex: lookup.featureIndex)
            if mode.contains(.inverted) {
                mode.remove(.inverted)
            } else {
                mode.insert(.inverted)
            }
            _ = try await HiResWheelFeature.setMode(on: transport, featureIndex: lookup.featureIndex, mode: mode)
        }

        guard let status = try await HiResWheelFeature.snapshot(on: transport) else { return }

        if json {
            try CLISupport.writeJSON([
                "device": device.displayName,
                "multiplier": status.multiplier,
                "isRatchet": status.isRatchet,
                "inverted": status.mode.contains(.inverted),
                "hiRes": status.mode.contains(.hiRes),
                "capabilities": [
                    "invertible": status.capabilities.contains(.invertible),
                    "hasRatchet": status.capabilities.contains(.hasRatchet)
                ]
            ])
            return
        }

        let modeLabel = status.isRatchet ? "ratchet" : "freespin"
        let invLabel = status.mode.contains(.inverted) ? ", inverted" : ""
        print("\(device.displayName) — wheel \(modeLabel), multiplier ×\(status.multiplier)\(invLabel)")
    }
}

// MARK: - speed

struct SpeedCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "speed",
        abstract: "Read or set the pointer-speed multiplier (HID++ feature 0x2205)."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Argument(help: "New speed multiplier (0.4 – 2.0). Omit to read current.")
    var multiplier: Double?

    func validate() throws {
        if let multiplier, !multiplier.isFinite {
            throw ValidationError("Speed multiplier must be a finite number (got \(multiplier)).")
        }
    }

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let lookup = try await RootFeature.getFeature(on: transport, featureID: PointerSpeedFeature.id)
        guard lookup.isPresent else { throw CLIError.featureMissing("PointerSpeed (0x2205)") }

        if let multiplier {
            let applied = try await PointerSpeedFeature.setSpeed(
                on: transport,
                featureIndex: lookup.featureIndex,
                multiplier: multiplier
            )
            print(String(format: "%@ — pointer speed ×%.2f", device.displayName, applied))
        } else {
            let current = try await PointerSpeedFeature.getSpeed(
                on: transport,
                featureIndex: lookup.featureIndex
            )
            print(String(format: "%@ — pointer speed ×%.2f", device.displayName, current))
        }
    }
}

// MARK: - status

struct StatusCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Battery, DPI and SmartShift of every connected device at once."
    )

    @Flag(name: .shortAndLong, help: "Output JSON.")
    var json: Bool = false

    func run() async throws {
        let devices = DeviceRegistry.configurable(in: HIDEnumerator.logitechDevices())
        if devices.isEmpty { throw CLIError.noMatchingDevice }

        var rows: [[String: Any]] = []
        for device in devices {
            var row: [String: Any] = [
                "device": device.displayName,
                "productId": String(format: "0x%04X", device.productID)
            ]
            var parts: [String] = []
            if let transport = try? HIDPPTransport(matching: device) {
                defer { transport.close() }
                if let battery = (try? await BatteryReader.read(on: transport)) ?? nil {
                    row["batteryPercent"] = battery.percent
                    row["chargingState"] = "\(battery.chargingState)"
                    parts.append("battery \(battery.percent)% (\(battery.chargingState))")
                }
                if let dpi = try? await AdjustableDPIFeature.snapshot(on: transport) {
                    row["dpi"] = dpi.currentDPI
                    parts.append("\(dpi.currentDPI) dpi")
                }
                if let shift = (try? await SmartShiftFeature.snapshot(on: transport)) ?? nil {
                    row["smartShift"] = shift.smartShiftEnabled
                    parts.append("SmartShift \(shift.smartShiftEnabled ? "on" : "off")")
                }
            }
            rows.append(row)
            if !json {
                print("\(device.displayName): \(parts.isEmpty ? "did not answer" : parts.joined(separator: ", "))")
            }
        }
        if json { try CLISupport.writeJSON(rows) }
    }
}

// MARK: - monitor

struct MonitorCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "monitor",
        abstract: "Continuously poll battery + DPI + SmartShift and stream changes to stdout."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Option(help: "Poll interval in seconds (default 10).")
    var interval: Double = 10

    @Option(help: "Stop after N samples. 0 means run forever.")
    var samples: Int = 0

    func validate() throws {
        guard interval.isFinite, interval > 0, interval <= 3600 else {
            throw ValidationError("--interval must be between 0 and 3600 seconds (got \(interval)).")
        }
        guard samples >= 0 else {
            throw ValidationError("--samples must be 0 (forever) or positive (got \(samples)).")
        }
    }

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withInternetDateTime]

        var taken = 0
        while samples == 0 || taken < samples {
            taken += 1
            var line: [String: Any] = [
                "timestamp": dateFormatter.string(from: Date()),
                "device": device.displayName
            ]

            if let bat = try? await batterySnapshot(on: transport) {
                line["battery"] = bat
            }
            if let dpi = try? await AdjustableDPIFeature.snapshot(on: transport) {
                line["dpi"] = dpi.currentDPI
            }
            if let ss = (try? await SmartShiftFeature.snapshot(on: transport)) ?? nil {
                line["smartShift"] = ss.smartShiftEnabled
                line["smartShiftSensitivity"] = ss.autoDisengage
            }

            if let data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]),
               let s = String(data: data, encoding: .utf8) {
                print(s)
                fflush(stdout)
            }

            if samples != 0 && taken >= samples { break }
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }

    private func batterySnapshot(on transport: HIDPPTransport) async throws -> [String: Any] {
        let lookup = try await RootFeature.getFeature(on: transport, featureID: UnifiedBatteryFeature.id)
        guard lookup.isPresent else { return [:] }
        let s = try await UnifiedBatteryFeature.getStatus(on: transport, featureIndex: lookup.featureIndex)
        return [
            "percent": s.percent,
            "chargingState": "\(s.chargingState)",
            "externalPower": s.externalPower
        ]
    }
}

// MARK: - export

struct ExportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: "Dump every readable HID++ feature for a device into a single JSON snapshot."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        var snapshot: [String: Any] = [
            "device": device.displayName,
            "productId": String(format: "0x%04X", device.productID),
            "transport": device.transport ?? "unknown",
            "exportedAt": ISO8601DateFormatter().string(from: Date())
        ]

        if let lookup = try? await RootFeature.getFeature(on: transport, featureID: UnifiedBatteryFeature.id),
           lookup.isPresent,
           let status = try? await UnifiedBatteryFeature.getStatus(on: transport, featureIndex: lookup.featureIndex) {
            snapshot["battery"] = [
                "percent": status.percent,
                "chargingState": "\(status.chargingState)",
                "externalPower": status.externalPower
            ] as [String: Any]
        }

        if let dpi = try? await AdjustableDPIFeature.snapshot(on: transport) {
            // Optional values boxed as Any make JSONSerialization throw when
            // they are nil, so only include keys the device actually reported.
            var dpiSnapshot: [String: Any] = [
                "current": dpi.currentDPI,
                "min": dpi.range.min,
                "max": dpi.range.max,
                "presets": dpi.range.presets
            ]
            if let defaultDPI = dpi.defaultDPI { dpiSnapshot["default"] = defaultDPI }
            if let step = dpi.range.step { dpiSnapshot["step"] = step }
            snapshot["dpi"] = dpiSnapshot
        }

        if let ss = (try? await SmartShiftFeature.snapshot(on: transport)) ?? nil {
            snapshot["smartShift"] = [
                "enabled": ss.smartShiftEnabled,
                "autoDisengage": ss.autoDisengage,
                "defaultThreshold": ss.defaultThreshold
            ] as [String: Any]
        }

        if let buttons = try? await ReprogControlsV4Feature.snapshot(on: transport), !buttons.isEmpty {
            snapshot["buttons"] = buttons.map { ctrl in
                [
                    "index": ctrl.index,
                    "cid": String(format: "0x%04X", ctrl.cid),
                    "task": String(format: "0x%04X", ctrl.taskID),
                    "position": ctrl.position,
                    "isReprogrammable": ctrl.isReprogrammable
                ] as [String: Any]
            }
        }

        let entities = (try? await FirmwareInfoFeature.snapshot(on: transport)) ?? []
        if !entities.isEmpty {
            snapshot["firmware"] = entities.map { e in
                [
                    "type": e.type.label,
                    "version": e.versionString
                ] as [String: Any]
            }
        }

        if let info = try? await DeviceNameFeature.snapshot(on: transport) {
            snapshot["model"] = info.name
            snapshot["deviceType"] = info.type.label
        }

        let hosts = (try? await HostsInfoFeature.snapshot(on: transport)) ?? []
        if !hosts.isEmpty {
            snapshot["hosts"] = hosts.map { h in
                [
                    "index": h.index,
                    "current": h.isCurrent,
                    "name": h.name
                ] as [String: Any]
            }
        }

        if let onboard = (try? await OnboardProfilesFeature.snapshot(on: transport)) ?? nil {
            var onboardSnapshot: [String: Any] = [
                "mode": onboard.mode.label,
                "active": onboard.activeProfile
            ]
            if let description = onboard.description {
                onboardSnapshot["profiles"] = description.profileCount
            }
            snapshot["onboard"] = onboardSnapshot
        }

        if let wheel = (try? await HiResWheelFeature.snapshot(on: transport)) ?? nil {
            snapshot["wheel"] = [
                "isRatchet": wheel.isRatchet,
                "multiplier": wheel.multiplier,
                "inverted": wheel.mode.contains(.inverted)
            ] as [String: Any]
        }

        if let lookup = try? await RootFeature.getFeature(on: transport, featureID: PointerSpeedFeature.id),
           lookup.isPresent,
           let speed = try? await PointerSpeedFeature.getSpeed(on: transport, featureIndex: lookup.featureIndex) {
            snapshot["pointerSpeed"] = speed
        }

        try CLISupport.writeJSON(snapshot)
    }
}

// MARK: - thumbwheel

struct ThumbWheelCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "thumbwheel",
        abstract: "Read or toggle the side thumb wheel (HID++ feature 0x2150)."
    )

    @Option(name: .shortAndLong, help: "Specific PID to query (hex).")
    var pid: String?

    @Flag(help: "Divert thumb-wheel scroll events to HID++ (silences native horizontal scroll).")
    var divert: Bool = false

    @Flag(help: "Restore native firmware horizontal scroll (un-divert).")
    var native: Bool = false

    @Flag(help: "Toggle scroll-direction inversion.")
    var invert: Bool = false

    @Flag(name: .shortAndLong, help: "Output JSON.")
    var json: Bool = false

    func validate() throws {
        if divert && native {
            throw ValidationError("Pass only one of --divert and --native.")
        }
    }

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let lookup = try await RootFeature.getFeature(on: transport, featureID: ThumbWheelFeature.id)
        guard lookup.isPresent else { throw CLIError.featureMissing("ThumbWheel (0x2150)") }

        var current = try await ThumbWheelFeature.getStatus(on: transport, featureIndex: lookup.featureIndex)

        if divert || native || invert {
            let nextDiverted: Bool
            if divert { nextDiverted = true }
            else if native { nextDiverted = false }
            else { nextDiverted = current.diverted }
            let nextInverted = invert ? !current.inverted : current.inverted
            current = try await ThumbWheelFeature.setStatus(
                on: transport,
                featureIndex: lookup.featureIndex,
                diverted: nextDiverted,
                inverted: nextInverted
            )
        }

        if json {
            try CLISupport.writeJSON([
                "device": device.displayName,
                "diverted": current.diverted,
                "inverted": current.inverted
            ] as [String: Any])
        } else {
            print("\(device.displayName) — thumb wheel diverted: \(current.diverted ? "yes" : "no"), inverted: \(current.inverted ? "yes" : "no")")
        }
    }
}


// MARK: - rate

struct ReportRateCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rate",
        abstract: "Read or set the polling (report) rate, e.g. `optune rate 1000`."
    )

    @Argument(help: "Polling rate in Hz to set (e.g. 125, 250, 500, 1000). Omit to read.")
    var hertz: Int?

    @Option(name: .shortAndLong, help: "Specific PID to query (hex, e.g. 0xB034).")
    var pid: String?

    @Flag(name: .shortAndLong, help: "Output JSON instead of human-readable.")
    var json: Bool = false

    func validate() throws {
        if let hertz, hertz <= 0 {
            throw ValidationError("Polling rate must be positive (got \(hertz) Hz).")
        }
    }

    func run() async throws {
        let device = try CLISupport.resolveDevice(pid: pid)
        let transport = try CLISupport.openTransport(for: device)
        defer { transport.close() }

        let lookup = try await RootFeature.getFeature(on: transport, featureID: ReportRateFeature.id)
        guard lookup.isPresent else {
            throw CLIError.featureMissing("Report Rate (0x8060)")
        }
        var status = try await ReportRateFeature.getStatus(on: transport, featureIndex: lookup.featureIndex)

        if let hertz {
            guard let ms = ReportRateFeature.intervalMs(forHertz: hertz, supported: status.supportedMs) else {
                throw CLIError.featureMissing("any supported polling rate")
            }
            try await ReportRateFeature.setInterval(on: transport, featureIndex: lookup.featureIndex, ms: ms)
            status = try await ReportRateFeature.getStatus(on: transport, featureIndex: lookup.featureIndex)
        }

        if json {
            try CLISupport.writeJSON([
                "device": device.displayName,
                "currentHz": status.currentHz,
                "supportedHz": status.supportedHz
            ])
            return
        }
        print("\(device.displayName) — \(status.currentHz) Hz (supported: \(status.supportedHz.map(String.init).joined(separator: ", ")))")
    }
}
