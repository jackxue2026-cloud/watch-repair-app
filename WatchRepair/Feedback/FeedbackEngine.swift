import AVFoundation
import CoreHaptics
import QuartzCore

/// 统一的反馈出口：每个 Cue 的声音和震动在同一次调用里触发。
///
/// 有震动马达的 iPhone：把录音注册成 Core Haptics 的音频资源，声音事件和震动事件放进
/// **同一个 CHHapticPattern** 一起播放。两者由同一个引擎、同一个时间轴调度，误差远小于 10ms。
/// 这是苹果推荐的音画触同步做法。
///
/// 没有震动的设备（iPad、模拟器）：用 AVAudioEngine 播放同样的录音，只有声音。
final class FeedbackEngine {
    static let shared = FeedbackEngine()

    /// 同步日志（调试浮层和测试用）。
    struct LogEntry {
        let cue: String
        let audioAt: CFTimeInterval?
        let hapticAt: CFTimeInterval?
        let path: String
        var skewMS: Double? {
            guard let a = audioAt, let h = hapticAt else { return nil }
            return abs(a - h) * 1000
        }
    }
    private(set) var log: [LogEntry] = []
    var onLog: ((LogEntry) -> Void)?

    let supportsHaptics: Bool
    private var haptics: CHHapticEngine?
    private var hapticsRunning = false
    private var audioIDs: [String: CHHapticAudioResourceID] = [:]

