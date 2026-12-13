import Foundation
import RealityKit
import simd

/// 程序化建模工具：旋转体（车床件）、网格曲面、星形挤出、带状物。
/// 所有尺寸单位是毫米，世界根节点再缩放到米。
struct MeshBuilder {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var uvs: [SIMD2<Float>] = []
    var indices: [UInt32] = []

    /// 如果真机上看到模型「里外翻了」（只看得到背面），把这个改成 true。
    static var flipWinding = false

    @discardableResult
    mutating func vertex(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ uv: SIMD2<Float>) -> UInt32 {
        positions.append(p)
        normals.append(simd_length(n) > 0 ? simd_normalize(n) : SIMD3(0, 1, 0))
        uvs.append(uv)
        return UInt32(positions.count - 1)
    }

    /// 加一个三角形，自动按法线方向决定绕序（逆时针为正面）。
    mutating func tri(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        let pa = positions[Int(a)], pb = positions[Int(b)], pc = positions[Int(c)]
        let g = simd_cross(pb - pa, pc - pa)
        if simd_length_squared(g) < 1e-14 { return }
        let want = normals[Int(a)] + normals[Int(b)] + normals[Int(c)]
        var ccw = simd_dot(g, want) >= 0
        if Self.flipWinding { ccw.toggle() }
        if ccw { indices += [a, b, c] } else { indices += [a, c, b] }
    }

    mutating func quad(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
        tri(a, b, c)
        tri(a, c, d)
    }

    @MainActor
    func resource(name: String = "mesh") throws -> MeshResource {
        var d = MeshDescriptor(name: name)
        d.positions = MeshBuffers.Positions(positions)
        d.normals = MeshBuffers.Normals(normals)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        d.primitives = .triangles(indices)
        return try MeshResource.generate(from: [d])
    }
}

enum UVMode {
    /// u 绕一圈 0…1，v 沿轮廓 0…1（适合车削纹）
    case cylindrical
    /// 俯视平面投影，size 为贴图覆盖的毫米宽度，中心在 center
    case planar(size: Float, center: SIMD2<Float> = .zero)
}

enum MeshKit {
    /// 旋转体。profile 是 (半径, 高度) 点列，**按截面逆时针走**：
    /// 从底部靠轴处向外，沿外壁往上，再沿顶面往里。夹角小于 smoothAngle 的相邻边共享法线。
    static func lathe(_ profile: [SIMD2<Float>], segments: Int = 96, uv: UVMode = .cylindrical,
                      smoothAngle: Float = 0.5, arc: ClosedRange<Float> = 0...(2 * .pi)) -> MeshBuilder {
        var b = MeshBuilder()
        let n = profile.count
        guard n >= 2 else { return b }
        // 每条边的 2D 法线：方向 (dr, dy) 的右侧 (dy, -dr)
        var edgeN: [SIMD2<Float>] = []
        var lengths: [Float] = [0]
        for i in 0..<(n - 1) {
            let d = profile[i + 1] - profile[i]
            let len = simd_length(d)
            edgeN.append(len > 0 ? SIMD2(d.y, -d.x) / len : SIMD2(0, 1))
            lengths.append(lengths.last! + len)
        }
        let total = max(lengths.last!, 1e-6)
        let full = abs(arc.upperBound - arc.lowerBound - 2 * .pi) < 1e-4
        for i in 0..<(n - 1) {
            // 本边两端点的法线（必要时与相邻边平滑）
            func endNormal(_ atStart: Bool) -> SIMD2<Float> {
                let me = edgeN[i]
                let j = atStart ? i - 1 : i + 1
                guard j >= 0, j < edgeN.count else { return me }
                let other = edgeN[j]
                let ang = acos(max(-1, min(1, simd_dot(me, other))))
                return ang < smoothAngle ? simd_normalize(me + other) : me
            }
            let n0 = endNormal(true), n1 = endNormal(false)
            let p0 = profile[i], p1 = profile[i + 1]
            var ring0: [UInt32] = [], ring1: [UInt32] = []
            for s in 0...segments {
                let t = Float(s) / Float(segments)
                let th = arc.lowerBound + (arc.upperBound - arc.lowerBound) * t
                let c = cos(th), sn = sin(th)
                func pos(_ p: SIMD2<Float>) -> SIMD3<Float> { SIMD3(p.x * c, p.y, -p.x * sn) }
                func nor(_ q: SIMD2<Float>) -> SIMD3<Float> { SIMD3(q.x * c, q.y, -q.x * sn) }
                func tex(_ p: SIMD2<Float>, _ v: Float) -> SIMD2<Float> {
                    switch uv {
                    case .cylindrical: return SIMD2(t, v)
                    case let .planar(size, center):
                        let w = pos(p)
                        return SIMD2((w.x - center.x) / size + 0.5, (w.z - center.y) / size + 0.5)
                    }
                }
                ring0.append(b.vertex(pos(p0), nor(n0), tex(p0, lengths[i] / total)))
                ring1.append(b.vertex(pos(p1), nor(n1), tex(p1, lengths[i + 1] / total)))
            }
            for s in 0..<segments {
                b.quad(ring0[s], ring0[s + 1], ring1[s + 1], ring1[s])
            }
            _ = full
        }
        return b
    }

