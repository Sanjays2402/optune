import XCTest
@testable import OptuneCore

final class SwipeDistanceTests: XCTestCase {
    private func result(_ distance: GestureRecognizer.SwipeDistance, dx: Int) -> GestureRecognizer.Result? {
        var recognizer = GestureRecognizer(threshold: distance.threshold)
        recognizer.begin()
        recognizer.move(dx: dx, dy: 0)
        return recognizer.end()
    }

    func test_distanceDecidesBetweenTapAndSwipe() {
        XCTAssertEqual(result(.short, dx: 30), .swipe(.right))
        XCTAssertEqual(result(.normal, dx: 30), .tap)
        XCTAssertEqual(result(.normal, dx: -60), .swipe(.left))
        XCTAssertEqual(result(.long, dx: 60), .tap)
    }
}

final class BatteryCSVTests: XCTestCase {
    func test_oldestFirstWithHeader() {
        let csv = BatteryCSV.make([
            BatterySample(timestamp: Date(timeIntervalSince1970: 3600), percent: 70, charging: false),
            BatterySample(timestamp: Date(timeIntervalSince1970: 0), percent: 80, charging: true),
        ])
        XCTAssertEqual(csv, "time,percent,charging\n1970-01-01T00:00:00Z,80,yes\n1970-01-01T01:00:00Z,70,no\n")
    }

    func test_emptyHistoryIsJustTheHeader() {
        XCTAssertEqual(BatteryCSV.make([]), "time,percent,charging\n")
    }
}

final class ChargeAlertTests: XCTestCase {
    func test_saysSoOnceAfterFillingUp() {
        var alert = ChargeAlert()
        XCTAssertFalse(alert.update(percent: 80, charging: true))
        XCTAssertTrue(alert.update(percent: 100, charging: true))
        XCTAssertFalse(alert.update(percent: 100, charging: true))
    }

    func test_quietWhenAlreadyFullOrUnplugged() {
        var alert = ChargeAlert()
        XCTAssertFalse(alert.update(percent: 100, charging: true))
        XCTAssertFalse(alert.update(percent: 60, charging: true))
        XCTAssertFalse(alert.update(percent: 70, charging: false))
        XCTAssertFalse(alert.update(percent: 100, charging: true))
    }
}
