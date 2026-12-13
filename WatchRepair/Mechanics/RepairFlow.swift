import Foundation

/// M1 的流程状态机：拧后盖螺丝 → 撬后盖 → 上弦 → 结束。纯逻辑。
/// M2 会扩展成文档里的完整 11 步。
public struct RepairFlow: Equatable {
    public enum Step: String, Codable, CaseIterable {
        case unscrew   // 拧下后盖的 4 颗螺丝
        case pry       // 撬开后盖
        case wind      // 推表冠上弦
        case finished  // M1 结束
    }

    public static let caseScrewCount = 4

    public private(set) var step: Step
    public var screws: [ScrewMechanics]
    public var pry: PryMechanics
    public var wind: WindMechanics

    public init(step: Step = .unscrew, screwsOut: Set<Int> = []) {
        self.step = step
        self.screws = (0..<Self.caseScrewCount).map { _ in ScrewMechanics(tuning: .caseBack) }
        self.pry = PryMechanics()
        self.wind = WindMechanics()
        // 恢复存档：已经拧下的螺丝直接拧到底
        for i in screwsOut where i < screws.count {
            screws[i].forceRelease()
        }
        if step != .unscrew {
            for i in screws.indices { screws[i].forceRelease() }
        }
    }

    public var screwsOut: Set<Int> {
        Set(screws.indices.filter { screws[$0].isReleased })
    }

    public var remainingScrews: Int { screws.filter { !$0.isReleased }.count }

    /// 检查当前步骤是否完成，完成就进入下一步。返回是否前进了。
    @discardableResult
    public mutating func advanceIfDone() -> Bool {
        switch step {
        case .unscrew:
            guard remainingScrews == 0 else { return false }
            step = .pry
        case .pry:
            guard pry.isPopped else { return false }
            step = .wind
        case .wind:
            guard wind.isFull else { return false }
            step = .finished
        case .finished:
            return false
        }
        return true
    }

    // MARK: 存档

    public struct Save: Codable, Equatable {
        public var step: Step
        public var screwsOut: [Int]
    }

    public var save: Save { Save(step: step, screwsOut: screwsOut.sorted()) }

    public init(save: Save) {
        self.init(step: save.step, screwsOut: Set(save.screwsOut))
    }
}

extension ScrewMechanics {
    /// 存档恢复用：直接把螺丝设为已拧下。
    mutating func forceRelease() {
        var guardCount = 0
        while !isReleased, guardCount < 10_000 {
            apply(delta: 0.5, leverage: 2)
            guardCount += 1
        }
    }
}
