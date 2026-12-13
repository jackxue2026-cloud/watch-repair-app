import Foundation

/// 一颗螺丝的「手感模型」。纯逻辑，不碰画面和声音，方便单元测试。
///
/// 真实拧螺丝分两段：
/// 1. 起拧前：螺丝被锈和螺纹锁住，手上在「憋劲」，螺丝几乎不转（只有一点弹性形变）。
///    憋够劲就「咯」一下松动。画的圈越大（力臂越长），越快憋够劲。
/// 2. 松动后：螺丝跟着手指转，越往外越轻，每转一圈升高一个螺距，转够圈数就脱出。
///
/// 角度单位是弧度。`delta > 0` 表示朝「松开」方向拧（正牙是逆时针，反牙是顺时针）。
public struct ScrewMechanics: Equatable {
    public struct Tuning: Equatable {
        /// 起拧前需要累积的「功」（弧度 × 力臂系数）。越大越紧。
        public var breakawayWork: Double
        /// 松开需要转的圈数。
        public var turnsToRelease: Double
        /// 螺距（毫米/圈），决定螺丝升高多少。
        public var pitchMM: Double
        /// 起拧前憋劲时螺丝跟着转的比例（弹性形变），很小。
        public var preloadFollow: Double
        /// 每隔多少弧度出一次「螺纹」轻响。
        public var threadTickAngle: Double
        /// 憋劲阶段每隔多少「功」出一次细碎的摩擦声。
        public var strainGrainWork: Double

        public static let caseBack = Tuning(
            breakawayWork: 2.2, turnsToRelease: 2.5, pitchMM: 0.35,
            preloadFollow: 0.06, threadTickAngle: .pi / 3, strainGrainWork: 0.16)
        public static let movement = Tuning(
            breakawayWork: 1.2, turnsToRelease: 3.0, pitchMM: 0.25,
            preloadFollow: 0.05, threadTickAngle: .pi / 3, strainGrainWork: 0.12)
    }

    public enum Event: Equatable {
        /// 憋劲阶段的细碎摩擦，`level` 0…1 表示憋了多少劲。
        case strainGrain(level: Double)
        /// 起拧瞬间：「咯」。
        case breakaway
        /// 每转一小段的螺纹轻响，`progress` 0…1 表示松了多少。
        case threadTick(progress: Double)
        /// 每转满一圈。
        case fullTurn(progress: Double)
        /// 螺丝完全脱出。
        case released
        /// 朝拧紧方向拧（反牙拧错方向时会越来越硬）。`level` 0…1。
        case wrongWay(level: Double)
    }

    public var tuning: Tuning
    /// 憋劲累积。
    public private(set) var strain: Double = 0
    public private(set) var isBroken = false
    /// 已经朝松开方向转过的角度（弧度，松动后才算）。
    public private(set) var turned: Double = 0
    /// 螺丝头的视觉旋转角（弧度，含憋劲时的微小形变）。
    public private(set) var visualAngle: Double = 0
    public private(set) var isReleased = false
    /// 朝错误方向累积的「顶住」程度，用于反牙。
    public private(set) var wrongWayLoad: Double = 0

    private var nextTick: Double
    private var nextTurn: Double = 2 * .pi
    private var grainAcc: Double = 0
    private var wrongAcc: Double = 0

    public init(tuning: Tuning) {
        self.tuning = tuning
        self.nextTick = tuning.threadTickAngle
    }

    public var strainLevel: Double { min(1, strain / tuning.breakawayWork) }
    public var progress: Double { min(1, turned / (tuning.turnsToRelease * 2 * .pi)) }
    /// 螺丝升高的高度（毫米）。
    public var liftMM: Double { turned / (2 * .pi) * tuning.pitchMM }
    /// 当前转动的「阻力」0…1，给连续震动用：憋劲时随劲增大，松动后越来越轻。
    public var resistance: Double {
        if isReleased { return 0 }
        if !isBroken { return 0.25 + 0.75 * strainLevel }
        return max(0.08, 0.45 * (1 - progress))
    }

    /// 力臂系数：手指画圈的半径（屏幕点）换算成力臂。大圈更省力。
    public static func leverage(radiusPoints r: Double) -> Double {
        min(1.8, max(0.35, r / 70))
    }

    /// 输入一次手指转动。`delta` 为朝松开方向的弧度（负数表示朝拧紧方向）。
    @discardableResult
    public mutating func apply(delta: Double, leverage: Double = 1) -> [Event] {
        guard !isReleased, delta != 0 else { return [] }
        var events: [Event] = []

        if delta < 0 {
            // 朝拧紧方向：已经松了一点的可以拧回去；拧到底就顶住，越来越硬。
            let back = min(-delta, turned)
            turned -= back
            visualAngle -= back
            let push = -delta - back
            if push > 0 {
                wrongWayLoad = min(1, wrongWayLoad + push * 0.5)
                visualAngle -= push * 0.02
                wrongAcc += push
                while wrongAcc > 0.12 {
                    wrongAcc -= 0.12
                    events.append(.wrongWay(level: wrongWayLoad))
                }
            }
            return events
        }
        wrongWayLoad = max(0, wrongWayLoad - delta)

        if !isBroken {
            let work = delta * leverage
            strain += work
            visualAngle += delta * tuning.preloadFollow
            grainAcc += work
            while grainAcc >= tuning.strainGrainWork, strain < tuning.breakawayWork {
                grainAcc -= tuning.strainGrainWork
                events.append(.strainGrain(level: strainLevel))
            }
            if strain >= tuning.breakawayWork {
                isBroken = true
                // 松动那一下螺丝会「跳」一小段
                let jump = 0.35
                turned += jump
                visualAngle += jump
                events.append(.breakaway)
            }
            return events
        }

        turned += delta
        visualAngle += delta
        let total = tuning.turnsToRelease * 2 * .pi
        while turned >= nextTick, nextTick < total {
            events.append(.threadTick(progress: min(1, nextTick / total)))
            nextTick += tuning.threadTickAngle
        }
        while turned >= nextTurn, nextTurn <= total {
            events.append(.fullTurn(progress: min(1, nextTurn / total)))
            nextTurn += 2 * .pi
        }
        if turned >= total {
            turned = total
            isReleased = true
            events.append(.released)
        }
        return events
    }
}
