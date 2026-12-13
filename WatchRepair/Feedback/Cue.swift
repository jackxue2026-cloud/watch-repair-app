import Foundation

/// 一个「反馈事件」：同一时刻的一声真实录音 + 一组震动。
/// 声音和震动永远一起定义、一起触发，保证同步（见 FeedbackEngine）。
public struct Cue: Equatable {
    public struct Hit: Equatable {
        /// 相对开始的时间（秒）
        public var time: Double = 0
        /// 0…1
        public var intensity: Float
        /// 0…1，越大越「脆」，越小越「闷」
        public var sharpness: Float
        /// > 0 表示一段持续震动（秒），0 表示一下瞬时震动
        public var duration: Double = 0

        public init(time: Double = 0, intensity: Float, sharpness: Float, duration: Double = 0) {
            self.time = time
            self.intensity = intensity
            self.sharpness = sharpness
            self.duration = duration
        }
    }

    public struct Sound: Equatable {
        /// 候选录音（随机挑一个，避免机械重复）
        public var names: [String]
        public var volume: Float
        /// -1…1，0 为原调
        public var pitch: Float
        public var time: Double = 0

        public init(_ names: [String], volume: Float, pitch: Float = 0, time: Double = 0) {
            self.names = names
            self.volume = volume
            self.pitch = pitch
            self.time = time
        }
    }

    public var name: String
    public var sounds: [Sound]
    public var hits: [Hit]

    public init(_ name: String, sounds: [Sound], hits: [Hit]) {
        self.name = name
        self.sounds = sounds
        self.hits = hits
    }
}

/// 录音文件名（在 Resources/Sounds 里，来源见 docs/SOUND_CREDITS.md）。
enum SFX {
    static let screw = ["screw0", "screw2", "screw3"]
    static let wind = ["wind0", "wind1", "wind2", "wind3", "wind4", "wind5"]
    static let snap = ["snap0", "snap1", "snap2", "snap3"]
    static let clink = ["clink1", "clink2", "clink3", "clink4"]
    static let tick = ["tick0", "tick1", "tick2", "tick3"]
    static let tickMuffled = ["tickw0", "tickw1", "tickw2", "tickw3"]
    static let drop = ["drop"]
    static let brush = ["brush"]

    static var all: [String] { screw + wind + snap + clink + tick + tickMuffled + drop + brush }
}

/// 所有反馈事件的定义。手感调参主要改这里（和 Mechanics 里的 Tuning）。
public enum Cues {
    private static func f(_ x: Double) -> Float { Float(x) }

    // MARK: 拧螺丝

    /// 憋劲：细碎的金属摩擦 + 发涩的小颗粒震动，劲越大越明显
    public static func strainGrain(_ level: Double) -> Cue {
        Cue("strainGrain",
            sounds: [.init(SFX.screw, volume: f(0.10 + 0.18 * level), pitch: f(-0.35 + 0.1 * level))],
            hits: [.init(intensity: f(0.22 + 0.45 * level), sharpness: 0.28)])
    }

    /// 起拧瞬间「咯」：最重的一下，带一点闷的余震
    public static let breakaway = Cue("breakaway",
        sounds: [.init(SFX.snap, volume: 0.95, pitch: -0.45),
                 .init(SFX.screw, volume: 0.35, pitch: -0.2, time: 0.012)],
        hits: [.init(intensity: 1.0, sharpness: 0.5),
               .init(time: 0.004, intensity: 0.55, sharpness: 0.12, duration: 0.07)])

    /// 螺纹每转一小段的细响，越往外越轻
    public static func threadTick(_ progress: Double) -> Cue {
        Cue("threadTick",
            sounds: [.init(SFX.wind, volume: f(0.32 - 0.14 * progress), pitch: 0.35)],
            hits: [.init(intensity: f(0.34 - 0.16 * progress), sharpness: 0.82)])
    }

    /// 每转满一圈：比细响稍明显的一下
    public static func fullTurn(_ progress: Double) -> Cue {
        Cue("fullTurn",
            sounds: [.init(SFX.screw, volume: f(0.28 - 0.1 * progress), pitch: 0.25)],
            hits: [.init(intensity: f(0.5 - 0.15 * progress), sharpness: 0.6)])
    }

    /// 螺丝脱出，被带磁的螺丝刀吸起
    public static let screwLifted = Cue("screwLifted",
        sounds: [.init(SFX.screw, volume: 0.3, pitch: 0.45)],
        hits: [.init(intensity: 0.32, sharpness: 0.9)])

