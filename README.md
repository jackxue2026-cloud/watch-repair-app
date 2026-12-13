# 修旧表（Watch Repair）

一块停走的旧手动上链机械表，亲手拆开、洗干净、修好、装回去，看它重新走起来。治愈系修复，iPhone 为主，iPad 兼容。

- 技术：Swift + SwiftUI + RealityKit + Core Haptics，最低 iOS 18，无第三方依赖。
- 3D 模型、贴图、App 图标全部由代码程序化生成，按 ETA/Unitas 6497 机芯（直径 36.6mm）真实尺寸。
- 声音全部是真实录音（Freesound CC0），见 [docs/SOUND_CREDITS.md](docs/SOUND_CREDITS.md)。

## 当前进度：M1 手感验证

只有三个动作：拧后盖螺丝、撬开后盖、推表冠上弦。试玩说明见 [docs/M1_PLAYTEST.md](docs/M1_PLAYTEST.md)。

## 编译

见 [docs/CODEX_BUILD.md](docs/CODEX_BUILD.md)。协作规则见 [AGENTS.md](AGENTS.md)。

```bash
xcodebuild -project WatchRepair.xcodeproj -scheme WatchRepair \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' test
```

## 调手感的地方

| 想调什么 | 改哪里 |
|---|---|
| 螺丝多紧、几圈拧出、多久「咯」 | `WatchRepair/Mechanics/ScrewMechanics.swift` 的 `Tuning.caseBack` |
| 撬盖要拉多远、阻力曲线 | `WatchRepair/Mechanics/PryMechanics.swift` 的 `Tuning.standard` |
| 上弦每格间距、上满要几格 | `WatchRepair/Mechanics/WindMechanics.swift` 的 `Tuning.standard` |
| 每个声音用哪段录音、音量音调、震动强弱脆闷 | `WatchRepair/Feedback/Cue.swift` 的 `Cues` |
| 台灯亮度、补光、反射 | `WatchRepair/Scene/Materials.swift` 的 `Look` |
