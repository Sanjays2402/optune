import XCTest
@testable import OptuneCore

/// The bytes that go to and come from a device, checked against the layouts the Linux kernel driver,
/// libratbag and logiops use.
final class HIDPPFrameTests: XCTestCase {
    func test_reply() {
        guard case .reply(let key, let r)? = HIDPPFrame.decode([0x11, 0xFF, 0x08, 0x13, 1, 2]) else { return XCTFail("no reply") }
        XCTAssertEqual(key, HIDPPRequestKey(featureIndex: 0x08, functionAndSWID: 0x13))
        XCTAssertEqual(r.params, [1, 2])
    }

    /// Feature 8, function 1, software ID 3 failed with code 2.
    func test_errorsBelongToTheRequestThatFailed() {
        for marker: UInt8 in [0xFF, 0x8F] {
            XCTAssertEqual(HIDPPFrame.decode([0x11, 0xFF, marker, 0x08, 0x13, 0x02, 0]),
                           .failure(HIDPPRequestKey(featureIndex: 0x08, functionAndSWID: 0x13), code: 2))
        }
        XCTAssertNil(HIDPPFrame.decode([0x11, 0xFF, 0xFF, 0x08, 0x13]), "cut off")
    }

    func test_eventsHaveNoSoftwareID() {
        guard case .event(let e)? = HIDPPFrame.decode([0x11, 0xFF, 0x09, 0x10, 0, 5]) else { return XCTFail("no event") }
        XCTAssertEqual(e.function, 1)
        XCTAssertNil(HIDPPFrame.decode([0x02, 0xFF, 0x09, 0x10]), "an ordinary mouse report")
        XCTAssertNil(HIDPPFrame.decode([]))
    }
}

final class ReprogControlsWireTests: XCTestCase {
    typealias Feature = ReprogControlsV4Feature

    func test_divertPayload() {
        XCTAssertEqual(Feature.payload(.init(cid: 0x00C3, diverted: true)), [0x00, 0xC3, 0x03, 0, 0])
        XCTAssertEqual(Feature.payload(.init(cid: 0x00C3, diverted: false)), [0x00, 0xC3, 0x02, 0, 0])
        XCTAssertEqual(Feature.payload(.init(cid: 0x00C3, diverted: true, rawXYDiverted: true)), [0x00, 0xC3, 0x33, 0, 0])
        XCTAssertEqual(Feature.payload(.init(cid: 0x00C3, diverted: false, rawXYDiverted: false)), [0x00, 0xC3, 0x22, 0, 0])
    }

    func test_onlyEventsOfThisFeatureAreButtons() {
        func event(feature: UInt8, function: UInt8, _ params: [UInt8]) -> HIDPPResponse {
            HIDPPResponse(reportID: 0x11, deviceIndex: 0xFF, featureIndex: feature, function: function, swID: 0, params: params, raw: [])
        }
        XCTAssertEqual(Feature.decodeButtonEvent(event(feature: 9, function: 0, [0, 0xC3, 0, 0x53, 0, 0]), featureIndex: 9)?.pressedCIDs, [0xC3, 0x53])
        XCTAssertNil(Feature.decodeButtonEvent(event(feature: 6, function: 0, [0, 0xC3]), featureIndex: 9))
        XCTAssertNil(Feature.decodeRawXYEvent(event(feature: 6, function: 1, [0, 1, 0, 1]), featureIndex: 9))
        let move = Feature.decodeRawXYEvent(event(feature: 9, function: 1, [0xFF, 0xFE, 0, 3]), featureIndex: 9)
        XCTAssertEqual(move?.dx, -2)
        XCTAssertEqual(move?.dy, 3)
    }
}

final class SmartShiftWireTests: XCTestCase {
    func test_eachVersionHasItsOwnFunctions() {
        let basic = SmartShiftFeature.Endpoint(featureIndex: 5, isEnhanced: false)
        let enhanced = SmartShiftFeature.Endpoint(featureIndex: 5, isEnhanced: true)
        XCTAssertEqual([basic.readFunction, basic.writeFunction], [0, 1])
        XCTAssertEqual([enhanced.readFunction, enhanced.writeFunction], [1, 2])
    }

    func test_defaultComesFromTheRightPlace() throws {
        let basic = try SmartShiftFeature.parse(state: [2, 12, 16], capabilities: nil)
        XCTAssertEqual(basic.defaultThreshold, 16)
        XCTAssertTrue(basic.smartShiftEnabled)
        let enhanced = try SmartShiftFeature.parse(state: [2, 0xFF, 50], capabilities: [1, 10, 50, 100])
        XCTAssertEqual(enhanced.defaultThreshold, 10, "not the torque")
        XCTAssertFalse(enhanced.smartShiftEnabled)
        XCTAssertThrowsError(try SmartShiftFeature.parse(state: [2], capabilities: nil))
    }

