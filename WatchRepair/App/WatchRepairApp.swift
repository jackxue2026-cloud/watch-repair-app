import SwiftUI

@main
struct WatchRepairApp: App {
    init() {
        // 提前初始化音频和震动引擎，避免第一次触摸时才加载造成延迟
        _ = FeedbackEngine.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
