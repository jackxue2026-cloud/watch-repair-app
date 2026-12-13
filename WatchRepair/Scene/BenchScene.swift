import RealityKit
import UIKit
import simd

/// 工作台和这块旧表（后盖朝上放在垫布上）。尺寸单位毫米，按 ETA/Unitas 6497 机芯（直径 36.6mm）
/// 和常见 44mm 表壳的真实比例建模。M2 会把这些程序化模型换成 Blender 脚本导出的 USDZ。
@MainActor
final class BenchScene {
    let root = Entity()          // 毫米世界，整体缩放到米
    let watch = Entity()         // 整块表
    let lidPivot = Entity()      // 后盖的撬起转轴（在缺口对面的边上）
    let lid = Entity()
    var screws: [Entity] = []
    var screwHomes: [SIMD3<Float>] = []
    let crown = Entity()
    let ratchet = Entity()
    let crownWheel = Entity()
    let balance = Entity()
    let movement = Entity()
    let screwdriver = Entity()
    let driverBlade = Entity()   // 螺丝刀杆（跟螺丝一起转）
    let knife = Entity()
    let dishCenter = SIMD3<Float>(-62, 0, 28)
    let lidRest = SIMD3<Float>(-52, 0, -38)
    let driverRest = SIMD3<Float>(70, 0, 10)
    let knifeRest = SIMD3<Float>(66, 0, 48)

    // 关键尺寸
    static let caseR: Float = 22
    static let caseTop: Float = 10.2       // 表壳中层顶面
    static let lidR: Float = 18.4
    static let lidThickness: Float = 1.3
    static let lidScrewR: Float = 16.6
    static let crownX: Float = 24.2
    static let crownY: Float = 5.6
    static let notchAngle: Float = .pi / 2 * 3  // 缺口在 +z（靠近镜头一侧）

    let M: Materials

    init() {
        M = Materials()
        root.scale = SIMD3(repeating: 0.001)
        buildBench()
        buildWatch()
        buildTools()
    }

    private func model(_ b: MeshBuilder, _ m: Material, name: String = "part") -> ModelEntity {
        let mesh = (try? b.resource(name: name)) ?? MeshResource.generateBox(size: 1)
        let e = ModelEntity(mesh: mesh, materials: [m])
        e.name = name
        return e
    }

    private func lathe(_ pts: [(Float, Float)], _ m: Material, seg: Int = 96, uv: UVMode = .cylindrical, smooth: Float = 0.5) -> ModelEntity {
        model(MeshKit.lathe(pts.map { SIMD2($0.0, $0.1) }, segments: seg, uv: uv, smoothAngle: smooth), m)
    }

    // MARK: 工作台、垫布、螺丝碟

    private func buildBench() {
        let desk = ModelEntity(mesh: .generateBox(width: 900, height: 20, depth: 900, cornerRadius: 0), materials: [M.walnut])
        desk.position = [0, -10 - 3.2, 0]
        root.addChild(desk)

        let mat = ModelEntity(mesh: .generateBox(width: 230, height: 3, depth: 170, cornerRadius: 1.4), materials: [M.cloth])
        mat.position = [0, -1.6, 4]
        root.addChild(mat)

        // 不锈钢螺丝碟（浅碗）
        let dish = lathe([(0, 0), (11, 0), (15, 2.2), (17.5, 5.5), (18.2, 6.2), (17.4, 6.2), (16.6, 5.6), (14.2, 2.8), (10.4, 1.0), (0, 1.0)],
                         M.steelPolished, seg: 96, smooth: 0.7)
        dish.position = dishCenter
        root.addChild(dish)
    }

    // MARK: 表

