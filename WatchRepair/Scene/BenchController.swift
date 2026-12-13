import Combine
import RealityKit
import UIKit
import simd

/// 把手指 → 手感模型 → 反馈（声音+震动）→ 画面 串起来。
/// 原则：手指一动，手感模型立刻算，反馈立刻发（不等下一帧）；画面在每帧里平滑跟上。
@MainActor
final class BenchController: ObservableObject {
    // 给界面用
    @Published private(set) var step: RepairFlow.Step = .unscrew
    @Published private(set) var hint: String = ""
    @Published private(set) var hintID = 0
    @Published private(set) var autoPlaying = false
    @Published private(set) var syncLog: [String] = []

    let arView: ARView
    private(set) var bench: BenchScene
    private var flow: RepairFlow
    private let fx = FeedbackEngine.shared
    private let tweens = Tweens()
    private var updateSub: Cancellable?
    private let anchor = AnchorEntity(world: .zero)
    private let camera = PerspectiveCamera()
    private let lamp = SpotLight()
    private let fill = DirectionalLight()

    // 镜头
    private struct Pose { var target: SIMD3<Float>; var width: Float; var elevation: Float; var azimuth: Float }
    private var camTarget = Smooth<SIMD3<Float>>(.zero, omega: 3.2)
    private var camParams = Smooth<SIMD3<Float>>(.zero, omega: 3.2)   // (width, elevation, azimuth)
    private var lampLevel = SmoothF(0, omega: 4)

    // 拧螺丝
    private var activeScrew: Int?
    private var lastFingerAngle: Double?
    private var screwCenter: CGPoint = .zero
    private var screwBusy = Set<Int>()       // 正在飞往螺丝碟
    private var screwSlotAngle: [Float] = []
    private var driverPos = Smooth<SIMD3<Float>>(.zero, omega: 18)
    private var driverEngaged = false
    private var driverHover = false
    private var dishCount = 0
    private var strainHaptic: ContinuousHaptic?

    // 撬后盖
    private var knifeReady = false
    private var pryStartY: CGFloat?
    private var leverShown = SmoothF(0, omega: 26)
    private var lidLiftShown = SmoothF(0, omega: 30)
    private var pryHaptic: ContinuousHaptic?
    private var lidOff = false

    // 上弦
    private var lastWindY: CGFloat?
    private var crownShown = SmoothF(0, omega: 30)
    private var ratchetShown = SmoothF(0, omega: 22)

    // 摆轮「活过来」
    private var balanceAmp: Float = 0
    private var balancePhase: Float = 0
    private var lastBalanceSign: Float = 1
    private var tickAlt = false
    private var lifeTime: Float = 0

    private var intro = true