    /// 螺丝落进钢碟：真实的螺丝落盘录音，震动跟着弹跳
    public static let screwInDish = Cue("screwInDish",
        sounds: [.init(SFX.drop, volume: 0.9, pitch: 0.1)],
        hits: [.init(intensity: 0.4, sharpness: 0.75),
               .init(time: 0.085, intensity: 0.22, sharpness: 0.8),
               .init(time: 0.15, intensity: 0.1, sharpness: 0.85)])

    /// 拧错方向顶住：越来越硬
    public static func wrongWay(_ level: Double) -> Cue {
        Cue("wrongWay",
            sounds: [.init(SFX.screw, volume: f(0.06 + 0.08 * level), pitch: -0.7)],
            hits: [.init(intensity: f(0.35 + 0.6 * level), sharpness: f(0.25 - 0.15 * level))])
    }

    // MARK: 撬后盖

    public static let knifeIn = Cue("knifeIn",
        sounds: [.init(SFX.screw, volume: 0.25, pitch: 0.6)],
        hits: [.init(intensity: 0.4, sharpness: 0.85)])

    public static func creak(_ level: Double) -> Cue {
        Cue("creak",
            sounds: [.init(SFX.screw, volume: f(0.12 + 0.22 * level), pitch: f(-0.8 + 0.3 * level))],
            hits: [.init(intensity: f(0.2 + 0.35 * level), sharpness: 0.3)])
    }

    /// 后盖「啪」地弹开：全程最重的一下
    public static let popped = Cue("popped",
        sounds: [.init(SFX.snap, volume: 1.0, pitch: -0.6),
                 .init(SFX.clink, volume: 0.35, pitch: -0.3, time: 0.01)],
        hits: [.init(intensity: 1.0, sharpness: 0.65),
               .init(time: 0.003, intensity: 0.8, sharpness: 0.08, duration: 0.09)])

    public static let slippedBack = Cue("slippedBack",
        sounds: [.init(SFX.snap, volume: 0.3, pitch: 0.2)],
        hits: [.init(intensity: 0.45, sharpness: 0.45)])

    /// 后盖落到垫布上：软而闷
    public static let lidOnMat = Cue("lidOnMat",
        sounds: [.init(SFX.clink, volume: 0.32, pitch: -0.55)],
        hits: [.init(intensity: 0.5, sharpness: 0.15)])

    // MARK: 上弦

    /// 棘轮一齿：清脆、轻，和声音严格同一帧
    public static func windClick(_ tension: Double) -> Cue {
        Cue("windClick",
            sounds: [.init(SFX.wind, volume: f(0.6 + 0.2 * tension), pitch: f(-0.05 + 0.15 * tension))],
            hits: [.init(intensity: f(0.42 + 0.3 * tension), sharpness: 0.9)])
    }

    public static let backSlip = Cue("backSlip",
        sounds: [.init(SFX.wind, volume: 0.13, pitch: 0.3)],
        hits: [.init(intensity: 0.14, sharpness: 0.95)])

    public static let fullyWound = Cue("fullyWound",
        sounds: [.init(SFX.snap, volume: 0.45, pitch: -0.25)],
        hits: [.init(intensity: 0.8, sharpness: 0.45),
               .init(time: 0.002, intensity: 0.4, sharpness: 0.1, duration: 0.05)])

    public static let pushAgainstStop = Cue("pushAgainstStop",
        sounds: [],
        hits: [.init(intensity: 0.5, sharpness: 0.2)])

    /// 擒纵「嘀嗒」，非常轻的脉冲
    public static func tick(_ alternate: Bool, muffled: Bool = false, haptic: Bool = true) -> Cue {
        Cue("tick",
            sounds: [.init(muffled ? SFX.tickMuffled : SFX.tick, volume: muffled ? 0.4 : 0.55, pitch: alternate ? 0.05 : -0.04)],
            hits: haptic ? [.init(intensity: 0.16, sharpness: 1.0)] : [])
    }

    // MARK: 通用

    /// 台灯开关「咔哒」
    public static let lampOn = Cue("lampOn",
        sounds: [.init(SFX.snap, volume: 0.55, pitch: 0.15)],
        hits: [.init(intensity: 0.3, sharpness: 0.7)])

    /// 一步完成：很克制的一声轻响一下震动
    public static let stepDone = Cue("stepDone",
        sounds: [.init(SFX.clink, volume: 0.16, pitch: 0.5)],
        hits: [.init(intensity: 0.28, sharpness: 0.5)])

    /// 拿起/放下工具
    public static let toolPick = Cue("toolPick",
        sounds: [.init(SFX.clink, volume: 0.18, pitch: 0.2)],
        hits: [.init(intensity: 0.22, sharpness: 0.55)])

    public static let uiTap = Cue("uiTap", sounds: [], hits: [.init(intensity: 0.35, sharpness: 0.6)])
}
