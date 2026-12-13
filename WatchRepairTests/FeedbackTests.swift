import CoreHaptics
import XCTest
@testable import WatchRepair

/// 声音和震动同步：每个同时带声音和震动的 Cue，必须编进同一个 CHHapticPattern，
/// 且第一声和第一下震动的相对时间差不超过 10ms。
final class FeedbackTests: XCTestCase {
    private var allCues: [Cue] {
        [Cues.strainGrain(0.5), Cues.breakaway, Cues.threadTick(0.3), Cues.fullTurn(0.3), Cues.screwLifted, Cues.screwInDish,
         Cues.wrongWay(0.5), Cues.knifeIn, Cues.creak(0.5), Cues.popped, Cues.slippedBack, Cues.lidOnMat,
         Cues.windClick(0.5), Cues.backSlip, Cues.fullyWound, Cues.tick(true), Cues.lampOn, Cues.stepDone, Cues.toolPick]
    }

    func testEverySoundFileExistsInBundle() {
        let bundle = Bundle(for: BenchControllerMarker.self)
        for name in SFX.all {
            let url = bundle.url(forResource: name, withExtension: "wav") ?? Bundle.main.url(forResource: name, withExtension: "wav")
            XCTAssertNotNil(url, "缺少录音 \(name).wav")
        }
    }

    func testAudioAndHapticStartTogether() {
        for cue in allCues where !cue.sounds.isEmpty && !cue.hits.isEmpty {
            let firstSound = cue.sounds.map(\.time).min()!
            let firstHit = cue.hits.map(\.time).min()!
            XCTAssertLessThanOrEqual(abs(firstSound - firstHit) * 1000, 10, "\(cue.name) 声音和震动起点差超过 10ms")
        }
    }

    func testPatternContainsBothKinds() throws {
        // 用假的音频资源 ID，只检查事件组装
        var ids: [String: CHHapticAudioResourceID] = [:]
        for (i, n) in SFX.all.enumerated() { ids[n] = CHHapticAudioResourceID(i + 1) }
        for cue in allCues where !cue.sounds.isEmpty && !cue.hits.isEmpty {
            let events = FeedbackEngine.events(for: cue, audioIDs: ids, volume: 1, hapticScale: 1)
            XCTAssertTrue(events.contains { $0.type == .audioCustom }, cue.name)
            XCTAssertTrue(events.contains { $0.type == .hapticTransient || $0.type == .hapticContinuous }, cue.name)
            XCTAssertNoThrow(try CHHapticPattern(events: events, parameters: []), cue.name)
        }
    }

    func testHapticsOffKeepsSound() {
        var ids: [String: CHHapticAudioResourceID] = [:]
        for (i, n) in SFX.all.enumerated() { ids[n] = CHHapticAudioResourceID(i + 1) }
        let events = FeedbackEngine.events(for: Cues.breakaway, audioIDs: ids, volume: 1, hapticScale: 0)
        XCTAssertFalse(events.isEmpty)
        XCTAssertTrue(events.allSatisfy { $0.type == .audioCustom })
    }

    func testIntensitiesInRange() {
        for cue in allCues {
            for h in cue.hits {
                XCTAssert((0...1).contains(h.intensity) && (0...1).contains(h.sharpness), cue.name)
            }
            for s in cue.sounds {
                XCTAssert((0...1).contains(s.volume) && (-1...1).contains(s.pitch), cue.name)
            }
        }
    }
}

private final class BenchControllerMarker {}
