import RealityKit
import UIKit

/// 画面调参集中放这里（灯光、材质）。Claude 根据 Jack 的截图反馈来改。
enum Look {
    /// 台灯（聚光灯）强度，流明
    static var lampLumens: Float = 26_000
    static var lampColor = UIColor(red: 1.0, green: 0.84, blue: 0.64, alpha: 1)
    /// 补光（平行光，无阴影）强度，勒克斯
    static var fillLux: Float = 900
    /// 环境反射强度（指数，0 为默认）
    static var iblExponent: Float = 0.6
    /// 后盖刻字如果在截图里是镜像的，改成 true
    static var flipEngravingV = false
}

@MainActor
final class Materials {
    let steelPolished: PhysicallyBasedMaterial
    let steelBrushedCircular: PhysicallyBasedMaterial
    let steelBrushedLinear: PhysicallyBasedMaterial
    let caseBack: PhysicallyBasedMaterial
    let steelDark: PhysicallyBasedMaterial
    let rhodiumBridge: PhysicallyBasedMaterial
    let mainPlate: PhysicallyBasedMaterial
    let gold: PhysicallyBasedMaterial
    let brass: PhysicallyBasedMaterial
    let ruby: PhysicallyBasedMaterial
    let blued: PhysicallyBasedMaterial
    let rubber: PhysicallyBasedMaterial
    let walnut: PhysicallyBasedMaterial
    let cloth: PhysicallyBasedMaterial
    let handleWood: PhysicallyBasedMaterial
    let handlePlastic: PhysicallyBasedMaterial
    let blackOxide: PhysicallyBasedMaterial

    static func pbr(_ color: UIColor, metallic: Float, roughness: Float) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: color)
        m.metallic = .init(floatLiteral: metallic)
        m.roughness = .init(floatLiteral: roughness)
        m.faceCulling = .none
        return m
    }

    init() {
        let circ = Textures.texture(Textures.circularBrush(), semantic: .raw)
        let lin = Textures.texture(Textures.linearBrush(), semantic: .raw)
        let (gen, genR) = Textures.genevaStripes()
        let genC = Textures.texture(gen, semantic: .color)
        let genRough = Textures.texture(genR, semantic: .raw)
        let perl = Textures.texture(Textures.perlage(), semantic: .raw)
        let engr = Textures.texture(Textures.caseBackEngraving(), semantic: .color)

        let steel = UIColor(red: 0.86, green: 0.87, blue: 0.88, alpha: 1)

        steelPolished = Self.pbr(steel, metallic: 1, roughness: 0.08)

        var cb = Self.pbr(steel, metallic: 1, roughness: 0.3)
        if let circ { cb.roughness = .init(scale: 0.9, texture: .init(circ)) }
        steelBrushedCircular = cb

        var cbk = cb
        if let engr { cbk.baseColor = .init(tint: steel, texture: .init(engr)) }
        caseBack = cbk

        var lb = Self.pbr(steel, metallic: 1, roughness: 0.32)
        if let lin { lb.roughness = .init(scale: 0.95, texture: .init(lin)) }
        steelBrushedLinear = lb

        steelDark = Self.pbr(UIColor(white: 0.18, alpha: 1), metallic: 1, roughness: 0.45)

        var rb = Self.pbr(UIColor(red: 0.88, green: 0.89, blue: 0.9, alpha: 1), metallic: 1, roughness: 0.28)
        if let genC { rb.baseColor = .init(tint: .white, texture: .init(genC)) }
        if let genRough { rb.roughness = .init(scale: 0.55, texture: .init(genRough)) }
        rhodiumBridge = rb

        var mp = Self.pbr(UIColor(red: 0.8, green: 0.8, blue: 0.79, alpha: 1), metallic: 1, roughness: 0.4)
        if let perl { mp.roughness = .init(scale: 0.8, texture: .init(perl)) }
        mainPlate = mp

        gold = Self.pbr(UIColor(red: 0.93, green: 0.76, blue: 0.47, alpha: 1), metallic: 1, roughness: 0.18)
        brass = Self.pbr(UIColor(red: 0.78, green: 0.62, blue: 0.38, alpha: 1), metallic: 1, roughness: 0.38)

        var rubyM = Self.pbr(UIColor(red: 0.62, green: 0.03, blue: 0.12, alpha: 1), metallic: 0, roughness: 0.05)
        rubyM.clearcoat = .init(floatLiteral: 1)
        rubyM.clearcoatRoughness = .init(floatLiteral: 0.02)
        rubyM.emissiveColor = .init(color: UIColor(red: 0.25, green: 0, blue: 0.03, alpha: 1))
        ruby = rubyM

        var bl = Self.pbr(UIColor(red: 0.12, green: 0.22, blue: 0.58, alpha: 1), metallic: 0.85, roughness: 0.18)
        bl.clearcoat = .init(floatLiteral: 0.7)
        blued = bl

        rubber = Self.pbr(UIColor(white: 0.06, alpha: 1), metallic: 0, roughness: 0.8)
        blackOxide = Self.pbr(UIColor(white: 0.05, alpha: 1), metallic: 0.6, roughness: 0.5)

        var wd = Self.pbr(.white, metallic: 0, roughness: 0.55)
        if let t = Textures.texture(Textures.walnut(), semantic: .color) { wd.baseColor = .init(tint: .white, texture: .init(t)) }
        if let r = Textures.texture(Textures.walnutRoughness(), semantic: .raw) { wd.roughness = .init(scale: 0.7, texture: .init(r)) }
        wd.clearcoat = .init(floatLiteral: 0.25)
        wd.clearcoatRoughness = .init(floatLiteral: 0.35)
        walnut = wd

        var cl = Self.pbr(.white, metallic: 0, roughness: 0.95)
        if let t = Textures.texture(Textures.matCloth(), semantic: .color) { cl.baseColor = .init(tint: .white, texture: .init(t)) }
        cloth = cl

        handleWood = Self.pbr(UIColor(red: 0.42, green: 0.24, blue: 0.12, alpha: 1), metallic: 0, roughness: 0.42)
        handlePlastic = Self.pbr(UIColor(red: 0.08, green: 0.09, blue: 0.1, alpha: 1), metallic: 0, roughness: 0.35)
    }
}
