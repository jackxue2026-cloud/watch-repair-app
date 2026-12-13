import Foundation
import simd

/// 小动画工具：补间和弹簧。所有动作都用缓动/弹簧曲线，不用线性移动。
@MainActor
final class Tweens {
    private struct Item {
        var t: Float = 0
        let duration: Float
        let delay: Float
        let update: (Float) -> Void
        let done: (() -> Void)?
    }
    private var items: [Item] = []

    var isBusy: Bool { !items.isEmpty }

    func add(_ duration: Float, delay: Float = 0, _ update: @escaping (Float) -> Void, done: (() -> Void)? = nil) {
        items.append(Item(duration: max(0.0001, duration), delay: delay, update: update, done: done))
    }

    func after(_ delay: Float, _ action: @escaping () -> Void) {
        add(0.0001, delay: delay, { _ in }, done: action)
    }

    func step(_ dt: Float) {
        var finished: [() -> Void] = []
        var keep: [Item] = []
        let current = items
        items = []
        for var it in current {
            it.t += dt
            let local = it.t - it.delay
            if local < 0 { keep.append(it); continue }
            let k = min(1, local / it.duration)
            it.update(k)
            if k >= 1 {
                if let d = it.done { finished.append(d) }
            } else {
                keep.append(it)
            }
        }
        items = keep + items   // 回调里新加的动画放后面
        finished.forEach { $0() }
    }

    func cancelAll() { items.removeAll() }
}

enum Ease {
    static func inOut(_ k: Float) -> Float { k < 0.5 ? 4 * k * k * k : 1 - pow(-2 * k + 2, 3) / 2 }
    static func out(_ k: Float) -> Float { 1 - pow(1 - k, 3) }
    static func `in`(_ k: Float) -> Float { k * k * k }
    /// 带一点回弹的弹簧感（back-out）
    static func spring(_ k: Float, bounce: Float = 1.2) -> Float {
        let c3 = bounce + 1
        return 1 + c3 * pow(k - 1, 3) + bounce * pow(k - 1, 2)
    }
}

/// 临界阻尼弹簧（跟随目标值，平滑不过冲）。
struct Smooth<T: SIMD> where T.Scalar == Float {
    var value: T
    var velocity: T = .zero
    var target: T
    var omega: Float

    init(_ v: T, omega: Float = 14) {
        value = v
        target = v
        self.omega = omega
    }

    mutating func step(_ dt: Float) {
        let x = omega * dt
        let e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = value - target
        let temp = (velocity + omega * change) * dt
        velocity = (velocity - omega * temp) * e
        value = target + (change + temp) * e
    }
}

struct SmoothF {
    var value: Float
    var velocity: Float = 0
    var target: Float
    var omega: Float

    init(_ v: Float, omega: Float = 14) {
        value = v
        target = v
        self.omega = omega
    }

    mutating func step(_ dt: Float) {
        let x = omega * dt
        let e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = value - target
        let temp = (velocity + omega * change) * dt
        velocity = (velocity - omega * temp) * e
        value = target + (change + temp) * e
    }
}

func mix(_ a: Float, _ b: Float, _ k: Float) -> Float { a + (b - a) * k }
func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ k: Float) -> SIMD3<Float> { a + (b - a) * k }

/// 抛物线飞行（零件被拿起放到别处）
func arcPath(_ a: SIMD3<Float>, _ b: SIMD3<Float>, height: Float, _ k: Float) -> SIMD3<Float> {
    var p = mix(a, b, k)
    p.y += sin(k * .pi) * height
    return p
}
