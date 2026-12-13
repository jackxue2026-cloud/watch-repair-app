import SwiftUI

/// 整个界面：3D 工作台就是界面本身，上面只有极少的毛玻璃元素。
/// 同时最多 3 个按钮：设置（右上）、帮我做（底部）、结束时的「再修一次」。
struct RootView: View {
    @StateObject private var bench = BenchController()
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var curtain = 1.0
    @State private var hintVisible = false
    @State private var showSettings = false

    var body: some View {
        ZStack {
            BenchView(controller: bench)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomBar
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            if settings.debugOverlay { debugOverlay }

            // 开场：黑屏淡入，台灯亮起
            Color.black
                .opacity(curtain)
                .ignoresSafeArea()
                .allowsHitTesting(curtain > 0.5)
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).delay(0.15)) { curtain = 0 }
            bench.startIntro()
        }
        .onChange(of: bench.hintID) { _, _ in
            withAnimation(.spring(duration: 0.5)) { hintVisible = true }
            let id = bench.hintID
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
                if id == bench.hintID, bench.step != .finished {
                    withAnimation(.easeOut(duration: 0.8)) { hintVisible = false }
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { bench.appBecameActive() }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(bench: bench)
                .presentationDetents([.medium, .large])
                .presentationBackground(.regularMaterial)
        }
    }

    private var stepTitle: String {
        switch bench.step {
        case .unscrew: return "拧下后盖螺丝"
        case .pry: return "撬开后盖"
        case .wind: return "上弦"
        case .finished: return "停了"
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("一块停走的旧表")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(Palette.cream.opacity(0.55))
                Text(stepTitle)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(Palette.cream)
                    .contentTransition(.opacity)
                    .animation(.spring(duration: 0.6), value: bench.step)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button {
                FeedbackEngine.shared.play(Cues.uiTap)
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Palette.cream.opacity(0.9))
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.08)))
            }
            .accessibilityLabel("设置")
        }
        .padding(.top, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            Text(bench.hint)
                .font(.system(.footnote))
                .foregroundStyle(Palette.cream.opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Material.ultraThinMaterial.opacity(0.7), in: Capsule())
                .opacity(hintVisible && !bench.hint.isEmpty ? 1 : 0)
                .offset(y: hintVisible ? 0 : 6)
                .allowsHitTesting(false)

            if bench.step == .finished {
                GlassButton(title: "再修一次", symbol: "arrow.counterclockwise") {
                    bench.restart()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                GlassButton(title: bench.autoPlaying ? "我自己来" : "帮我做",
                            symbol: bench.autoPlaying ? "hand.raised" : "hands.sparkles") {
                    bench.toggleAuto()
                }
            }
        }
        .animation(.spring(duration: 0.5), value: bench.step)
        .animation(.spring(duration: 0.4), value: bench.autoPlaying)
    }

    private var debugOverlay: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(bench.syncLog.enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 10, design: .monospaced))
            }
        }
        .foregroundStyle(.green)
        .padding(8)
        .background(Color.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, 80)
        .padding(.leading, 12)
        .allowsHitTesting(false)
    }
}

enum Palette {
    static let cream = Color(red: 0.96, green: 0.92, blue: 0.84)
}

struct GlassButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .regular))
                Text(title)
                    .font(.system(.subheadline, weight: .medium))
            }
            .foregroundStyle(Palette.cream)
            .padding(.horizontal, 20)
            .frame(height: 44)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
            .contentTransition(.opacity)
        }
        .buttonStyle(PressStyle())
    }
}

/// 按下时轻微缩小，松手弹回
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}