    init() {
        arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        bench = BenchScene()
        flow = SaveStore.load().map { RepairFlow(save: $0) } ?? RepairFlow()
        configureView()
        installScene()
        restoreFromSave()
        fx.onLog = { [weak self] e in
            guard let self, AppSettings.shared.debugOverlay else { return }
            let skew = e.skewMS.map { String(format: "%.1fms", $0) } ?? "-"
            self.syncLog.append("\(e.cue)  \(e.path)  差\(skew)")
            if self.syncLog.count > 7 { self.syncLog.removeFirst() }
        }
        updateSub = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] e in
            MainActor.assumeIsolated { self?.tick(Float(e.deltaTime)) }
        }
    }

    // MARK: 场景

    private func configureView() {
        arView.environment.background = .color(.black)
        arView.renderOptions.insert(.disableMotionBlur)
        arView.renderOptions.insert(.disableCameraGrain)
        arView.renderOptions.insert(.disableDepthOfField)
        if let env = try? EnvironmentResource.generate(fromEquirectangular: Textures.environment()) {
            arView.environment.lighting.resource = env
        }
        arView.environment.lighting.intensityExponent = Look.iblExponent
        arView.scene.addAnchor(anchor)

        camera.camera.fieldOfViewInDegrees = 30
        camera.camera.near = 0.01
        camera.camera.far = 5
        anchor.addChild(camera)

        lamp.light.color = Look.lampColor
        lamp.light.intensity = 0
        lamp.light.innerAngleInDegrees = 22
        lamp.light.outerAngleInDegrees = 58
        lamp.light.attenuationRadius = 3
        lamp.shadow = SpotLightComponent.Shadow()
        lamp.position = [-0.24, 0.44, 0.16]
        lamp.look(at: [0, 0, 0], from: lamp.position, relativeTo: nil)
        anchor.addChild(lamp)

        fill.light.color = UIColor(red: 0.78, green: 0.84, blue: 0.95, alpha: 1)
        fill.light.intensity = Look.fillLux
        fill.look(at: [0, 0, 0], from: [0.35, 0.3, 0.25], relativeTo: nil)
        anchor.addChild(fill)
    }

    private func installScene() {
        anchor.addChild(bench.root)
        screwSlotAngle = bench.screws.map { _ in Float.random(in: 0...(2 * .pi)) }
        driverPos = Smooth(bench.screwdriver.position, omega: 18)
        let p = pose(for: flow.step)
        camTarget = Smooth(p.target + [0, 6, 6], omega: 3.2)
        camParams = Smooth([p.width * 1.25, p.elevation + 0.12, p.azimuth], omega: 3.2)
        camTarget.target = p.target
        camParams.target = [p.width, p.elevation, p.azimuth]
    }

    private func pose(for step: RepairFlow.Step) -> Pose {
        switch step {
        case .unscrew: return Pose(target: [0, 9, 3], width: 74, elevation: 1.12, azimuth: 0)
        case .pry: return Pose(target: [0, 9, 12], width: 66, elevation: 0.72, azimuth: 0)
        case .wind: return Pose(target: [10, 8, 2], width: 52, elevation: 0.86, azimuth: 0.78)
        case .finished: return Pose(target: [0, 8.5, 0], width: 58, elevation: 1.2, azimuth: 0.25)
        }
    }

    private func moveCamera(to step: RepairFlow.Step) {
        let p = pose(for: step)
        camTarget.target = p.target
        camParams.target = [p.width, p.elevation, p.azimuth]
    }

    private func updateCamera(_ dt: Float) {
        camTarget.step(dt)
        camParams.step(dt)
        let size = arView.bounds.size
        let aspect = size.height > 0 ? Float(size.width / size.height) : 0.46
        let vfov = camera.camera.fieldOfViewInDegrees * .pi / 180
        let hfov = 2 * atan(tan(vfov / 2) * aspect)
        let width = camParams.value.x, el = camParams.value.y, az = camParams.value.z
        let dist = (width / 2) / tan(hfov / 2)
        let t = camTarget.value
        let offset = SIMD3<Float>(sin(az) * cos(el), sin(el), cos(az) * cos(el)) * dist
        let from = (t + offset) * 0.001
        camera.look(at: t * 0.001, from: from, relativeTo: nil)
    }

    /// 毫米坐标 → 屏幕点
    private func screenPoint(_ mm: SIMD3<Float>) -> CGPoint? {
        arView.project(mm * 0.001)
    }

    // MARK: 开场

    func startIntro() {
        guard intro else { return }
        intro = false
        tweens.after(0.35) { [weak self] in
            guard let self else { return }
            self.fx.play(Cues.lampOn)
            self.lampLevel.target = 1
            self.tweens.after(0.9) { self.showStepHint() }
        }
    }

    // MARK: 每帧

    private func tick(_ dt: Float) {
        let dt = min(dt, 1 / 20)
        tweens.step(dt)
        updateCamera(dt)
        lampLevel.step(dt)
        // 灯丝亮起时轻微闪一下，像真台灯
        let flicker: Float = lampLevel.value < 0.98 ? (0.92 + 0.08 * sin(lampLevel.value * 40)) : 1
        lamp.light.intensity = Look.lampLumens * lampLevel.value * flicker
        fill.light.intensity = Look.fillLux * (0.15 + 0.85 * lampLevel.value)

        if autoPlaying { autoDrive(dt) }

        updateScrews(dt)
        updatePry(dt)
        updateWind(dt)
        updateBalance(dt)
    }

    // MARK: 手指输入（来自 TouchView）

    func touchBegan(_ p: CGPoint) {
        if autoPlaying { return }
        switch flow.step {
        case .unscrew: beginScrew(at: p)
        case .pry: beginPry(at: p)
        case .wind: lastWindY = p.y
        case .finished: break
        }
    }

    func touchMoved(_ p: CGPoint) {
        if autoPlaying { return }
        switch flow.step {
        case .unscrew: moveScrew(to: p)
        case .pry: movePry(to: p)
        case .wind:
            if let y = lastWindY {
                windPush(Double(y - p.y))
                lastWindY = p.y
            }
        case .finished: break
        }
    }

    func touchEnded() {
        switch flow.step {
        case .unscrew: endScrew()
        case .pry: endPry()
        case .wind: lastWindY = nil
        case .finished: break
        }
    }

    // MARK: 拧螺丝

    private func screwWorld(_ i: Int) -> SIMD3<Float> {
        bench.screwHomes[i] + [0, Float(flow.screws[i].liftMM), 0]
    }

    private func beginScrew(at p: CGPoint) {
        var best: (Int, CGFloat)?
        for i in flow.screws.indices where !flow.screws[i].isReleased && !screwBusy.contains(i) {
            guard let q = screenPoint(screwWorld(i)) else { continue }
            let d = hypot(q.x - p.x, q.y - p.y)
            if d < 130, d < (best?.1 ?? .infinity) { best = (i, d) }
        }
        guard let pick = best, let c = screenPoint(screwWorld(pick.0)) else {
            say("绕着一颗螺丝，逆时针画圈")
            return
        }
        let i = pick.0
        grabScrew(i, center: c)
        lastFingerAngle = angle(of: p, around: c)
    }

    private func grabScrew(_ i: Int, center: CGPoint) {
        if !driverEngaged { fx.play(Cues.toolPick) }
        activeScrew = i
        screwCenter = center
        driverEngaged = true
        driverHover = false
        strainHaptic = strainHaptic ?? fx.makeContinuous(sharpness: 0.2)
        strainHaptic?.start(level: Float(flow.screws[i].resistance) * 0.35)
    }

    private func angle(of p: CGPoint, around c: CGPoint) -> Double {
        atan2(Double(p.y - c.y), Double(p.x - c.x))
    }

    private func moveScrew(to p: CGPoint) {
        guard let i = activeScrew else { return }
        let r = Double(hypot(p.x - screwCenter.x, p.y - screwCenter.y))
        if r < 14 { lastFingerAngle = nil; return }   // 太靠近圆心，角度不稳定
        let a = angle(of: p, around: screwCenter)
        defer { lastFingerAngle = a }
        guard let last = lastFingerAngle else { return }
        var d = a - last
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        // 屏幕 y 朝下：逆时针画圈时角度减小 → 朝松开方向为正
        turnScrew(i, delta: -d, leverage: ScrewMechanics.leverage(radiusPoints: r))
    }

    private func turnScrew(_ i: Int, delta: Double, leverage: Double) {
        let events = flow.screws[i].apply(delta: delta, leverage: leverage)
        for e in events {
            switch e {
            case let .strainGrain(level): fx.play(Cues.strainGrain(level))
            case .breakaway: fx.play(Cues.breakaway)
            case let .threadTick(progress): fx.play(Cues.threadTick(progress))
            case let .fullTurn(progress): fx.play(Cues.fullTurn(progress))
            case let .wrongWay(level):
                fx.play(Cues.wrongWay(level))
                if level > 0.6 { say("拧紧方向了。逆时针画圈才会松") }
            case .released: releaseScrew(i)
            }
        }
        strainHaptic?.update(level: Float(flow.screws[i].resistance) * (flow.screws[i].isBroken ? 0.35 : 0.6))
    }

    private func endScrew() {
        activeScrew = nil
        lastFingerAngle = nil
        strainHaptic?.stop()
        if driverEngaged { driverHover = true }
    }

    private func releaseScrew(_ i: Int) {
        activeScrew = nil
        lastFingerAngle = nil
        strainHaptic?.stop()
        screwBusy.insert(i)
        fx.play(Cues.screwLifted)
        let screw = bench.screws[i]
        let from = screw.position
        let k = dishCount
        dishCount += 1
        let a = Float(k) * 2.1 + 0.4
        let to = bench.dishCenter + [cos(a) * 5.5 * Float(k % 3 + 1) / 3 + 1, 1.8, sin(a) * 5]
        // 带磁螺丝刀把螺丝提起来
        tweens.add(0.24, { [weak self] t in
            guard let self else { return }
            let e = Ease.out(t)
            screw.position = from + [0, 7 * e, 0]
            self.driverPos.target = screw.position + [0, 0.95, 0]
        }, done: { [weak self] in
            guard let self else { return }
            self.driverEngaged = false
            self.driverHover = false
            let lifted = screw.position
            let q0 = screw.orientation
            let q1 = simd_quatf(angle: 1.35, axis: simd_normalize(SIMD3<Float>(0.3, 0, 1))) * simd_quatf(angle: Float.random(in: 0...6), axis: [0, 1, 0])
            self.tweens.add(0.55, { t in
                let e = Ease.inOut(t)
                screw.position = arcPath(lifted, to, height: 14, e)
                screw.orientation = simd_slerp(q0, q1, e)
            }, done: {
                self.fx.play(Cues.screwInDish)
                // 落盘后的小弹跳
                self.tweens.add(0.45, { t in
                    screw.position = to + [0, abs(sin(t * .pi * 3)) * (1 - t) * 1.4, 0]
                }, done: {
                    self.screwBusy.remove(i)
                    self.afterScrewOut()
                })
            })
        })
    }

    private func afterScrewOut() {
        save()
        let n = flow.remainingScrews
        if n > 0 {
            say("还剩 \(n) 颗")
        } else if flow.advanceIfDone() {
            stepCompleted()
        }
    }

    private func updateScrews(_ dt: Float) {
        for i in bench.screws.indices where !flow.screws[i].isReleased {
            let s = bench.screws[i]
            s.position = screwWorld(i)
            var ang = Float(flow.screws[i].visualAngle) + screwSlotAngle[i]
            // 松动前憋劲时微微抖动
            if !flow.screws[i].isBroken, activeScrew == i {
                ang += sin(Float(CACurrentMediaTime()) * 70) * 0.006 * Float(flow.screws[i].strainLevel)
            }
            s.orientation = simd_quatf(angle: ang, axis: [0, 1, 0])
        }
        // 螺丝刀
        let d = bench.screwdriver
        if driverEngaged, let i = activeScrew ?? lastEngagedScrew() {
            let tip = screwWorld(i) + [0, 0.65, 0]
            if !screwBusy.contains(i) {
                driverPos.target = driverHover ? tip + [0, 3, 0] : tip
            }
            d.orientation = simd_slerp(d.orientation, simd_quatf(angle: 0, axis: [0, 1, 0]), min(1, dt * 16))
            bench.driverBlade.orientation = simd_quatf(angle: Float(flow.screws[i].visualAngle) + screwSlotAngle[i], axis: [0, 1, 0])
        } else if flow.step == .unscrew && flow.remainingScrews > 0 && !screwBusy.isEmpty {
            // 正在送螺丝：螺丝刀悬在上方
        } else if !driverEngaged {
            driverPos.target = bench.driverRest + [0, 4.4, 0]
            let rest = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]) * simd_quatf(angle: 0.3, axis: [1, 0, 0])
            d.orientation = simd_slerp(d.orientation, rest, min(1, dt * 6))
        }
        driverPos.step(dt)
        d.position = driverPos.value
    }

    private var lastEngaged: Int?
    private func lastEngagedScrew() -> Int? {
        if let a = activeScrew { lastEngaged = a }
        if let l = lastEngaged, !flow.screws[l].isReleased { return l }
        return nil
    }

    // MARK: 撬后盖

    private func bringKnife() {
        let k = bench.knife
        let p0 = k.position, q0 = k.orientation
        let (p1, q1) = bench.knifeInNotch(lever: 0)
        fx.play(Cues.toolPick)
        tweens.add(0.7, { t in
            let e = Ease.inOut(t)
            k.position = arcPath(p0, p1, height: 10, e)
            k.orientation = simd_slerp(q0, q1, e)
        }, done: { [weak self] in
            self?.fx.play(Cues.knifeIn)
            self?.knifeReady = true
        })
    }

    private func beginPry(at p: CGPoint) {
        guard knifeReady, !flow.pry.isPopped else { return }
        pryStartY = p.y
        pryHaptic = pryHaptic ?? fx.makeContinuous(sharpness: 0.15)
        pryHaptic?.start(level: Float(flow.pry.hapticLevel) * 0.5)
    }

    private func movePry(to p: CGPoint) {
        guard let y0 = pryStartY else { return }
        pryPull(Double(p.y - y0))
    }

    private func pryPull(_ points: Double) {
        let events = flow.pry.setPull(points)
        pryHaptic?.update(level: Float(flow.pry.hapticLevel) * 0.7)
        for e in events {
            switch e {
            case let .creak(level): fx.play(Cues.creak(level))
            case .popped: popLid()
            case .slippedBack: break
            }
        }
    }

    private func endPry() {
        pryStartY = nil
        pryHaptic?.stop()
        for e in flow.pry.release() {
            if case let .slippedBack(level) = e {
                fx.play(Cues.slippedBack)
                if level > 0.3 { say("再往下压一点，就快开了") }
            }
        }
    }

    private func popLid() {
        pryStartY = nil
        pryHaptic?.stop()
        fx.play(Cues.popped)
        knifeReady = false
        let lid = bench.lid
        let pivot = bench.lidPivot
        // 先「啪」地弹起，再被拿到垫布上，内面朝上放好
        tweens.add(0.16, { t in
            let e = Ease.out(t)
            pivot.orientation = simd_quatf(angle: -0.04 - 0.5 * e, axis: [1, 0, 0])
        }, done: { [weak self] in
            guard let self else { return }
            self.bench.root.addChild(lid, preservingWorldTransform: true)
            let p0 = lid.position, q0 = lid.orientation
            let p1 = self.bench.lidRest + [0, 1.4, 0]
            let q1 = simd_quatf(angle: .pi, axis: [1, 0, 0]) * simd_quatf(angle: 0.5, axis: [0, 1, 0])
            self.tweens.add(0.75, delay: 0.12, { t in
                let e = Ease.inOut(t)
                lid.position = arcPath(p0, p1, height: 26, e)
                lid.orientation = simd_slerp(q0, q1, e)
            }, done: {
                self.fx.play(Cues.lidOnMat)
                self.lidOff = true
                if self.flow.advanceIfDone() { self.stepCompleted() }
            })
            // 撬刀放回去
            let k = self.bench.knife
            let kp0 = k.position, kq0 = k.orientation
            self.tweens.add(0.6, delay: 0.25, { t in
                let e = Ease.inOut(t)
                k.position = arcPath(kp0, self.bench.knifeRest + [0, 0.5, 0], height: 12, e)
                k.orientation = simd_slerp(kq0, simd_quatf(angle: -0.6, axis: [0, 1, 0]), e)
            })
        })
    }

    private func updatePry(_ dt: Float) {
        guard flow.step == .pry, knifeReady else { return }
        leverShown.target = Float(flow.pry.leverAngleFraction)
        lidLiftShown.target = Float(flow.pry.lidLiftMM)
        leverShown.step(dt)
        lidLiftShown.step(dt)
        let (p, q) = bench.knifeInNotch(lever: leverShown.value)
        bench.knife.position = p + [0, lidLiftShown.value * 0.8, 0]
        bench.knife.orientation = q
        let tilt = atan(lidLiftShown.value / (2 * BenchScene.lidR))
        bench.lidPivot.orientation = simd_quatf(angle: -tilt, axis: [1, 0, 0])
    }

    // MARK: 上弦

    private func windPush(_ points: Double) {
        for e in flow.wind.push(points: points) {
            switch e {
            case let .click(tension): fx.play(Cues.windClick(tension))
            case .backSlip: fx.play(Cues.backSlip)
            case .fullyWound: wound()
            case .pushAgainstStop: fx.play(Cues.pushAgainstStop)
            }
        }
    }

    private func wound() {
        fx.play(Cues.fullyWound)
        lastWindY = nil
        // 摆轮被带动起来：先有力，几秒后因为油干了慢慢停下
        balanceAmp = 1.6
        lifeTime = 0
        tweens.after(0.6) { [weak self] in self?.say("它动了") }
    }

    private func updateWind(_ dt: Float) {
        crownShown.target = Float(flow.wind.crownAngle)
        ratchetShown.target = Float(flow.wind.ratchetAngle)
        crownShown.step(dt)
        ratchetShown.step(dt)
        bench.crown.orientation = simd_quatf(angle: crownShown.value, axis: [1, 0, 0])
        bench.ratchet.orientation = simd_quatf(angle: -ratchetShown.value, axis: [0, 1, 0])
        bench.crownWheel.orientation = simd_quatf(angle: ratchetShown.value * 2.1, axis: [0, 1, 0])
    }

    private func updateBalance(_ dt: Float) {
        guard balanceAmp > 0.001 else { return }
        lifeTime += dt
        // 18000 次/小时 = 2.5Hz
        balancePhase += dt * 2.5 * 2 * .pi
        // 干油：振幅一路衰减，还带一点不稳定
        balanceAmp *= exp(-dt * 0.32)
        let wobble = 1 + 0.12 * sin(lifeTime * 1.7)
        let a = balanceAmp * wobble * sin(balancePhase)
        bench.balance.orientation = simd_quatf(angle: a, axis: [0, 1, 0])
        let sign: Float = a >= 0 ? 1 : -1
        if sign != lastBalanceSign {
            lastBalanceSign = sign
            if balanceAmp > 0.12 {
                tickAlt.toggle()
                // 嘀嗒的震动只在前 2 秒，之后只有声音（需求文档）
                fx.play(Cues.tick(tickAlt, haptic: lifeTime < 2))
            }
        }
        if balanceAmp < 0.05, flow.step == .wind {
            balanceAmp = 0
            bench.balance.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
            if flow.advanceIfDone() { stepCompleted() }
        }
    }

    // MARK: 步骤

    private func stepCompleted() {
        autoPlaying = false
        step = flow.step
        save()
        fx.play(Cues.stepDone)
        lampLevel.value = 1.06   // 灯光微微一暖
        tweens.after(0.5) { [weak self] in
            guard let self else { return }
            self.moveCamera(to: self.flow.step)
            switch self.flow.step {
            case .pry: self.tweens.after(0.5) { self.bringKnife() }
            default: break
            }
            self.tweens.after(1.0) { self.showStepHint() }
        }
    }

    private func showStepHint() {
        switch flow.step {
        case .unscrew: say("用手指绕着螺丝逆时针画圈。圈画得大，更省力")
        case .pry: say("撬刀已插进缺口。手指往下压")
        case .wind: say("手指往上推表冠，给它上弦")
        case .finished: say("走了一会儿又停了：机芯里的油干了。下一步，把它拆开洗干净", force: true)
        }
    }

    func say(_ text: String, force: Bool = false) {
        guard AppSettings.shared.hintsOn || force else { return }
        hint = text
        hintID += 1
    }

    // MARK: 帮我做

    func toggleAuto() {
        guard flow.step != .finished else { return }
        autoPlaying.toggle()
        fx.play(Cues.uiTap)
        if !autoPlaying {
            endScrew()
            endPry()
        }
    }

    private func autoDrive(_ dt: Float) {
        switch flow.step {
        case .unscrew:
            if activeScrew == nil {
                guard screwBusy.isEmpty, let i = flow.screws.indices.first(where: { !flow.screws[$0].isReleased }) else { return }
                grabScrew(i, center: .zero)
                return
            }
            if let i = activeScrew { turnScrew(i, delta: Double(dt) * 3.4, leverage: 1.0) }
        case .pry:
            guard knifeReady else { return }
            if pryStartY == nil { pryStartY = 0; pryHaptic = pryHaptic ?? fx.makeContinuous(sharpness: 0.15); pryHaptic?.start(level: 0.1) }
            pryPull(flow.pry.pull + Double(dt) * 95)
        case .wind:
            if !flow.wind.isFull { windPush(Double(dt) * 260) }
        case .finished:
            autoPlaying = false
        }
    }

    // MARK: 存档与重来

    private func save() { SaveStore.store(flow.save) }

    private func restoreFromSave() {
        step = flow.step
        var k = 0
        for i in flow.screws.indices where flow.screws[i].isReleased {
            let a = Float(k) * 2.1 + 0.4
            bench.screws[i].position = bench.dishCenter + [cos(a) * 5.5 * Float(k % 3 + 1) / 3 + 1, 1.8, sin(a) * 5]
            bench.screws[i].orientation = simd_quatf(angle: 1.35, axis: simd_normalize(SIMD3<Float>(0.3, 0, 1)))
            k += 1
        }
        dishCount = k
        if flow.step == .pry {
            tweens.after(1.6) { [weak self] in self?.bringKnife() }
        }
        if flow.step == .wind || flow.step == .finished {
            bench.root.addChild(bench.lid, preservingWorldTransform: true)
            bench.lid.position = bench.lidRest + [0, 1.4, 0]
            bench.lid.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0]) * simd_quatf(angle: 0.5, axis: [0, 1, 0])
            lidOff = true
        }
        if flow.step == .finished {
            // 已经上过弦的状态
            for _ in 0..<flow.wind.tuning.clicksToFull { _ = flow.wind.push(points: 200) }
        }
    }

    func restart() {
        SaveStore.clear()
        tweens.cancelAll()
        strainHaptic?.stop()
        pryHaptic?.stop()
        bench.root.removeFromParent()
        bench = BenchScene()
        flow = RepairFlow()
        activeScrew = nil
        lastEngaged = nil
        screwBusy.removeAll()
        dishCount = 0
        driverEngaged = false
        driverHover = false
        knifeReady = false
        lidOff = false
        balanceAmp = 0
        autoPlaying = false
        crownShown = SmoothF(0, omega: 30)
        ratchetShown = SmoothF(0, omega: 22)
        leverShown = SmoothF(0, omega: 26)
        lidLiftShown = SmoothF(0, omega: 30)
        step = flow.step
        installScene()
        fx.play(Cues.toolPick)
        tweens.after(1.2) { [weak self] in self?.showStepHint() }
    }

    func appBecameActive() { fx.resume() }

    // MARK: 测试/调试入口

    /// 直接跳到某一步（设置里的「单独练某个动作」）。
    func jump(to target: RepairFlow.Step) {
        restart()
        switch target {
        case .unscrew: break
        default:
            flow = RepairFlow(step: target)
            SaveStore.store(flow.save)
            bench.root.removeFromParent()
            bench = BenchScene()
            installScene()
            restoreFromSave()
            step = flow.step
        }
        tweens.after(1.0) { [weak self] in self?.showStepHint() }
    }

    var stepNumber: Int {
        switch step {
        case .unscrew: return 1
        case .pry: return 2
        case .wind, .finished: return 3
        }
    }
}
