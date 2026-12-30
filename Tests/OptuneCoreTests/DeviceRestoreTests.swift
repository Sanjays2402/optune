import XCTest
@testable import OptuneCore

final class DeviceRestoreTests: XCTestCase {
    func test_nothingSavedMeansNoWrites() {
        XCTAssertTrue(DevicePreferences().isEmpty)
        XCTAssertTrue(DeviceRestore.plan(saved: DevicePreferences(), current: DeviceSnapshot()).isEmpty)
    }

    func test_matchingSettingsAreNotRewritten() {
        let saved = DevicePreferences(
            dpi: 1600,
            smartShiftEnabled: true,
            smartShiftThreshold: 25,
            pointerSpeedMultiplier: 1.1,
            wheelInverted: true,
            wheelRatchet: false,
            thumbWheelDiverted: true,
            thumbWheelInverted: false
        )
        // 1.1 quantises to 282/256 = 1.1015625, which is what the mouse reads back.
        let current = DeviceSnapshot(
            dpi: 1600,
            smartShiftEnabled: true,
            smartShiftThreshold: 25,
            pointerSpeedMultiplier: 282.0 / 256.0,
            wheelInverted: true,
            wheelRatchet: false,
            thumbWheelDiverted: true,
            thumbWheelInverted: false
        )
        XCTAssertFalse(saved.isEmpty)
        XCTAssertTrue(DeviceRestore.plan(saved: saved, current: current).isEmpty)
    }

    func test_everythingDifferentProducesEveryWriteInOrder() {
        let saved = DevicePreferences(
            dpi: 3200,
            smartShiftEnabled: false,
            smartShiftThreshold: 40,
            pointerSpeedMultiplier: 1.5,
            wheelInverted: true,
            wheelRatchet: true,
            thumbWheelDiverted: true,
            thumbWheelInverted: true
        )
        let current = DeviceSnapshot(
            dpi: 800,
            smartShiftEnabled: true,
            smartShiftThreshold: 25,
            pointerSpeedMultiplier: 1.0,
            wheelInverted: false,
            wheelRatchet: false,
            thumbWheelDiverted: false,
            thumbWheelInverted: false
        )
        XCTAssertEqual(DeviceRestore.plan(saved: saved, current: current), [
            .dpi(3200),
            .smartShift(enabled: false, threshold: 40),
            .pointerSpeed(1.5),
            .wheelRatchet(true),
            .wheelInverted(true),
            .thumbWheel(diverted: true, inverted: true),
        ])
    }

    func test_unreadableCurrentValuesAreRestored() {
        let saved = DevicePreferences(dpi: 1200, wheelRatchet: true, thumbWheelInverted: true)
        let plan = DeviceRestore.plan(saved: saved, current: DeviceSnapshot())
        XCTAssertEqual(plan, [
            .dpi(1200),
            .wheelRatchet(true),
            .thumbWheel(diverted: nil, inverted: true),
        ])
    }

    func test_smartShiftDisabledIgnoresThreshold() {
        let saved = DevicePreferences(smartShiftEnabled: false, smartShiftThreshold: 40)
        let current = DeviceSnapshot(smartShiftEnabled: false, smartShiftThreshold: 25)
        XCTAssertTrue(DeviceRestore.plan(saved: saved, current: current).isEmpty)
    }

    func test_smartShiftEnabledRestoresThresholdChange() {
        let saved = DevicePreferences(smartShiftEnabled: true, smartShiftThreshold: 40)
        let current = DeviceSnapshot(smartShiftEnabled: true, smartShiftThreshold: 25)
        XCTAssertEqual(DeviceRestore.plan(saved: saved, current: current), [
            .smartShift(enabled: true, threshold: 40),
        ])
    }

    func test_pointerSpeedComparesAtFixedPointResolution() {
        let saved = DevicePreferences(pointerSpeedMultiplier: 1.1)
        XCTAssertEqual(
            DeviceRestore.plan(saved: saved, current: DeviceSnapshot(pointerSpeedMultiplier: 1.0)),
            [.pointerSpeed(1.1)]
        )
        XCTAssertTrue(
            DeviceRestore.plan(saved: saved, current: DeviceSnapshot(pointerSpeedMultiplier: 282.0 / 256.0)).isEmpty
        )
    }

    func test_nonFiniteSavedPointerSpeedIsIgnored() {
        let saved = DevicePreferences(pointerSpeedMultiplier: .nan)
        XCTAssertTrue(DeviceRestore.plan(saved: saved, current: DeviceSnapshot(pointerSpeedMultiplier: 1.0)).isEmpty)
    }

    func test_thumbWheelOnlyReportsChangedAxis() {
        let saved = DevicePreferences(thumbWheelDiverted: true, thumbWheelInverted: true)
        let current = DeviceSnapshot(thumbWheelDiverted: false, thumbWheelInverted: true)
        XCTAssertEqual(DeviceRestore.plan(saved: saved, current: current), [
            .thumbWheel(diverted: true, inverted: nil),
        ])
    }

    func test_pointerSpeedFixedPointClampsAndRounds() {
        XCTAssertEqual(PointerSpeedFeature.fixedPoint(.nan), 256)
        XCTAssertEqual(PointerSpeedFeature.fixedPoint(.infinity), 256)
        XCTAssertEqual(PointerSpeedFeature.fixedPoint(0.1), 102)   // clamped to 0.4
        XCTAssertEqual(PointerSpeedFeature.fixedPoint(9.0), 512)   // clamped to 2.0
        XCTAssertEqual(PointerSpeedFeature.fixedPoint(1.1), 282)
    }
}
