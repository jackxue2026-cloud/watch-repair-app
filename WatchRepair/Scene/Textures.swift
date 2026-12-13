import CoreGraphics
import Foundation
import RealityKit
import UIKit

/// 程序化贴图：全部用代码画，不需要任何图片素材。
enum Textures {
    struct RNG {
        var s: UInt64
        mutating func next() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double((s >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)
        }
        mutating func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
    }

    static func image(_ w: Int, _ h: Int, gray: Bool = false, _ draw: (CGContext, CGFloat, CGFloat) -> Void) -> CGImage {
        let cs = gray ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()
        let info = gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: info)!
        draw(ctx, CGFloat(w), CGFloat(h))
        return ctx.makeImage()!
    }

    @MainActor
    static func texture(_ img: CGImage, semantic: TextureResource.Semantic) -> TextureResource? {
        try? TextureResource.generate(from: img, options: .init(semantic: semantic))
    }

    // MARK: 工作台：深色胡桃木

    static func walnut(size: Int = 2048) -> CGImage {
        image(size, size) { g, w, h in
            var rng = RNG(s: 7)
            g.setFillColor(UIColor(red: 0.20, green: 0.12, blue: 0.075, alpha: 1).cgColor)
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // 木纹：沿 x 方向的起伏长线，深浅交替
            for i in 0..<900 {
                let y0 = rng.r(0, Double(h))
                let amp = rng.r(2, 18), freq = rng.r(0.002, 0.006), ph = rng.r(0, 6.28)
                let dark = i % 3 != 0
                let a = rng.r(0.05, 0.22)
                g.setStrokeColor(dark ? UIColor(red: 0.07, green: 0.04, blue: 0.02, alpha: a).cgColor
                                      : UIColor(red: 0.42, green: 0.27, blue: 0.16, alpha: a * 0.6).cgColor)
                g.setLineWidth(CGFloat(rng.r(0.6, dark ? 4 : 2.5)))
                g.beginPath()
                var x: CGFloat = 0
                g.move(to: CGPoint(x: 0, y: y0))
                while x <= w {
                    let y = y0 + amp * sin(Double(x) * freq + ph) + 3 * sin(Double(x) * freq * 5.3 + ph * 2)
                    g.addLine(to: CGPoint(x: x, y: CGFloat(y)))
                    x += 12
                }
                g.strokePath()
            }
            // 细小的孔隙
            for _ in 0..<5000 {
                g.setFillColor(UIColor(white: 0, alpha: rng.r(0.1, 0.35)).cgColor)
                g.fill(CGRect(x: rng.r(0, Double(w)), y: rng.r(0, Double(h)), width: rng.r(2, 9), height: 1))
            }
        }
    }

    /// 木头的粗糙度：油蜡面，局部磨亮
    static func walnutRoughness(size: Int = 512) -> CGImage {
        image(size, size, gray: true) { g, w, h in
            var rng = RNG(s: 9)
            g.setFillColor(gray: 0.55, alpha: 1)
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for _ in 0..<400 {
                g.setFillColor(gray: CGFloat(rng.r(0.3, 0.75)), alpha: 0.25)
                let r = rng.r(10, 80)
                g.fillEllipse(in: CGRect(x: rng.r(0, Double(w)), y: rng.r(0, Double(h)), width: r * 3, height: r))
            }
        }
    }

    // MARK: 修表垫布：墨绿色细绒

    static func matCloth(size: Int = 1024) -> CGImage {
        image(size, size) { g, w, h in
            var rng = RNG(s: 3)
            g.setFillColor(UIColor(red: 0.10, green: 0.25, blue: 0.19, alpha: 1).cgColor)
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for _ in 0..<60000 {
                let v = rng.r(-0.05, 0.05)
                g.setFillColor(UIColor(red: 0.10 + v, green: 0.25 + v * 1.4, blue: 0.19 + v, alpha: 0.6).cgColor)
                g.fill(CGRect(x: rng.r(0, Double(w)), y: rng.r(0, Double(h)), width: 2, height: 2))
            }
            // 使用痕迹：几块轻微的压痕和磨白
            for _ in 0..<14 {
                g.setFillColor(UIColor(white: 1, alpha: rng.r(0.015, 0.04)).cgColor)
                let r = rng.r(40, 200)
                g.fillEllipse(in: CGRect(x: rng.r(0, Double(w)), y: rng.r(0, Double(h)), width: r, height: r * rng.r(0.5, 1.2)))
            }
        }
    }

    // MARK: 金属表面处理（作为粗糙度贴图，0 = 镜面，1 = 粗糙）

    /// 圆周拉丝：后盖、表壳顶面（平面投影 UV）
    static func circularBrush(size: Int = 1024, base: Double = 0.32, spread: Double = 0.22, seed: UInt64 = 11) -> CGImage {
        image(size, size, gray: true) { g, w, h in
            var rng = RNG(s: seed)
            g.setFillColor(gray: CGFloat(base), alpha: 1)
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let c = CGPoint(x: w / 2, y: h / 2)
            var r: CGFloat = 1
            while r < w * 0.72 {
                g.setStrokeColor(gray: CGFloat(base + rng.r(-spread, spread)), alpha: 1)
                g.setLineWidth(CGFloat(rng.r(0.6, 2.2)))
                g.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                r += CGFloat(rng.r(0.8, 2.2))
            }
            // 几道使用划痕
            for _ in 0..<26 {
                g.setStrokeColor(gray: CGFloat(rng.r(0.55, 0.85)), alpha: 0.8)
                g.setLineWidth(CGFloat(rng.r(0.5, 1.4)))
                let x = rng.r(0, Double(w)), y = rng.r(0, Double(h)), a = rng.r(0, 6.28), l = rng.r(30, 220)
                g.move(to: CGPoint(x: x, y: y))
                g.addQuadCurve(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l),
                               control: CGPoint(x: x + rng.r(-40, 40), y: y + rng.r(-40, 40)))
                g.strokePath()
            }
        }
    }

    /// 直线拉丝：表耳、工具
    static func linearBrush(size: Int = 512, base: Double = 0.35, seed: UInt64 = 5) -> CGImage {
        image(size, size, gray: true) { g, w, h in
            var rng = RNG(s: seed)
            var y: CGFloat = 0
            while y < h {
                g.setFillColor(gray: CGFloat(base + rng.r(-0.18, 0.18)), alpha: 1)
                let t = CGFloat(rng.r(1, 3))
                g.fill(CGRect(x: 0, y: y, width: w, height: t))
                y += t
            }
        }
    }

    /// 日内瓦波纹（Côtes de Genève）：夹板上斜向的宽条纹。返回 (颜色, 粗糙度)。
    static func genevaStripes(size: Int = 1024, dirty: Double = 0.35) -> (CGImage, CGImage) {
        let stripe: CGFloat = 52
        let color = image(size, size) { g, w, h in
            var rng = RNG(s: 21)
            g.translateBy(x: w / 2, y: h / 2)
            g.rotate(by: -0.5)
            var x = -w
            let cs = CGColorSpaceCreateDeviceRGB()
            while x < w {
                let grad = CGGradient(colorsSpace: cs, colors: [
                    UIColor(white: 0.72, alpha: 1).cgColor,
                    UIColor(white: 0.97, alpha: 1).cgColor,
                    UIColor(white: 0.70, alpha: 1).cgColor,
                ] as CFArray, locations: [0, 0.5, 1])!
                g.saveGState()
                g.clip(to: CGRect(x: x, y: -h, width: stripe, height: 2 * h))
                g.drawLinearGradient(grad, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + stripe, y: 0), options: [])
                g.restoreGState()
                x += stripe
            }
            g.rotate(by: 0.5)
            g.translateBy(x: -w / 2, y: -h / 2)
            // 旧表：氧化发黄和油渍
            for _ in 0..<Int(40 * dirty) {
                g.setFillColor(UIColor(red: 0.55, green: 0.45, blue: 0.2, alpha: CGFloat(rng.r(0.04, 0.12) * dirty * 2)).cgColor)
                let r = rng.r(30, 180)
                g.fillEllipse(in: CGRect(x: rng.r(0, Double(w)), y: rng.r(0, Double(h)), width: r, height: r * rng.r(0.6, 1.3)))
            }
            for _ in 0..<Int(3000 * dirty) {
                g.setFillColor(UIColor(white: rng.r(0.2, 0.5), alpha: 0.35).cgColor)
                let s = rng.r(1, 3)
                g.fill(CGRect(x: rng.r(0, Double(w)), y: rng.r(0, Double(h)), width: s, height: s))
            }
        }
        let rough = image(size / 2, size / 2, gray: true) { g, w, h in
            g.translateBy(x: w / 2, y: h / 2)
            g.rotate(by: -0.5)
            var x = -w
            let cs = CGColorSpaceCreateDeviceGray()
            while x < w {
                let grad = CGGradient(colorSpace: cs, colorComponents: [0.42, 1, 0.12, 1, 0.42, 1], locations: [0, 0.5, 1], count: 3)!
                g.saveGState()
                g.clip(to: CGRect(x: x, y: -h, width: stripe / 2, height: 2 * h))
                g.drawLinearGradient(grad, start: CGPoint(x: x, y: 0), end: CGPoint(x: x + stripe / 2, y: 0), options: [])
                g.restoreGState()
                x += stripe / 2
            }
        }
        return (color, rough)
    }

    /// 珍珠纹（Perlage）：底板上一圈圈重叠的小圆斑，作为粗糙度
    static func perlage(size: Int = 1024) -> CGImage {
        image(size, size, gray: true) { g, w, h in
            g.setFillColor(gray: 0.5, alpha: 1)
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let step: CGFloat = 22, r: CGFloat = 17
            let cs = CGColorSpaceCreateDeviceGray()
            let grad = CGGradient(colorSpace: cs, colorComponents: [0.15, 1, 0.55, 1, 0.3, 1], locations: [0, 0.7, 1], count: 3)!
            var y: CGFloat = 0, row = 0
            while y < h + step {
                var x: CGFloat = row % 2 == 0 ? 0 : step / 2
                while x < w + step {
                    g.drawRadialGradient(grad, startCenter: CGPoint(x: x - 4, y: y - 4), startRadius: 0,
                                         endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
                    x += step
                }
                y += step * 0.8
                row += 1
            }
        }
    }

    // MARK: 环境光（IBL）：暗房间 + 左上方暖色台灯 + 右侧窗户的冷光

    static func environment(width: Int = 1024) -> CGImage {
        let h = width / 2
        return image(width, h) { g, w, h in
            let cs = CGColorSpaceCreateDeviceRGB()
            // 上暗下稍亮（桌面反光），整体偏暖
            let bg = CGGradient(colorsSpace: cs, colors: [
                UIColor(red: 0.05, green: 0.045, blue: 0.04, alpha: 1).cgColor,
                UIColor(red: 0.11, green: 0.09, blue: 0.07, alpha: 1).cgColor,
                UIColor(red: 0.20, green: 0.13, blue: 0.08, alpha: 1).cgColor,
            ] as CFArray, locations: [0, 0.5, 1])!
            g.drawLinearGradient(bg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: h), options: [])
            func blob(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UIColor) {
                let grad = CGGradient(colorsSpace: cs, colors: [c.cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
                g.drawRadialGradient(grad, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
            }
            // 台灯（左上，很亮的暖白）
            blob(w * 0.30, h * 0.22, w * 0.10, UIColor(red: 1, green: 0.86, blue: 0.62, alpha: 1))
            blob(w * 0.30, h * 0.22, w * 0.025, UIColor(white: 1, alpha: 1))
            // 窗户（右侧，柔和的冷光条）
            g.setFillColor(UIColor(red: 0.45, green: 0.55, blue: 0.68, alpha: 0.55).cgColor)
            g.fill(CGRect(x: w * 0.68, y: h * 0.28, width: w * 0.12, height: h * 0.22))
            // 天花板一点反光
            blob(w * 0.55, h * 0.05, w * 0.3, UIColor(red: 0.35, green: 0.3, blue: 0.25, alpha: 0.5))
        }
    }

    // MARK: 后盖刻字（「STAINLESS STEEL · WATER RESISTANT」这类老表后盖常见字样）

    static func caseBackEngraving(size: Int = 1024) -> CGImage {
        image(size, size) { g, w, h in
            g.setFillColor(UIColor.white.cgColor)
            g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let c = CGPoint(x: w / 2, y: h / 2)
            // 同心细环
            g.setStrokeColor(UIColor(white: 0.55, alpha: 1).cgColor)
            g.setLineWidth(3)
            g.strokeEllipse(in: CGRect(x: c.x - w * 0.36, y: c.y - w * 0.36, width: w * 0.72, height: w * 0.72))
            // 环形文字
            let text = "STAINLESS STEEL  ·  WATER RESISTANT  ·  SWISS MOVEMENT  ·  17 JEWELS  ·  "
            let font = UIFont.systemFont(ofSize: w * 0.028, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(white: 0.45, alpha: 1), .kern: 2.0]
            UIGraphicsPushContext(g)
            g.saveGState()
            g.translateBy(x: 0, y: h)
            g.scaleBy(x: 1, y: -1)
            let radius = w * 0.31
            let chars = Array(text)
            for (i, ch) in chars.enumerated() {
                let a = CGFloat(i) / CGFloat(chars.count) * 2 * .pi
                g.saveGState()
                g.translateBy(x: c.x, y: c.y)
                g.rotate(by: a)
                g.translateBy(x: 0, y: -radius)
                let s = String(ch) as NSString
                let sz = s.size(withAttributes: attrs)
                s.draw(at: CGPoint(x: -sz.width / 2, y: -sz.height / 2), withAttributes: attrs)
                g.restoreGState()
            }
            g.restoreGState()
            UIGraphicsPopContext()
        }
    }
}
