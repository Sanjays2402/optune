import Foundation

/// HID++ 2.0 Feature `0x1814` — ChangeHost.
/// Switch the device to a paired host (slot 0/1/2). Multi-host MX Master 3S
/// supports three slots; the LED ring under the device shows the active one.
public enum ChangeHostFeature {
    public static let id: UInt16 = 0x1814

    public struct HostInfo: Sendable, Equatable {
        public let count: Int
        public let active: Int
    }

    public static func getHostInfo(
        on transport: HIDPPTransport,
        featureIndex: UInt8
    ) async throws -> HostInfo {
        // function 0x0 → [count][active]
        let resp = try await transport.sendLong(featureIndex: featureIndex, function: 0x0)
        guard resp.params.count >= 2 else { throw HIDPPError.invalidResponse }
        return HostInfo(count: Int(resp.params[0]), active: Int(resp.params[1]))
    }

    /// Switch to host slot `index`. Device disconnects immediately and reconnects
    /// on the new host.
    @discardableResult
    public static func setHost(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        host: UInt8
    ) async throws -> Bool {
        // function 0x1 — setHost(hostIdx). The device leaves at once, so no answer is the usual answer.
        do {
            return !(try await transport.sendLong(featureIndex: featureIndex, function: 0x1, params: [host])).isError
        } catch HIDPPError.timeout {
            return true
        }
    }
}

/// HID++ 2.0 Feature `0x1815` — HostsInfo: the computers a device is paired with.
///
/// - function 0 → `[capabilities, –, host count, current host]`; capability bit 0: names can be read
/// - function 1 (host) → `[host, status, bus, pages, name length, longest name]`; status 0 is an empty slot
/// - function 3 (host, offset) → `[host, offset, 14 bytes of the name]`
public enum HostsInfoFeature {
    public static let id: UInt16 = 0x1815

    public struct Overview: Sendable, Equatable {
        public let count: Int
        public let current: Int
        public let hasNames: Bool
    }

    public struct Host: Sendable, Equatable {
        public let index: Int
        public let isCurrent: Bool
        public let isPaired: Bool
        public let name: String
    }

    static func parseOverview(_ p: [UInt8]) throws -> Overview {
        guard p.count >= 4 else { throw HIDPPError.invalidResponse }
        return Overview(count: Int(p[2]), current: Int(p[3]), hasNames: p[0] & 0x01 != 0)
    }

    static func parseHost(_ p: [UInt8]) throws -> (isPaired: Bool, nameLength: Int) {
        guard p.count >= 5 else { throw HIDPPError.invalidResponse }
        return (p[1] != 0, Int(p[4]))
    }

    static func parseName(_ bytes: [UInt8]) -> String {
        String(decoding: bytes.prefix { $0 != 0 && $0 != 0xFF }, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    }

    public static func getOverview(on transport: HIDPPTransport, featureIndex: UInt8) async throws -> Overview {
        try parseOverview(try await transport.sendLong(featureIndex: featureIndex, function: 0x0).params)
    }

    public static func getHost(
        on transport: HIDPPTransport,
        featureIndex: UInt8,
        index: Int,
        overview: Overview
    ) async throws -> Host {
        let info = try await transport.sendLong(featureIndex: featureIndex, function: 0x1, params: [UInt8(index)])
        let (isPaired, nameLength) = try parseHost(info.params)
        var name: [UInt8] = []
        while overview.hasNames, name.count < nameLength {
            // A name that cannot be read is no reason to leave out the host.
            guard let part = try? await transport.sendLong(
                featureIndex: featureIndex, function: 0x3, params: [UInt8(index), UInt8(name.count)]
            ).params.dropFirst(2).prefix(min(14, nameLength - name.count)), !part.isEmpty else { break }
            name += part
        }
        return Host(index: index, isCurrent: index == overview.current, isPaired: isPaired, name: parseName(name))
    }

    public static func snapshot(on transport: HIDPPTransport) async throws -> [Host] {
        let lookup = try await RootFeature.getFeature(on: transport, featureID: id)
        guard lookup.isPresent else { return [] }
        let overview = try await getOverview(on: transport, featureIndex: lookup.featureIndex)
        var hosts: [Host] = []
        for i in 0..<min(overview.count, 8) {
            if let host = try? await getHost(
                on: transport, featureIndex: lookup.featureIndex, index: i, overview: overview
            ) { hosts.append(host) }
        }
        return hosts
    }
}