    func test_torqueIsNeverWritten() {
        XCTAssertEqual(SmartShiftFeature.payload(mode: .ratchet, autoDisengage: 30), [2, 30, 0])
    }
}

final class OtherFeatureWireTests: XCTestCase {
    func test_wheelModeBits() {
        XCTAssertEqual(HiResWheelFeature.Mode.inverted.rawValue, 0x04)
        XCTAssertEqual(HiResWheelFeature.Mode.hiRes.rawValue, 0x02)
        XCTAssertEqual(HiResWheelFeature.Mode.diverted.rawValue, 0x01)
    }

    func test_hosts() throws {
        XCTAssertEqual(try HostsInfoFeature.parseOverview([0x17, 0, 3, 1]), .init(count: 3, current: 1, hasNames: true))
        XCTAssertTrue(try HostsInfoFeature.parseHost([0, 1, 3, 0, 9, 24]).isPaired)
        XCTAssertEqual(try HostsInfoFeature.parseHost([0, 1, 3, 0, 9, 24]).nameLength, 9)
        XCTAssertFalse(try HostsInfoFeature.parseHost([2, 0, 0, 0, 0, 24]).isPaired)
        XCTAssertEqual(HostsInfoFeature.parseName(Array("Büro-Mac".utf8) + [0, 0xFF]), "Büro-Mac")
    }

    func test_backlightKeepsWhatItDoesNotChange() throws {
        let current: [UInt8] = [1, 0x0D, 0x3D, 0, 0, 4, 6, 0, 24, 0, 60, 0]
        let status = try Backlight2Feature.parse(current, levels: 8)
        XCTAssertEqual(status.mode, .auto)
        XCTAssertEqual(status.level, 4)
        XCTAssertEqual(status.maxLevel, 7)
        XCTAssertEqual(try Backlight2Feature.payload(current: current, enabled: true, mode: .manual, level: 5),
                       [1, 0x1D, 0xFF, 5, 6, 0, 24, 0, 60, 0])
    }

    func test_olderBatteryFeature() throws {
        let status = try BatteryLevelStatusFeature.parse(params: [50, 20, 0])
        XCTAssertEqual(status.percent, 50)
        XCTAssertFalse(status.externalPower)
        XCTAssertTrue(try BatteryLevelStatusFeature.parse(params: [0, 0, 1]).externalPower)
        XCTAssertEqual(try BatteryLevelStatusFeature.parse(params: [0, 0, 99]).chargingState, .unknown)
        XCTAssertEqual(try UnifiedBatteryFeature.parse(params: [0, 4, 0, 0]).percent, 50, "only a coarse level")
    }
}

/// Mice nobody has put into devices.json yet.
final class UnknownModelTests: XCTestCase {
    private func device(_ pid: Int, _ name: String, page: Int = 1, usage: Int = 2) -> LogitechDevice {
        LogitechDevice(productID: pid, productName: name, manufacturer: "Logitech", usagePage: page, usage: usage)
    }

    func test_aNewMouseIsConfigurable() {
        let new = device(0xB0FF, "MX Master 9")
        XCTAssertEqual(DeviceRegistry.configurable(in: [new]).map(\.productID), [0xB0FF])
        XCTAssertEqual(DeviceRegistry.resolved(for: new).modelName, "MX Master 9")
    }

    func test_knownModelsComeFirstAndReceiversNever() {
        let all = [device(0xC548, "USB Receiver"), device(0xB0FF, "MX Master 9"), device(0xB0FE, "Keys", usage: 6),
                   device(0xB034, "MX Master 3S"), device(0x0A8F, "Headset", page: 0x0C, usage: 1)]
        XCTAssertEqual(DeviceRegistry.configurable(in: all).map(\.productID), [0xB034, 0xB0FF, 0xB0FE])
    }

    func test_severalInterfacesAreOneDevice() {
        let all = [device(0xC094, "Mouse"), device(0xC094, "Mouse", page: 0xFF00, usage: 1), device(0xC094, "Mouse", usage: 6)]
        let found = DeviceRegistry.configurable(in: all)
        XCTAssertEqual(found.count, 1)
        XCTAssertTrue(found[0].speaksHIDPP)
    }

    func test_theSensorDecidesTheDPI() {
        let new = device(0xB0FF, "MX Master 9")
        let range = AdjustableDPIFeature.DPIRange(min: 100, max: 30_000, step: 50, presets: [])
        XCTAssertEqual(AdjustableDPIFeature.clamp(20_000, reported: range, device: new), 20_000)
        XCTAssertEqual(AdjustableDPIFeature.clamp(20_000, reported: nil, device: new), 8000)
        let list = AdjustableDPIFeature.DPIRange(min: 400, max: 1600, step: nil, presets: [400, 800, 1600])
        XCTAssertEqual(AdjustableDPIFeature.clamp(900, reported: list, device: new), 800)
    }
}
