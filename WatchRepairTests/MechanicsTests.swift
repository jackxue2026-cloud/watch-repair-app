import XCTest
@testable import WatchRepair

final class ScrewMechanicsTests: XCTestCase {
    func testScrewNeedsBreakawayBeforeTurning() {
        var s = ScrewMechanics(tuning: .caseBack)
        // 小幅转动：只憋劲，不松动，不升高
        let events = s.apply(delta: 0.5, leverage: 1)
        XCTAssertFalse(s.isBroken)
        XCTAssertEqual(s.liftMM, 0, accuracy: 1e-9)
        XCTAssertTrue(events.allSatisfy { if case .strainGrain = $0 { return true } else { return false } })
    }

    func testBreakawayHappensOnceWithCrack() {
        var s = ScrewMechanics(tuning: .caseBack)
        var all: [ScrewMechanics.Event] = []
        for _ in 0..<100 { all += s.apply(delta: 0.05, leverage: 1) }
        XCTAssertTrue(s.isBroken)
        XCTAssertEqual(all.filter { $0 == .breakaway }.count, 1)
    }

    func testBiggerCircleBreaksFaster() {
        func angleToBreak(radius: Double) -> Double {
            var s = ScrewMechanics(tuning: .caseBack)
            var a = 0.0
            while !s.isBroken { s.apply(delta: 0.01, leverage: ScrewMechanics.leverage(radiusPoints: radius)); a += 0.01 }
            return a
        }
        XCTAssertLessThan(angleToBreak(radius: 120), angleToBreak(radius: 30))
    }

    func testScrewRisesAndReleasesAfterTurns() {
        var s = ScrewMechanics(tuning: .caseBack)
        var all: [ScrewMechanics.Event] = []
        var guardN = 0
        while !s.isReleased, guardN < 10_000 { all += s.apply(delta: 0.05, leverage: 1); guardN += 1 }
        XCTAssertTrue(s.isReleased)
        XCTAssertEqual(s.liftMM, ScrewMechanics.Tuning.caseBack.turnsToRelease * ScrewMechanics.Tuning.caseBack.pitchMM, accuracy: 1e-6)
        XCTAssertEqual(all.filter { $0 == .released }.count, 1)
        XCTAssertGreaterThan(all.filter { if case .threadTick = $0 { return true } else { return false } }.count, 5)
    }

    func testResistanceGetsLighterAfterBreakaway() {
        var s = ScrewMechanics(tuning: .caseBack)
        while !s.isBroken { s.apply(delta: 0.05) }
        let early = s.resistance
        for _ in 0..<150 { s.apply(delta: 0.05) }
        XCTAssertLessThan(s.resistance, early)
    }

    func testTighteningDirectionDoesNotLoosen() {
        var s = ScrewMechanics(tuning: .caseBack)
        var all: [ScrewMechanics.Event] = []
        for _ in 0..<200 { all += s.apply(delta: -0.05) }
        XCTAssertFalse(s.isBroken)
        XCTAssertEqual(s.liftMM, 0, accuracy: 1e-9)
        XCTAssertTrue(all.contains { if case .wrongWay = $0 { return true } else { return false } })
    }
}

final class PryMechanicsTests: XCTestCase {
    func testPopsOnlyAtThreshold() {
        var p = PryMechanics()
        p.setPull(p.tuning.travelPoints * 0.9)
        XCTAssertFalse(p.isPopped)
        let e = p.setPull(p.tuning.travelPoints)
        XCTAssertTrue(p.isPopped)
        XCTAssertTrue(e.contains(.popped))
    }

    func testReleaseBeforeThresholdSlipsBack() {
        var p = PryMechanics()
        p.setPull(80)
        let e = p.release()
        XCTAssertEqual(p.level, 0)
        XCTAssertFalse(p.isPopped)
        XCTAssertEqual(e.count, 1)
    }

    func testHapticGrowsWithPull() {
        var p = PryMechanics()
        p.setPull(20)
        let a = p.hapticLevel
        p.setPull(150)
        XCTAssertGreaterThan(p.hapticLevel, a)
    }
}

final class WindMechanicsTests: XCTestCase {
    func testClicksAreEvenlySpacedAndReachFull() {
        var w = WindMechanics()
        var clicks = 0
        var full = false
        for _ in 0..<5000 {
            for e in w.push(points: 2) {
                if case .click = e { clicks += 1 }
                if e == .fullyWound { full = true }
            }
            if full { break }
        }
        XCTAssertTrue(full)
        XCTAssertEqual(clicks, w.tuning.clicksToFull)
    }

    func testBackwardsSlipsWithoutWinding() {
        var w = WindMechanics()
        let e = w.push(points: -200)
        XCTAssertEqual(w.clicks, 0)
        XCTAssertTrue(e.contains(.backSlip))
    }

    func testFullStops() {
        var w = WindMechanics()
        while !w.isFull { w.push(points: 10) }
        let angle = w.crownAngle
        w.push(points: 300)
        XCTAssertEqual(w.crownAngle, angle)
    }
}

final class RepairFlowTests: XCTestCase {
    func testFlowOrder() {
        var f = RepairFlow()
        XCTAssertEqual(f.step, .unscrew)
        XCTAssertFalse(f.advanceIfDone())
        for i in f.screws.indices { f.screws[i].forceRelease() }
        XCTAssertTrue(f.advanceIfDone())
        XCTAssertEqual(f.step, .pry)
        f.pry.setPull(10_000)
        XCTAssertTrue(f.advanceIfDone())
        XCTAssertEqual(f.step, .wind)
        while !f.wind.isFull { f.wind.push(points: 50) }
        XCTAssertTrue(f.advanceIfDone())
        XCTAssertEqual(f.step, .finished)
    }

    func testSaveRoundTrip() throws {
        var f = RepairFlow()
        f.screws[1].forceRelease()
        f.screws[3].forceRelease()
        let data = try JSONEncoder().encode(f.save)
        let restored = RepairFlow(save: try JSONDecoder().decode(RepairFlow.Save.self, from: data))
        XCTAssertEqual(restored.step, .unscrew)
        XCTAssertEqual(restored.screwsOut, [1, 3])
        XCTAssertEqual(restored.remainingScrews, 2)
    }

    func testRestoreLaterStepHasAllScrewsOut() {
        let f = RepairFlow(save: .init(step: .wind, screwsOut: []))
        XCTAssertEqual(f.remainingScrews, 0)
    }
}