    // iPad / 模拟器：AVAudioEngine
    private let avEngine = AVAudioEngine()
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var voices: [(player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var avReady = false

    private var settings: AppSettings { AppSettings.shared }

    private init() {
        supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        configureSession()
        if supportsHaptics {
            setupHaptics()
        } else {
            setupAVAudio()
        }
    }

    // MARK: Setup

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        // ambient：遵守静音键、可以和别的 App 的音乐混音（苹果对音效类 App 的规范）
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func soundURL(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "wav")
            ?? Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds")
    }

    private func setupHaptics() {
        do {
            let engine = try CHHapticEngine(audioSession: AVAudioSession.sharedInstance())
            engine.playsHapticsOnly = false
            engine.isAutoShutdownEnabled = false
            engine.stoppedHandler = { [weak self] _ in self?.hapticsRunning = false }
            engine.resetHandler = { [weak self] in
                guard let self else { return }
                self.hapticsRunning = false
                self.registerAudio(on: engine)
                self.startHaptics()
            }
            haptics = engine
            registerAudio(on: engine)
            startHaptics()
        } catch {
            print("[Feedback] CoreHaptics 不可用，退回只有声音：\(error)")
            haptics = nil
            setupAVAudio()
        }
    }

    private func registerAudio(on engine: CHHapticEngine) {
        audioIDs.removeAll()
        for name in SFX.all {
            guard let url = soundURL(name) else {
                print("[Feedback] 缺少录音文件 \(name).wav")
                continue
            }
            if let id = try? engine.registerAudioResource(url, options: [:]) {
                audioIDs[name] = id
            }
        }
    }

    private func startHaptics() {
        guard let haptics, !hapticsRunning else { return }
        do {
            try haptics.start()
            hapticsRunning = true
        } catch {
            print("[Feedback] 启动震动引擎失败：\(error)")
        }
    }

    private func setupAVAudio() {
        for name in SFX.all {
            guard let url = soundURL(name), let file = try? AVAudioFile(forReading: url),
                  let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { continue }
            try? file.read(into: buf)
            buffers[name] = buf
        }
        guard let format = buffers.values.first?.format else { return }
        for _ in 0..<14 {
            let p = AVAudioPlayerNode(), v = AVAudioUnitVarispeed()
            avEngine.attach(p)
            avEngine.attach(v)
            avEngine.connect(p, to: v, format: format)
            avEngine.connect(v, to: avEngine.mainMixerNode, format: format)
            voices.append((p, v))
        }
        avEngine.prepare()
        do {
            try avEngine.start()
            avReady = true
        } catch {
            print("[Feedback] 音频引擎启动失败：\(error)")
        }
    }

    /// App 回到前台时调用。
    func resume() {
        configureSession()
        if haptics != nil { startHaptics() }
        if !avEngine.isRunning, avReady { try? avEngine.start() }
    }

    // MARK: Play

    func play(_ cue: Cue) {
        let volume = Float(settings.volume)
        let hapticScale = settings.hapticsOn ? Float(settings.hapticStrength) : 0
        if let haptics {
            playWithCoreHaptics(cue, engine: haptics, volume: volume, hapticScale: hapticScale)
        } else {
            playWithAVAudio(cue, volume: volume)
        }
    }

    /// 把 Cue 变成 Core Haptics 事件（纯函数，测试用）。
    static func events(for cue: Cue, audioIDs: [String: CHHapticAudioResourceID], volume: Float, hapticScale: Float,
                       pick: ([String]) -> String? = { $0.randomElement() }) -> [CHHapticEvent] {
        var events: [CHHapticEvent] = []
        if volume > 0.001 {
            for s in cue.sounds {
                guard let name = pick(s.names), let id = audioIDs[name] else { continue }
                let jitter = Float.random(in: -0.04...0.04)
                events.append(CHHapticEvent(
                    audioResourceID: id,
                    parameters: [
                        CHHapticEventParameter(parameterID: .audioVolume, value: min(1, s.volume * volume)),
                        CHHapticEventParameter(parameterID: .audioPitch, value: max(-1, min(1, s.pitch + jitter))),
                    ],
                    relativeTime: s.time))
            }
        }
        if hapticScale > 0.001 {
            for h in cue.hits {
                let params = [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1, h.intensity * hapticScale)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: h.sharpness),
                ]
                if h.duration > 0 {
                    events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: params, relativeTime: h.time, duration: h.duration))
                } else {
                    events.append(CHHapticEvent(eventType: .hapticTransient, parameters: params, relativeTime: h.time))
                }
            }
        }
        return events
    }

    private func playWithCoreHaptics(_ cue: Cue, engine: CHHapticEngine, volume: Float, hapticScale: Float) {
        if !hapticsRunning { startHaptics() }
        let events = Self.events(for: cue, audioIDs: audioIDs, volume: volume, hapticScale: hapticScale)
        guard !events.isEmpty else { return }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            let t = CACurrentMediaTime()
            try player.start(atTime: CHHapticTimeImmediate)
            let hasAudio = events.contains { $0.type == .audioCustom }
            let hasHaptic = events.contains { $0.type == .hapticTransient || $0.type == .hapticContinuous }
            record(LogEntry(cue: cue.name, audioAt: hasAudio ? t : nil, hapticAt: hasHaptic ? t : nil, path: "CH同一pattern"))
        } catch {
            print("[Feedback] 播放失败 \(cue.name)：\(error)")
        }
    }

    private func playWithAVAudio(_ cue: Cue, volume: Float) {
        guard avReady, volume > 0.001 else { return }
        if !avEngine.isRunning { try? avEngine.start() }
        var t: CFTimeInterval?
        for s in cue.sounds {
            guard let name = s.names.randomElement(), let buf = buffers[name], !voices.isEmpty else { continue }
            let v = voices[nextVoice]
            nextVoice = (nextVoice + 1) % voices.count
            v.player.stop()
            v.player.volume = min(1, s.volume * volume)
            v.speed.rate = powf(2, s.pitch + Float.random(in: -0.04...0.04))
            if s.time > 0, let render = v.player.lastRenderTime, render.isSampleTimeValid {
                let when = AVAudioTime(sampleTime: render.sampleTime + AVAudioFramePosition(s.time * buf.format.sampleRate), atRate: buf.format.sampleRate)
                v.player.scheduleBuffer(buf, at: when, options: [], completionHandler: nil)
            } else {
                v.player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
            }
            v.player.play()
            t = t ?? CACurrentMediaTime()
        }
        if let t { record(LogEntry(cue: cue.name, audioAt: t, hapticAt: nil, path: "AV只有声音")) }
    }

    private func record(_ e: LogEntry) {
        log.append(e)
        if log.count > 200 { log.removeFirst(log.count - 200) }
        onLog?(e)
    }

    // MARK: 连续震动（憋劲、撬盖时手上持续的「吃力感」）

    func makeContinuous(sharpness: Float = 0.25) -> ContinuousHaptic {
        ContinuousHaptic(engine: haptics, sharpness: sharpness, scale: { [weak self] in
            guard let self, self.settings.hapticsOn else { return 0 }
            return Float(self.settings.hapticStrength)
        })
    }
}

/// 一段持续震动，强度可以每帧更新。
final class ContinuousHaptic {
    private var player: CHHapticAdvancedPatternPlayer?
    private let engine: CHHapticEngine?
    private let sharpness: Float
    private let scale: () -> Float
    private var running = false
    private var lastSent: Float = -1

    init(engine: CHHapticEngine?, sharpness: Float, scale: @escaping () -> Float) {
        self.engine = engine
        self.sharpness = sharpness
        self.scale = scale
    }

    func start(level: Float) {
        guard let engine, !running, scale() > 0 else { return }
        do {
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: 0, duration: 30)
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let p = try engine.makeAdvancedPlayer(with: pattern)
            p.loopEnabled = true
            player = p
            try p.start(atTime: CHHapticTimeImmediate)
            running = true
            lastSent = -1
            update(level: level)
        } catch {
            print("[Feedback] 持续震动失败：\(error)")
        }
    }

    func update(level: Float) {
        guard running, let player else { return }
        let v = max(0, min(1, level * scale()))
        guard abs(v - lastSent) > 0.02 else { return }
        lastSent = v
        try? player.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: v, relativeTime: 0),
        ], atTime: CHHapticTimeImmediate)
    }

    func stop() {
        guard running else { return }
        running = false
        try? player?.stop(atTime: CHHapticTimeImmediate)
        player = nil
    }

    deinit { stop() }
}