    /// 参数曲面网格：f(u, v) → 点，u、v ∈ [0,1]。法线用差分求，outward 给出大致朝外方向以定朝向。
    static func grid(nu: Int, nv: Int, wrapU: Bool = true,
                     outward: (SIMD3<Float>) -> SIMD3<Float>,
                     uv: ((Float, Float, SIMD3<Float>) -> SIMD2<Float>)? = nil,
                     _ f: (Float, Float) -> SIMD3<Float>) -> MeshBuilder {
        var b = MeshBuilder()
        let eps: Float = 1e-3
        var idx = [[UInt32]](repeating: [], count: nu + 1)
        for i in 0...nu {
            let u = Float(i) / Float(nu)
            for j in 0...nv {
                let v = Float(j) / Float(nv)
                let p = f(u, v)
                let du = f(min(1, u + eps), v) - f(max(0, u - eps), v)
                let dv = f(u, min(1, v + eps)) - f(u, max(0, v - eps))
                var n = simd_cross(du, dv)
                if simd_length_squared(n) < 1e-14 { n = outward(p) }
                if simd_dot(n, outward(p)) < 0 { n = -n }
                let t = uv?(u, v, p) ?? SIMD2(u, v)
                idx[i].append(b.vertex(p, n, t))
            }
        }
        for i in 0..<nu {
            for j in 0..<nv {
                b.quad(idx[i][j], idx[i + 1][j], idx[i + 1][j + 1], idx[i][j + 1])
            }
        }
        _ = wrapU
        return b
    }