    private func buildWatch() {
        root.addChild(watch)
        let R = Self.caseR
        // 表圈和镜面（朝下贴着垫布）
        watch.addChild(lathe([(0, 0.2), (19.8, 0.2), (21.2, 0.6), (21.6, 1.6), (21.6, 2.4), (0, 2.4)], M.steelPolished, seg: 128))
        // 表壳中层：微鼓的侧面，上下抛光倒角
        let mid = lathe([(17.6, 2.3), (R - 0.4, 2.3), (R, 3.0), (R + 0.25, 6.2), (R, 9.4), (R - 0.6, 10.2), (19.4, 10.2),
                         (19.0, 9.7), (17.6, 9.7)],
                        M.steelBrushedLinear, seg: 128, smooth: 0.45)
        watch.addChild(mid)
        // 表耳 4 个，在 ±z 方向（12 点、6 点）
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                let lug = ModelEntity(mesh: .generateBox(width: 3.6, height: 6.2, depth: 9.5, cornerRadius: 1.2), materials: [M.steelBrushedLinear])
                lug.position = [sx * 9.6, 5.6, sz * (R + 2.4)]
                watch.addChild(lug)
                // 生耳孔
                let hole = ModelEntity(mesh: .generateCylinder(height: 3.8, radius: 0.55), materials: [M.blackOxide])
                hole.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
                hole.position = [sx * 9.6, 5.0, sz * (R + 4.6)]
                watch.addChild(hole)
            }
        }
        // 表冠：带滚花的圆柱，轴沿 x
        crown.position = [Self.crownX, Self.crownY, 0]
        watch.addChild(crown)
        let knurl = MeshKit.grid(nu: 144, nv: 10, outward: { p in SIMD3(0, p.y, p.z) }) { u, v in
            let a = u * 2 * .pi
            let flute = pow(0.5 + 0.5 * cos(a * 24), 3)
            let edge = min(v, 1 - v) * 8
            let r = 3.0 - 0.18 * flute * min(1, edge)
            let x = 0.2 + v * 3.4
            return SIMD3(x, Float(r) * cos(a), Float(r) * sin(a))
        }
        crown.addChild(model(knurl, M.steelPolished, name: "crownKnurl"))
        let cap = lathe([(0, 0), (2.7, 0), (2.85, 0.25), (2.6, 0.5), (0, 0.55)], M.steelPolished, seg: 64)
        cap.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 0, 1])
        cap.position = [3.6, 0, 0]
        crown.addChild(cap)
        let tube = ModelEntity(mesh: .generateCylinder(height: 2.2, radius: 1.3), materials: [M.steelPolished])
        tube.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
        tube.position = [-0.8, 0, 0]
        crown.addChild(tube)

        buildMovement()
        buildLid()
    }

    private func buildMovement() {
        // 机芯放在表壳里，顶面约 y=9.2
        watch.addChild(movement)
        let planar = UVMode.planar(size: 40)
        // 表壳内壁（看进去的深色台阶）
        movement.addChild(lathe([(17.6, 6.0), (19.0, 6.0), (19.0, 9.7), (17.6, 9.7)], M.steelDark, seg: 96))
        // 底板（珍珠纹）
        movement.addChild(lathe([(0, 6.0), (17.5, 6.0), (17.5, 7.4), (0, 7.4)], M.mainPlate, seg: 128, uv: planar))

        // 条盒夹板：包住棘轮的大夹板（日内瓦波纹）
        let bc = SIMD2<Float>(4.6, 0.5)
        let barrelBridge = MeshKit.slab(outline: MeshKit.outline(center: bc, count: 160) { a in
            let base: Float = 9.2
            return base + 1.6 * cos(a * 2 + 0.4) + 0.8 * cos(a * 3 - 1)
        }, center: bc, y0: 7.4, y1: 8.9, bevel: 0.22, uvSize: 40)
        movement.addChild(model(barrelBridge, M.rhodiumBridge, name: "barrelBridge"))

        // 轮系夹板
        let tc = SIMD2<Float>(-7.5, 7.0)
        let trainBridge = MeshKit.slab(outline: MeshKit.outline(center: tc, count: 120) { a in
            6.2 + 1.4 * cos(a * 2 - 0.8)
        }, center: tc, y0: 7.4, y1: 8.7, bevel: 0.2, uvSize: 40)
        movement.addChild(model(trainBridge, M.rhodiumBridge, name: "trainBridge"))

        // 摆轮夹板（摆夹）：从摆轮中心伸向边缘的臂
        let bcock = SIMD2<Float>(-7.0, -8.5)
        let cockOutline = MeshKit.outline(center: bcock, count: 120) { a in
            // 朝左下方伸出的长臂
            let dir = atan2(Float(3.0), Float(-7.0))
            let d = cos(a - dir)
            return 2.6 + max(0, d) * 6.5 * pow(max(0, d), 2)
        }
        movement.addChild(model(MeshKit.slab(outline: cockOutline, center: bcock, y0: 8.8, y1: 9.9, bevel: 0.2, uvSize: 40), M.rhodiumBridge, name: "cock"))

        // 棘轮（大钢轮，上弦时会转），锯齿
        ratchet.position = [bc.x, 8.9, bc.y]
        movement.addChild(ratchet)
        let teeth: Float = 56
        let ratchetMesh = MeshKit.slab(outline: MeshKit.outline(count: 56 * 6) { a in
            let f = (a / (2 * .pi) * teeth).truncatingRemainder(dividingBy: 1)
            return 6.3 - 0.42 * f
        }, y0: 0, y1: 0.75, bevel: 0.08, uvSize: 14)
        ratchet.addChild(model(ratchetMesh, M.steelBrushedCircular, name: "ratchet"))
        // 棘轮中心大螺丝
        ratchet.addChild(screwHead(radius: 1.9, height: 0.8, material: M.steelPolished, y: 0.75))

        // 冠状轮（靠近表冠）
        crownWheel.position = [14.0, 8.9, 0]
        movement.addChild(crownWheel)
        let cwMesh = MeshKit.slab(outline: MeshKit.outline(count: 30 * 6) { a in
            let f = (a / (2 * .pi) * 30).truncatingRemainder(dividingBy: 1)
            return 3.1 - 0.3 * abs(f - 0.5) * 2
        }, y0: 0, y1: 0.6, bevel: 0.06, uvSize: 8)
        crownWheel.addChild(model(cwMesh, M.steelBrushedCircular, name: "crownWheel"))
        crownWheel.addChild(screwHead(radius: 1.1, height: 0.6, material: M.steelPolished, y: 0.6))

        // 摆轮：金色轮缘 + 两根辐 + 游丝 + 轮缘螺丝
        balance.position = [bcock.x, 8.1, bcock.y]
        movement.addChild(balance)
        balance.addChild(lathe([(5.0, 0), (5.6, 0), (5.6, 0.55), (5.0, 0.55)], M.gold, seg: 96))
        for k in 0..<2 {
            let arm = ModelEntity(mesh: .generateBox(width: 10.2, height: 0.4, depth: 0.7, cornerRadius: 0.1), materials: [M.gold])
            arm.orientation = simd_quatf(angle: Float(k) * .pi / 2, axis: [0, 1, 0])
            arm.position = [0, 0.2, 0]
            balance.addChild(arm)
        }
        for k in 0..<12 {
            let a = Float(k) / 12 * 2 * .pi
            let s = ModelEntity(mesh: .generateCylinder(height: 0.5, radius: 0.32), materials: [M.gold])
            s.orientation = simd_quatf(angle: .pi / 2, axis: [-sin(a), 0, -cos(a)])
            s.position = [cos(a) * 5.75, 0.28, -sin(a) * 5.75]
            balance.addChild(s)
        }
        balance.addChild(model(MeshKit.spiral(turns: 11, r0: 0.7, r1: 3.6, width: 0.3, y: 0.55), M.blued, name: "hairspring"))

        // 宝石轴承（金色套筒 + 红宝石）
        let jewels: [SIMD3<Float>] = [[bcock.x, 9.9, bcock.y], [-7.5, 8.7, 3.6], [-4.4, 8.7, 8.6], [-10.6, 8.7, 9.6], [9.8, 8.9, -6.4]]
        for j in jewels {
            let chaton = lathe([(0, 0), (1.25, 0), (1.25, 0.18), (1.05, 0.25), (0, 0.25)], M.gold, seg: 48)
            chaton.position = j
            movement.addChild(chaton)
            let stone = lathe([(0, 0), (0.6, 0), (0.6, 0.12), (0.3, 0.3), (0, 0.34)], M.ruby, seg: 32, smooth: 1.2)
            stone.position = j + [0, 0.2, 0]
            movement.addChild(stone)
        }
        // 夹板螺丝（抛光钢）
        let bridgeScrews: [SIMD3<Float>] = [[-0.5, 8.9, 8.8], [11.0, 8.9, 6.6], [-2.0, 8.9, -7.4], [-12.5, 8.7, 3.0], [-3.2, 8.7, 11.8], [-12.2, 9.9, -6.4]]
        for p in bridgeScrews {
            let s = screwHead(radius: 1.05, height: 0.6, material: M.blued, y: 0)
            s.position = p
            s.orientation = simd_quatf(angle: Float.random(in: 0...3), axis: [0, 1, 0])
            movement.addChild(s)
        }
    }

    /// 带一字槽的螺丝头。原点在螺丝头底面中心。
    func screwHead(radius r: Float, height h: Float, material: Material, y: Float, slotW: Float? = nil) -> Entity {
        let slot = slotW ?? r * 0.26
        let depth = h * 0.55
        let b = MeshKit.grid(nu: 96, nv: 28, outward: { p in SIMD3(p.x, max(0.3, p.y), p.z) }) { u, v in
            let a = u * 2 * .pi
            // v: 0 = 圆心, 0.85 = 顶面边缘倒角, 1 = 侧面底部
            let rr: Float, yy: Float
            if v < 0.85 {
                rr = r * 0.9 * (v / 0.85)
                let dome = h - 0.18 * h * pow(rr / r, 2)
                let x = rr * cos(a), z = rr * sin(a)
                // 一字槽：沿 x 方向
                let cut: Float = abs(z) < slot / 2 ? depth : 0
                yy = dome - cut
                return SIMD3(x, y + yy, -z)
            } else {
                let t = (v - 0.85) / 0.15
                rr = r * (0.9 + 0.1 * min(1, t * 2))
                yy = (h * 0.82) * (1 - t)
                return SIMD3(rr * cos(a), y + yy, -rr * sin(a))
            }
        }
        return model(b, material, name: "screw")
    }

    private func buildLid() {
        // 后盖：转轴放在缺口对面的边（-z），撬的时候缺口一侧抬起
        lidPivot.position = [0, Self.caseTop, -Self.lidR]
        watch.addChild(lidPivot)
        lid.position = [0, 0, Self.lidR]
        lidPivot.addChild(lid)
        let t = Self.lidThickness
        // 刻字贴图里的圆环直径占贴图 72%，让它落在后盖内圈
        let uv = UVMode.planar(size: 15.4 * 2 / 0.72)
        let body = lathe([(0, -0.6), (Self.lidR - 0.3, -0.6), (Self.lidR, -0.3), (Self.lidR + 0.1, 0.25), (Self.lidR, 0.8),
                          (Self.lidR - 0.5, t), (15.6, t), (15.4, t - 0.15), (0, t - 0.15)],
                         M.caseBack, seg: 160, uv: uv, smooth: 0.45)
        if Look.flipEngravingV { body.scale = [1, 1, -1] }
        lid.addChild(body)
        // 抛光的外圈台阶
        lid.addChild(lathe([(15.4, t - 0.15), (15.6, t), (Self.lidR - 0.5, t), (Self.lidR - 0.5, t + 0.01)], M.steelPolished, seg: 160))
        // 密封圈（撬开后能看到）
        let gasket = lathe([(17.0, -0.9), (17.8, -0.9), (17.8, -0.4), (17.0, -0.4)], M.rubber, seg: 96)
        lid.addChild(gasket)
        // 缺口：在 +z 边上的一道小槽
        let notch = ModelEntity(mesh: .generateBox(width: 3.0, height: 0.7, depth: 1.2, cornerRadius: 0.15), materials: [M.blackOxide])
        notch.position = [0, -0.05, Self.lidR - 0.1]
        lid.addChild(notch)

        // 4 颗后盖螺丝（45°、135°、225°、315°）
        for k in 0..<4 {
            let a = Float.pi / 4 + Float(k) * .pi / 2
            let home = SIMD3<Float>(cos(a) * Self.lidScrewR, Self.caseTop + t - 0.05, -sin(a) * Self.lidScrewR)
            // 螺丝孔（深色）
            let hole = lathe([(0, 0), (1.45, 0), (1.45, 0.06), (0, 0.06)], M.blackOxide, seg: 32)
            // 孔属于后盖（随后盖一起掀起）。后盖坐标系原点在 watch 的 (0, caseTop, 0)
            hole.position = SIMD3(home.x, t - 0.08, home.z)
            lid.addChild(hole)
            let screw = Entity()
            screw.addChild(screwHead(radius: 1.35, height: 0.95, material: M.steelPolished, y: 0))
            // 螺杆（拧出来以后能看到）
            let shank = ModelEntity(mesh: .generateCylinder(height: 2.4, radius: 0.7), materials: [M.steelBrushedLinear])
            shank.position = [0, -1.2, 0]
            screw.addChild(shank)
            screw.position = home
            screw.orientation = simd_quatf(angle: Float(k) * 0.9 + 0.3, axis: [0, 1, 0])
            watch.addChild(screw)
            screws.append(screw)
            screwHomes.append(home)
        }
    }

    // MARK: 工具

    private func buildTools() {
        // 螺丝刀：深色握柄 + 可转的顶帽 + 钢杆。原点在刀尖，杆沿 +y。
        root.addChild(screwdriver)
        driverBlade.addChild(lathe([(0, 0), (0.9, 0), (0.9, 0.6), (1.0, 2.0), (1.0, 34), (0, 34)], M.steelPolished, seg: 32, smooth: 0.4))
        let handle = lathe([(0, 34), (3.6, 34), (4.2, 36), (4.4, 70), (4.0, 76), (0, 76)], M.handlePlastic, seg: 48, smooth: 0.35)
        driverBlade.addChild(handle)
        for k in 0..<8 {
            let a = Float(k) / 8 * 2 * .pi
            let groove = ModelEntity(mesh: .generateBox(width: 0.5, height: 30, depth: 0.5), materials: [M.steelDark])
            groove.position = [cos(a) * 4.3, 53, -sin(a) * 4.3]
            driverBlade.addChild(groove)
        }
        let capTop = lathe([(0, 76), (3.4, 76), (3.4, 80), (3.0, 81), (0, 81)], M.steelBrushedLinear, seg: 48)
        driverBlade.addChild(capTop)
        screwdriver.addChild(driverBlade)
        parkScrewdriver()

        // 撬刀：扁钢刀身 + 木柄。原点在刀尖，刀身沿 -z（朝表心），柄朝 +z（朝镜头）
        root.addChild(knife)
        let blade = ModelEntity(mesh: .generateBox(width: 5.0, height: 0.5, depth: 16, cornerRadius: 0.2), materials: [M.steelPolished])
        blade.position = [0, 0, 7.5]
        knife.addChild(blade)
        let tip = ModelEntity(mesh: .generateBox(width: 4.2, height: 0.25, depth: 2.2, cornerRadius: 0.1), materials: [M.steelPolished])
        tip.position = [0, 0, -0.6]
        knife.addChild(tip)
        let kh = ModelEntity(mesh: .generateBox(width: 8, height: 7, depth: 48, cornerRadius: 3.2), materials: [M.handleWood])
        kh.position = [0, 0.8, 38]
        knife.addChild(kh)
        let ferrule = ModelEntity(mesh: .generateBox(width: 8.4, height: 7.4, depth: 4, cornerRadius: 2.2), materials: [M.brass])
        ferrule.position = [0, 0.8, 15]
        knife.addChild(ferrule)
        parkKnife()
    }

    func parkScrewdriver() {
        // 平放在垫布右侧
        screwdriver.position = driverRest + [0, 4.4, 0]
        screwdriver.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]) * simd_quatf(angle: 0.3, axis: [1, 0, 0])
        driverBlade.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
    }

    func parkKnife() {
        knife.position = knifeRest + [0, 0.5, 0]
        knife.orientation = simd_quatf(angle: -0.6, axis: [0, 1, 0])
    }

    /// 撬刀插在缺口里时的姿态。lever 0…1 是往下压柄的程度。
    func knifeInNotch(lever: Float) -> (SIMD3<Float>, simd_quatf) {
        let tipPos = SIMD3<Float>(0, Self.caseTop + 0.1, Self.lidR + 0.2)
        let tilt = 0.32 - 0.24 * lever   // 柄翘起的角度，往下压时变小（刀尖撬起后盖）
        let q = simd_quatf(angle: -tilt, axis: [1, 0, 0])
        return (tipPos, q)
    }
}
