import XCTest
@testable import OptuneCore

final class BatteryInsightsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func sample(_ hours: Double, _ pct: Int, charging: Bool = false) -> BatterySample {
        BatterySample(timestamp: t0.addingTimeInterval(hours * 3600), percent: pct, charging: charging)
    }

    func test_drainRateAndRemaining_linearDischarge() {
        let s = [sample(0, 100), sample(5, 95), sample(10, 90)]   // 1 %/hr
        let i = BatteryInsights.analyze(s)
        XCTAssertEqual(i.drainPerHour ?? 0, 1.0, accuracy: 0.001)
        XCTAssertEqual(i.hoursRemaining ?? 0, 90, accuracy: 0.01)
    }

    func test_noEstimate_whenRunTooShortOrFlat() {
        XCTAssertNil(BatteryInsights.analyze([sample(0, 80), sample(0.1, 79)]).drainPerHour)
        XCTAssertNil(BatteryInsights.analyze([sample(0, 80), sample(5, 80)]).drainPerHour)
        XCTAssertNil(BatteryInsights.analyze([]).drainPerHour)
    }

    func test_chargingResetsRun_andCountsSessions() {
        let s = [sample(0, 50), sample(1, 40),
                 sample(2, 45, charging: true), sample(3, 90, charging: true),
                 sample(4, 90), sample(14, 80)]
        let i = BatteryInsights.analyze(s)
        XCTAssertEqual(i.chargeSessions, 1)
        XCTAssertEqual(i.lastChargedAt, t0.addingTimeInterval(3 * 3600))
        XCTAssertEqual(i.drainPerHour ?? 0, 1.0, accuracy: 0.001)
    }

    func test_policy_collapsesDuplicatesAndPrunes() {
        var h: [BatterySample] = []
        h = BatteryHistoryPolicy.appending(sample(0, 90), to: h)
        h = BatteryHistoryPolicy.appending(sample(0.05, 90), to: h)   // <10 min, same → dropped
        h = BatteryHistoryPolicy.appending(sample(0.1, 89), to: h)
        XCTAssertEqual(h.count, 2)
        h = BatteryHistoryPolicy.appending(sample(15 * 24, 80), to: h) // 15 days later
        XCTAssertEqual(h.count, 1)
    }

    func test_formatRemaining() {
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 72), "~3 days")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 14.2), "~14 hr")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 0.5), "~30 min")
    }
}

final class GestureRecognizerTests: XCTestCase {
    func test_tapWhenTravelBelowThreshold() {
        var g = GestureRecognizer(threshold: 50)
        g.begin(); g.move(dx: 10, dy: -8)
        XCTAssertEqual(g.end(), .tap)
    }

    func test_directions() {
        func run(_ dx: Int, _ dy: Int) -> GestureRecognizer.Result? {
            var g = GestureRecognizer(threshold: 50)
            g.begin(); g.move(dx: dx / 2, dy: dy / 2); g.move(dx: dx - dx / 2, dy: dy - dy / 2)
            return g.end()
        }
        XCTAssertEqual(run(120, 10), .swipe(.right))
        XCTAssertEqual(run(-120, 10), .swipe(.left))
        XCTAssertEqual(run(5, -90), .swipe(.up))
        XCTAssertEqual(run(5, 90), .swipe(.down))
    }

    func test_endWithoutBeginIsNil_andMovesIgnored() {
        var g = GestureRecognizer()
        g.move(dx: 500, dy: 0)
        XCTAssertNil(g.end())
    }
}

final class BatteryHistoryPolicyTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func sample(_ hours: Double, _ pct: Int) -> BatterySample {
        BatterySample(timestamp: t0.addingTimeInterval(hours * 3600), percent: pct, charging: false)
    }

    func test_outOfOrderSampleIsInsertedSorted() {
        var h = [sample(10, 90), sample(20, 80)]
        h = BatteryHistoryPolicy.appending(sample(15, 85), to: h)
        XCTAssertEqual(h.map(\.percent), [90, 85, 80])
    }

    func test_clockRollbackUnchangedReadingIsNotDropped() {
        // Same percent as the last sample but from 10 hours earlier: the old
        // negative-interval check treated this as a fresh duplicate.
        let h = BatteryHistoryPolicy.appending(sample(0, 90), to: [sample(10, 90)])
        XCTAssertEqual(h.count, 2)
        XCTAssertEqual(h.first?.timestamp, t0)
    }

    func test_percentIsClamped() {
        let h = BatteryHistoryPolicy.appending(sample(0, 140), to: [])
        XCTAssertEqual(h.first?.percent, 100)
    }

    func test_sameInstantReadingReplaces() {
        let h = BatteryHistoryPolicy.appending(sample(5, 70), to: [sample(5, 90)])
        XCTAssertEqual(h.map(\.percent), [70])
    }
}

final class BatteryFormatRemainingTests: XCTestCase {
    func test_roundingBoundaries() {
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 47.6), "~2 days")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 47.4), "~47 hr")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 0.995), "~1 hr")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 0.98), "~59 min")
    }

    func test_nonFiniteAndNonPositive() {
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: .nan), "~0 min")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: .infinity), "~0 min")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: 0), "~0 min")
        XCTAssertEqual(BatteryInsights.formatRemaining(hours: -3), "~0 min")
    }
}

final class GestureRecognizerEdgeTests: XCTestCase {
    func test_nonPositiveThresholdStillAllowsTap() {
        var g = GestureRecognizer(threshold: 0)
        g.begin()
        XCTAssertEqual(g.end(), .tap)
        XCTAssertEqual(g.threshold, 1)
    }

    func test_extremeDeltasSaturateInsteadOfTrapping() {
        var g = GestureRecognizer(threshold: 50)
        g.begin()
        g.move(dx: Int.max, dy: 0)
        g.move(dx: Int.max, dy: Int.min / 2)
        XCTAssertEqual(g.end(), .swipe(.right))
    }
}