    /// 星形轮廓的平板（齿轮、夹板、表耳等）：outline 给出从中心出发的轮廓点（须对中心呈星形），
    /// 在 y0…y1 之间挤出，顶面带小倒角（抛光斜边）。
    static func slab(outline: [SIMD2<Float>], center: SIMD2<Float> = .zero, y0: Float, y1: Float,
                     bevel: Float = 0.12, uvSize: Float = 40, uvCenter: SIMD2<Float> = .zero) -> MeshBuilder {
        var b = MeshBuilder()
        let n = outline.count
        guard n >= 3 else { return b }
        func uvOf(_ p: SIMD2<Float>) -> SIMD2<Float> { (p - uvCenter) / uvSize + SIMD2(0.5, 0.5) }
        // 倒角：顶面轮廓向中心缩进 bevel
        let inset: [SIMD2<Float>] = outline.map { p in
            let d = p - center
            let l = simd_length(d)
            return l > bevel * 2 ? center + d * ((l - bevel) / l) : p
        }
        let top = y1, mid = y1 - bevel
        // 顶面扇形
        let c = b.vertex(SIMD3(center.x, top, center.y), SIMD3(0, 1, 0), uvOf(center))
        var ring: [UInt32] = []
        for p in inset { ring.append(b.vertex(SIMD3(p.x, top, p.y), SIMD3(0, 1, 0), uvOf(p))) }
        for i in 0..<n { b.tri(c, ring[i], ring[(i + 1) % n]) }
        // 底面
        let cb = b.vertex(SIMD3(center.x, y0, center.y), SIMD3(0, -1, 0), uvOf(center))
        var ringB: [UInt32] = []
        for p in outline { ringB.append(b.vertex(SIMD3(p.x, y0, p.y), SIMD3(0, -1, 0), uvOf(p))) }
        for i in 0..<n { b.tri(cb, ringB[(i + 1) % n], ringB[i]) }
        // 侧面和倒角：每条边单独法线（锐边）
        for i in 0..<n {
            let a = outline[i], bb = outline[(i + 1) % n]
            let ia = inset[i], ib = inset[(i + 1) % n]
            let e = bb - a
            let len = simd_length(e)
            guard len > 1e-5 else { continue }
            var side = SIMD2(e.y, -e.x) / len
            if simd_dot(side, (a + bb) / 2 - center) < 0 { side = -side }
            let sn = SIMD3(side.x, 0, side.y)
            let u0 = Float(i) / Float(n), u1 = Float(i + 1) / Float(n)
            let s0 = b.vertex(SIMD3(a.x, y0, a.y), sn, SIMD2(u0, 0))
            let s1 = b.vertex(SIMD3(bb.x, y0, bb.y), sn, SIMD2(u1, 0))
            let s2 = b.vertex(SIMD3(bb.x, mid, bb.y), sn, SIMD2(u1, 1))
            let s3 = b.vertex(SIMD3(a.x, mid, a.y), sn, SIMD2(u0, 1))
            b.quad(s0, s1, s2, s3)
            if bevel > 0 {
                let bn = simd_normalize(SIMD3(side.x, 1, side.y))
                let t0 = b.vertex(SIMD3(a.x, mid, a.y), bn, uvOf(a))
                let t1 = b.vertex(SIMD3(bb.x, mid, bb.y), bn, uvOf(bb))
                let t2 = b.vertex(SIMD3(ib.x, top, ib.y), bn, uvOf(ib))
                let t3 = b.vertex(SIMD3(ia.x, top, ia.y), bn, uvOf(ia))
                b.quad(t0, t1, t2, t3)
            }
        }
        return b
    }

    /// 用半径函数生成星形轮廓。
    static func outline(center: SIMD2<Float> = .zero, count: Int, radius: (Float) -> Float) -> [SIMD2<Float>] {
        (0..<count).map { i in
            let a = Float(i) / Float(count) * 2 * .pi
            return center + SIMD2(cos(a), -sin(a)) * radius(a)
        }
    }

    /// 平面螺旋带（游丝）。
    static func spiral(turns: Float, r0: Float, r1: Float, width: Float, y: Float, steps: Int = 600) -> MeshBuilder {
        var b = MeshBuilder()
        var prev: (UInt32, UInt32, UInt32, UInt32)?
        for s in 0...steps {
            let t = Float(s) / Float(steps)
            let a = t * turns * 2 * .pi
            let r = r0 + (r1 - r0) * t
            let dir = SIMD2(cos(a), -sin(a))
            let pIn = dir * (r - 0.03), pOut = dir * (r + 0.03)
            let up = SIMD3<Float>(0, 1, 0)
            let v0 = b.vertex(SIMD3(pIn.x, y, pIn.y), up, SIMD2(t, 0))
            let v1 = b.vertex(SIMD3(pOut.x, y, pOut.y), up, SIMD2(t, 1))
            let out = SIMD3(dir.x, 0, dir.y)
            let v2 = b.vertex(SIMD3(pOut.x, y - width, pOut.y), out, SIMD2(t, 1))
            let v3 = b.vertex(SIMD3(pOut.x, y, pOut.y), out, SIMD2(t, 0))
            if let p = prev {
                b.quad(p.0, p.1, v1, v0)
                b.quad(p.3, p.2, v2, v3)
            }
            prev = (v0, v1, v2, v3)
        }
        return b
    }
}
