import Foundation

/// 撬后盖的手感模型。纯逻辑。
///
/// 手指往下拉撬刀柄：拉得越深阻力越大（后盖密封圈被挤压），
/// 撬刀尖只是一点点把后盖顶起；拉到临界点后盖「啪」一下弹开。
/// 中途松手，后盖会弹回去，撬刀也回到原位。
public struct PryMechanics: Equatable {
    public struct Tuning: Equatable {
        /// 拉到临界点需要的手指位移（屏幕点）。
        public var travelPoints: Double
        /// 阻力曲线指数：越大，越到后面越难拉。
        public var stiffness: Double
        /// 临界点前后盖最多被顶起的高度（毫米）。
        public var maxPreLiftMM: Double
        /// 每隔多少进度出一次「吱」的摩擦声。
        public var creakStep: Double

        public static let standard = Tuning(travelPoints: 170, stiffness: 1.6, maxPreLiftMM: 0.45, creakStep: 0.09)
    }

    public enum Event: Equatable {
        case creak(level: Double)
        case popped
        case slippedBack(fromLevel: Double)
    }

    public var tuning: Tuning
    /// 手指拉出的原始位移（点）。
    public private(set) var pull: Double = 0
    public private(set) var isPopped = false
    private var nextCreak: Double

    public init(tuning: Tuning = .standard) {
        self.tuning = tuning
        self.nextCreak = tuning.creakStep
    }

    /// 0…1：离临界点还有多远。
    public var level: Double { min(1, max(0, pull / tuning.travelPoints)) }
    /// 撬刀柄实际转过的比例：手指拉很多，刀只动一点点，越往后越吃力。
    public var leverAngleFraction: Double {
        // 软的「越拉越紧」映射：开始跟手，后面变慢
        let l = level
        return 1 - pow(1 - l, 1 + tuning.stiffness)
    }
    /// 后盖被顶起的高度（毫米）。
    public var lidLiftMM: Double { pow(level, tuning.stiffness) * tuning.maxPreLiftMM }
    /// 连续震动强度 0…1，越接近临界点越强。
    public var hapticLevel: Double { isPopped ? 0 : 0.15 + 0.85 * pow(level, 1.4) }

    /// 设置当前手指往下拉的位移（点）。
    @discardableResult
    public mutating func setPull(_ points: Double) -> [Event] {
        guard !isPopped else { return [] }
        pull = max(0, points)
        var events: [Event] = []
        while level >= nextCreak, nextCreak < 1 {
            events.append(.creak(level: nextCreak))
            nextCreak += tuning.creakStep
        }
        if level >= 1 {
            isPopped = true
            events.append(.popped)
        }
        return events
    }

    /// 手指松开。没到临界点就弹回去。
    @discardableResult
    public mutating func release() -> [Event] {
        guard !isPopped else { return [] }
        let from = level
        pull = 0
        nextCreak = tuning.creakStep
        return from > 0.05 ? [.slippedBack(fromLevel: from)] : []
    }
}
