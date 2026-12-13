# 编译、测试、装机步骤（给 Codex）

环境：Jack 的 2019 款 Intel Mac，Xcode 26；测试机 iPhone 15 Pro Max（iOS 27）。App 最低支持 iOS 18。

## 1. 拉代码

```bash
git clone https://github.com/jackxue2026-cloud/watch-repair-app.git   # 第一次
cd watch-repair-app
git fetch origin
git checkout <PR 分支名>          # 例如 claude/project-thread-zixqsa
```

## 2. 编译 + 单元测试（模拟器）

先看有哪些模拟器：

```bash
xcrun simctl list devices available | grep -i iphone
```

挑一台 iPhone（下面用 iPhone 16 Pro 举例，换成列表里有的名字）：

```bash
xcodebuild -project WatchRepair.xcodeproj -scheme WatchRepair \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  clean test 2>&1 | tee build.log | tail -40
```

- 最后看到 `** TEST SUCCEEDED **` 就是编译和测试都通过。
- 失败时把 `build.log` 里第一个 `error:` 往后 20 行原样贴进 Issue。

## 3. 模拟器里跑一遍

```bash
xcodebuild -project WatchRepair.xcodeproj -scheme WatchRepair \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath build build
xcrun simctl boot "iPhone 16 Pro" 2>/dev/null; open -a Simulator
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/WatchRepair.app
xcrun simctl launch booted com.jackxue2026.watchrepair
```

截图：`xcrun simctl io booted screenshot step1.png`

要截的图（每步一张，用底部「帮我做」推进，或者右上角齿轮 → 「单独练一个动作」直接跳）：

1. 刚打开（台灯亮起后，后盖朝上的表）
2. 拧螺丝中（螺丝刀在螺丝上）
3. 4 颗螺丝都在左边的钢碟里、撬刀插在缺口
4. 后盖弹开，内面朝上放在垫布上，看得到机芯
5. 上弦视角（表冠和棘轮）
6. 结束画面（「再修一次」按钮）
7. 设置页

注意：模拟器没有震动，声音走另一条路（只有声音）；Intel Mac 上模拟器的 3D 会比较卡，只看流程和画面对不对。

## 4. 装到 Jack 的 iPhone

用 Jack 之前装 App 成功的同样方法。如果是第一次：

1. 用 Xcode 打开 `WatchRepair.xcodeproj` → 左边点 WatchRepair 工程 → TARGETS 选 WatchRepair → Signing & Capabilities：
   - Team 选 Jack 的 Apple ID（Personal Team，免费账号就行）
   - 如果提示 Bundle Identifier 被占用，把 `com.jackxue2026.watchrepair` 改成别的唯一名字（例如末尾加数字），**只改这一处**，不要提交这个改动
2. iPhone 用线连上 Mac，iPhone 上要开「开发者模式」（设置 → 隐私与安全性 → 开发者模式）
3. Xcode 顶部选中这台 iPhone，按 ⌘R 运行
4. 第一次装完，iPhone 上：设置 → 通用 → VPN 与设备管理 → 信任开发者
5. 免费账号装的 App 7 天后会失效，重新按 ⌘R 装一次就好

命令行方式（Team ID 在 Xcode 的 Signing 里能看到）：

```bash
xcodebuild -project WatchRepair.xcodeproj -scheme WatchRepair \
  -destination 'generic/platform=iOS' -allowProvisioningUpdates \
  DEVELOPMENT_TEAM=<TeamID> -derivedDataPath build build
xcrun devicectl list devices
xcrun devicectl device install app --device <设备ID> build/Build/Products/Debug-iphoneos/WatchRepair.app
```

## 5. 真机上要确认的两件事（Codex 可以帮 Jack 看）

- iPhone 侧面的静音键要关掉，否则没有声音（App 遵守苹果规范：静音键打开就不出声，震动还在）。
- 设置里打开「显示声音与震动同步日志」，随便拧一颗螺丝，左上角日志每行都应该是「CH同一pattern 差0.0ms」。如果出现「AV只有声音」，说明震动引擎没起来，开 Issue。

## 6. 报告模板（评论到 PR 上）

```
编译：通过 / 失败（附错误）
单元测试：N 个通过，M 个失败（列名字）
模拟器走完整流程：是 / 否（卡在哪一步）
杀进程重开能回到原来步骤：是 / 否
帧率 / 内存：xx fps / xxx MB
截图：（7 张）
真机安装：成功 / 失败（附错误）
```
