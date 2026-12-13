import RealityKit
import SwiftUI
import UIKit

/// 3D 工作台 + 一层透明的触摸层。触摸直接在 UIKit 层处理，延迟最低。
struct BenchView: UIViewRepresentable {
    let controller: BenchController

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        let ar = controller.arView
        ar.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(ar)
        let touch = TouchLayer()
        touch.controller = controller
        touch.translatesAutoresizingMaskIntoConstraints = false
        touch.isMultipleTouchEnabled = false
        container.addSubview(touch)
        for v in [ar, touch] {
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                v.topAnchor.constraint(equalTo: container.topAnchor),
                v.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

final class TouchLayer: UIView {
    weak var controller: BenchController?
    private var tracking: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tracking == nil, let t = touches.first else { return }
        tracking = t
        controller?.touchBegan(t.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = tracking, touches.contains(t) else { return }
        // 用合并后的高频触点（120Hz 屏上每帧可能有多个），拧螺丝和上弦更细腻
        let samples = event?.coalescedTouches(for: t) ?? [t]
        for s in samples { controller?.touchMoved(s.location(in: self)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = tracking, touches.contains(t) else { return }
        tracking = nil
        controller?.touchEnded()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
