# AGENTS.md：给 Codex 的交接规则

这个仓库是「修旧表」iOS App（Swift + RealityKit，苹果原生）。三方分工：

| 谁 | 负责 | 不做 |
|---|---|---|
| Claude（云端） | 需求、设计、全部主要代码、自动测试、按 Issue 修问题 | 在真机上运行 |
| Codex（Jack 的 Mac 上） | 拉代码、编译、跑测试、开模拟器截图录屏、装到 Jack 的 iPhone、把问题写成 GitHub Issue；可以修**小的编译错误**（拼写、缺 import、API 名字在 Xcode 26 里改了） | 改玩法、流程、手感参数、声音震动设计；大改代码结构；删测试或跳过测试 |
| Jack | 真机亲手试，说哪里不爽 | 看代码 |

## 你（Codex）每一轮要做的事

1. 拉 PR 分支：`git fetch origin && git checkout <PR 分支名>`
2. 按 [docs/CODEX_BUILD.md](docs/CODEX_BUILD.md) 编译、跑单元测试、开模拟器跑一遍。
3. 把结果评论到 PR 上：编译是否通过、测试几个过几个挂、每一步的模拟器截图。
4. 有问题就开 Issue，写清：**怎么重现、报错原文（完整复制）、截图**。一个问题一个 Issue。
5. 全部通过后，按 docs/CODEX_BUILD.md 第 4 节装到 Jack 的 iPhone 15 Pro Max。
6. 不要合并 PR。Jack 试过说可以，才合并到 main。

## 小编译错误可以直接修，但要：

- 只改让它能编译的最少代码，不改任何数值（`Tuning`、`Cues`、`Look` 里的数字都是手感参数）。
- 单独一个 commit，信息写「Codex: 修编译错误 …」，并在 PR 评论里列出改了什么。
- 如果要改的超过 20 行，或者你不确定，开 Issue 给 Claude，不要自己改。

## 代码地图

| 目录 | 内容 | 谁改 |
|---|---|---|
| `WatchRepair/Mechanics/` | 手感模型（纯逻辑：拧螺丝、撬盖、上弦、流程状态机），有单元测试 | Claude |
| `WatchRepair/Feedback/` | 声音 + 震动。`Cue.swift` 定义每个反馈事件，`FeedbackEngine.swift` 保证同步 | Claude |
| `WatchRepair/Scene/` | 3D：程序化建模（`BenchScene`、`MeshKit`、`Textures`）、材质灯光（`Materials.swift` 里的 `Look`）、手势和动画（`BenchController`） | Claude |
| `WatchRepair/UI/` | SwiftUI 界面、设置 | Claude |
| `WatchRepair/Resources/Sounds/` | 真实录音（CC0，来源见 docs/SOUND_CREDITS.md） | Claude |
| `WatchRepairTests/` | 单元测试 | Claude 写，Codex 跑 |

工程用的是 Xcode 16 起的「文件夹同步」格式（objectVersion 77）：`WatchRepair/` 文件夹里新加的 `.swift` 和 `.wav` 会自动进工程，不用改 project.pbxproj。

## 验收标准（Codex 能自动判断的）

- 编译零错误，单元测试全部通过。
- 模拟器里用「帮我做」从头走到结尾（拧 4 颗螺丝 → 撬开后盖 → 上弦 → 摆轮动几秒后停下，出现「再修一次」），不崩溃、不卡住。
- 任一步骤中途杀掉 App 重开，能回到那一步。
- 设置里打开「显示声音与震动同步日志」，真机上每条日志的「差」都是 0.0ms（同一个 pattern 里播放）。
- 模拟器上帧率不低于 60，内存不超过 500 MB（Xcode 的 Debug Navigator 看）。

只能 Jack 真机判断的（Codex 不用判断）：三个动作手上感觉像不像真的、声音和震动对不对得上、像不像精品 App。
