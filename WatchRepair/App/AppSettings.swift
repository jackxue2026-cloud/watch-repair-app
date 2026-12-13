import Combine
import Foundation

/// 设置项（存本机 UserDefaults）。只有文档里的几项：声音大小、震动开关和强度、提示开关。
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    private init() {
        d.register(defaults: ["volume": 0.9, "hapticsOn": true, "hapticStrength": 1.0, "hintsOn": true, "debugOverlay": false])
    }

    var volume: Double {
        get { d.double(forKey: "volume") }
        set { objectWillChange.send(); d.set(newValue, forKey: "volume") }
    }
    var hapticsOn: Bool {
        get { d.bool(forKey: "hapticsOn") }
        set { objectWillChange.send(); d.set(newValue, forKey: "hapticsOn") }
    }
    var hapticStrength: Double {
        get { d.double(forKey: "hapticStrength") }
        set { objectWillChange.send(); d.set(newValue, forKey: "hapticStrength") }
    }
    var hintsOn: Bool {
        get { d.bool(forKey: "hintsOn") }
        set { objectWillChange.send(); d.set(newValue, forKey: "hintsOn") }
    }
    /// 调试：屏幕角落显示声音/震动同步日志（给 Codex 和调手感用）
    var debugOverlay: Bool {
        get { d.bool(forKey: "debugOverlay") }
        set { objectWillChange.send(); d.set(newValue, forKey: "debugOverlay") }
    }
}

/// 存档：当前步骤和每颗螺丝的状态。
enum SaveStore {
    private static let key = "m1.save"

    static func load() -> RepairFlow.Save? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(RepairFlow.Save.self, from: data)
    }

    static func store(_ save: RepairFlow.Save) {
        if let data = try? JSONEncoder().encode(save) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
