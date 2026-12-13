import SwiftUI

/// 设置：系统原生列表样式，只有几项。
struct SettingsView: View {
    @ObservedObject var bench: BenchController
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRestart = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent {
                        Slider(value: Binding(get: { settings.volume }, set: { settings.volume = $0 }), in: 0...1)
                    } label: {
                        Label("声音", systemImage: "speaker.wave.2")
                    }
                    if FeedbackEngine.shared.supportsHaptics {
                        Toggle(isOn: Binding(get: { settings.hapticsOn }, set: { settings.hapticsOn = $0 })) {
                            Label("震动", systemImage: "iphone.radiowaves.left.and.right")
                        }
                        if settings.hapticsOn {
                            LabeledContent {
                                Slider(value: Binding(get: { settings.hapticStrength }, set: { settings.hapticStrength = $0 }), in: 0.3...1) { editing in
                                    if !editing { FeedbackEngine.shared.play(Cues.breakaway) }
                                }
                            } label: {
                                Text("震动强度")
                            }
                        }
                    }
                    Toggle(isOn: Binding(get: { settings.hintsOn }, set: { settings.hintsOn = $0 })) {
                        Label("提示", systemImage: "text.bubble")
                    }
                } footer: {
                    Text("静音键打开时不会有声音。")
                }

                Section("单独练一个动作") {
                    Button("拧后盖螺丝") { jump(.unscrew) }
                    Button("撬后盖") { jump(.pry) }
                    Button("上弦") { jump(.wind) }
                }

                Section {
                    Button("重新开始这块表", role: .destructive) { confirmRestart = true }
                }

                Section {
                    Toggle("显示声音与震动同步日志", isOn: Binding(get: { settings.debugOverlay }, set: { settings.debugOverlay = $0 }))
                } header: {
                    Text("调试")
                } footer: {
                    Text("声音为 Freesound 上的 CC0 真实录音。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .confirmationDialog("重新开始会把这块表恢复成没拆过的样子。", isPresented: $confirmRestart, titleVisibility: .visible) {
                Button("重新开始", role: .destructive) {
                    bench.restart()
                    dismiss()
                }
            }
        }
    }

    private func jump(_ step: RepairFlow.Step) {
        bench.jump(to: step)
        dismiss()
    }
}
