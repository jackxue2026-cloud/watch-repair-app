import Foundation

/// 推表冠上弦的手感模型。纯逻辑。
///
/// 手指往上推表冠，表冠跟着转；表冠每转过一个棘轮齿距，止逆簧「咔」一下。
/// 往回拨（手指往下）表冠会打滑，发出更轻、更软的声音。
/// 发条越紧，每格越费劲（手指要推更远），上满了就顶住，推不动。
public struct WindMechanics: Equatable {
    public struct Tuning: Equatable {
        /// 表冠转一整圈的棘轮齿数（每齿一下「咔」）。
        public var clicksPerCrownTurn: Double
        /// 上满需要的「咔」数。
        public var clicksToFull: Int
        /// 手指移动多少点，表冠转 1 弧度（发条松的时候）。
        public var pointsPerRadian: Double
        /// 上满时比刚开始费劲多少（手指要多推几倍）。
        public var fullTensionFactor: Double
        /// 往回拨时多少弧度出一次打滑声。
        public var backSlipAngle: Double

        public static let standard = Tuning(
            clicksPerCrownTurn: 18, clicksToFull: 40, pointsPerRadian: 34,
            fullTensionFactor: 1.8, backSlipAngle: .pi / 9)
    }

    public enum Event: Equatable {
        /// 一个棘轮齿：`tension` 0…1 表示发条有多紧。
        case click(tension: Double)
        /// 往回拨时的软打滑声。
        case backSlip
        /// 上满了，顶住。
        case fullyWound
        /// 上满后还在推：顶住的反馈（节流过）。
        case pushAgainstStop
    }

    public var tuning: Tuning
    /// 表冠转角（弧度），视觉用。
    public private(set) var crownAngle: Double = 0
    /// 已上的格数。
    public private(set) var clicks: Int = 0
    public private(set) var isFull = false
    private var acc: Double = 0
    private var backAcc: Double = 0
    private var stopAcc: Double = 0

    public init(tuning: Tuning = .standard) { self.tuning = tuning }

    public var tension: Double { min(1, Double(clicks) / Double(tuning.clicksToFull)) }
    public var clickAngle: Double { 2 * .pi / tuning.clicksPerCrownTurn }
    /// 棘轮（条盒上的大钢轮）转角：表冠转 1 圈，棘轮约转 1/3 圈（6497 的冠状轮传动比示意）。
    public var ratchetAngle: Double { Double(clicks) * clickAngle / 3 }

    /// 手指往上推为正（点）。
    @discardableResult
    public mutating func push(points: Double) -> [Event] {
        var events: [Event] = []
        if points < 0 {
            // 往回拨：打滑，表冠转，棘轮不动
            let a = points / tuning.pointsPerRadian
            crownAngle += a
            backAcc += -a
            while backAcc >= tuning.backSlipAngle {
                backAcc -= tuning.backSlipAngle
                events.append(.backSlip)
            }
            return events
        }
        if isFull {
            stopAcc += points
            if stopAcc > 40 {
                stopAcc = 0
                events.append(.pushAgainstStop)
            }
            // 顶住：表冠只有极小的弹性
            return events
        }
        let k = 1 + (tuning.fullTensionFactor - 1) * tension
        let a = points / tuning.pointsPerRadian / k
        crownAngle += a
        acc += a
        while acc >= clickAngle, !isFull {
            acc -= clickAngle
            clicks += 1
            events.append(.click(tension: tension))
            if clicks >= tuning.clicksToFull {
                isFull = true
                acc = 0
                events.append(.fullyWound)
            }
        }
        return events
    }
}
