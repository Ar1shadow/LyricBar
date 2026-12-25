# 全屏歌词实现计划 (阶段一)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

## 执行情况

| 任务 | 状态 | 备注 |
|---|---|---|
| 1 实测全屏窗口 | 完成 | 用做法 A. 悬浮按钮入口 10/10. 菜单栏入口改在任务 8 用真正的菜单测. 没有外接屏幕, 没测. 见 notes 38, 41 |
| 2 断词, 排版, 每句的起止时间 | 完成 |  |
| 3 动效的计算 | 完成 |  |
| 4 取色 | 完成 |  |
| 5 画面, 实测动效 | 完成 | 用户看过, 觉得可以. 每种 60 秒的性能测试改在任务 8 之后做, 见 notes 42 |
| 6 接上 "音乐" 的播放状态 | 完成 | 真实数据没看, 留到任务 11 |
| 7 曲风和专辑设置 | 完成 |  |
| 8 窗口, 按键, 控制条, 菜单 | 完成 | 用户试用过, 控制条按意见改了配色. 菜单栏入口, 滑动桌面, 60 秒性能没有单独确认, 留到任务 11 |
| 9 鼓点分析, 实测 | 完成 | 能听到流媒体声音, 切换输出后没有断. 原始鼓点没达标, 改为先算出拍子, 见 notes 47 |
| 10 画面跟着鼓点 | 完成 | 用户看过, 觉得踩得准 |
| 11 说明, 安装, 整体检查 | 完成 | 审查出的重要问题已修, 见 notes 58 到 60. 60 秒性能测过: 掉帧达标, CPU 18% 到 21%, 有两种风格略超 20%, 见 notes 51 |

**Goal:** 在 LyricBar 里加一个全屏画面, 左边封面右边歌词, 背景颜色跟着封面变, 歌词的动法跟着曲风变, 用于 Apple Music.

**Architecture:** 动效, 断词, 排版, 取色, 曲风和鼓点分析都是 `LyricCore` 里不碰界面的计算. 每个词的样子只由 "歌唱到第几秒" 算出, 所以暂停, 拖动, 中途打开不需要特别处理. 全屏画面只接收一份 `StageState`, 现在由 `IslandModel` 提供, 以后黑胶提供同样的数据.

**Tech Stack:** Swift 6, SwiftUI, AppKit, Core Audio, Swift Testing, Swift Package Manager. 无第三方代码库.

**Spec:** [2026-12-24-fullscreen-lyrics-design.md](2026-12-24-fullscreen-lyrics-design.md). 动法对照[样稿](2026-12-24-fullscreen-lyrics-mockups/motion.html).

## Global Constraints

- 最低 macOS 26. Bundle ID `local.lyricbar.app`. 平时没有 Dock 图标, 不做开机自启动.
- 只做阶段一: 不写黑胶代码, 界面上没有黑胶入口.
- 不使用第三方代码库, 不下载新文件, 不增加新的联网请求.
- 访问 `com.apple.Music` 前必须确认它在运行. 任何情况下都不能把它打开. 不多读一遍 "音乐".
- 歌词岛的现有行为不变. 现有 72 个测试一直通过.
- 任何一档都没有全屏震动. 背景变亮每秒不超过 2 次.
- 文字和背景的对比度至少 4.5, 下一句至少 3.
- 声音只在内存里分析, 不保存, 不上传. "跟着鼓点" 默认关闭, 关闭时不碰任何录音接口.
- 仓库里的测试和示例只用自编歌词和封面.
- 界面文字用中文, 标点一律半角.
- 全屏时 CPU 平均低于 20%. 不开全屏时不比现在多占.
- 打开开发版之前, 先退出已安装的 LyricBar, 免得两个岛叠在一起. 只停止自己启动的进程, 否则请用户退出.
- 计划里的测试都用 `swift test` 跑. 每个任务结束前全部测试都要通过.

## Review Focus

1. 拖回已经唱过的句子或单曲循环时, 词应回到还没出现的样子, 而不是一直停在 "已出现". (任务 3)
2. 快速连续切歌时, 上一首迟到的封面不能换到新歌上. (任务 6)
3. 歌词里两句时间相同, 或只隔 0.1 秒时, 画面不能出现无效数值或卡住. (任务 3)
4. 按住空格或 N 不放, 应只生效一次, 而不是反复暂停或连切很多首. (任务 8)
5. 封面是纯色, 透明, 极小, 或数据损坏时, 仍有可读的背景. (任务 4)

## 文件

```
Sources/LyricCore/
  WordSplitter.swift    一句 -> 逐个出现的词或字
  RowFit.swift         分行和缩小字号
  LyricTimeline.swift   (改) 上一句, 当前句和各自的起止时间
  MotionStyle.swift     四种风格, 三档强度, 曲风对应
  LineTiming.swift      每个词什么时候出现和离开
  WordMotion.swift      某一刻每个词的位置, 大小, 模糊等
  CoverPalette.swift    封面颜色 -> 背景色和文字色
  StageState.swift      全屏画面需要的全部数据, 歌曲时钟
  FlowClock.swift       背景流动用的, 暂停时停住的时钟
  AlbumLook.swift       按专辑记住风格, 档位, 字体
  StageKeys.swift       按键 -> 动作
  StageAwake.swift      什么时候阻止屏幕变暗
  BeatDetector.swift    声音 -> 鼓点
  BeatFollower.swift    鼓点是否可信, 当前跳动的强弱
  Models.swift, IslandModel.swift   (改)
Sources/LyricBar/
  StageFonts.swift      全屏用的字体和字号
  StageLyrics.swift     歌词, 每个词一个视图
  StageBackground.swift 流动的背景
  StageView.swift       整个画面: 封面, 歌名, 歌词, 提示
  StageControls.swift   控制条
  StageWindow.swift     窗口, 焦点, 按键, 屏幕常亮
  StageCheck.swift      --stage-check: 自编歌曲加掉帧统计
  MusicAudioTap.swift   读取 "音乐" 正在播放的声音
  AudioProbe.swift      --probe-audio
  MusicPlayer.swift, DemoPlayer.swift, Snapshots.swift, AppDelegate.swift, main.swift   (改)
Tests/LyricCoreTests/   每个新的 LyricCore 文件对应一个测试文件
```

---

### Task 1: 实测全屏窗口

**Files:**
- Create: `spikes/probe-stage-window.swift`
- Modify: `docs/notes.md`

`spikes/` 是一次性代码, 本任务结束时删除, 不得拷进正式代码.

- [ ] **Step 1: 开分支**

```bash
git switch -c feat/fullscreen-lyrics
```

- [ ] **Step 2: 写 `probe-stage-window.swift`**

`.accessory` 软件, 有一个菜单栏图标和一个 `.nonactivatingPanel` 小按钮 (代替岛上的 "..."), 两者都弹出同一个菜单, 菜单里打开一个显示色块的窗口. 参数选择三种做法:

- `A`: `.fullScreenPrimary` 窗口, `NSApp.activate()`, `makeKeyAndOrderFront`, `toggleFullScreen`.
- `B`: 同 A, 但打开时先 `setActivationPolicy(.regular)`, 退出全屏后改回 `.accessory`.
- `C`: 盖满屏幕的无边框窗口, 可以成为 key, 不开新桌面.

打开前记下 `NSWorkspace.shared.frontmostApplication`, 退出后激活它. 打开 1 秒后自动记录 `NSApp.isActive`, `window.isKeyWindow`, 内容区的安全边距. 收到的每个按键都打印. `Esc` 退出, 退出 1 秒后记录当前最前面的软件. 不使用 `NSApp.hide`.

- [ ] **Step 3: 和用户一起测**

运行 `swift spikes/probe-stage-window.swift A`. 用户从两个入口各打开 10 次, 每次按一下空格, 再按 `Esc`. 不通过再测 B, 仍不通过测 C.

通过标准: 20 次里每次空格都打印出来, 每次 `Esc` 都退出, 每次焦点都回到之前的软件.

同时请用户看刘海两侧的黑边. 不接受就用 C. 有外接屏幕时, 在外接屏幕上再各测 2 次, 没有就在 notes 写明没测.

- [ ] **Step 4: 记录结果并决定是否继续**

选定的做法和测得的数字写进 `docs/notes.md`. **三种都不通过就停下来找用户商量, 不做后面的任务.**

- [ ] **Step 5: 删除 `spikes/` 并提交**

```bash
git add -A && git commit -m "docs: record full-screen window results"
```

---

### Task 2: 断词, 排版, 每句的起止时间

**Files:**
- Create: `Sources/LyricCore/WordSplitter.swift`, `RowFit.swift`
- Modify: `Sources/LyricCore/LyricTimeline.swift`
- Test: `Tests/LyricCoreTests/WordSplitterTests.swift`, `RowFitTests.swift`, `LyricTimelineTests.swift`

**Interfaces:**
- Produces (全部 `public`, `Sendable`):

```swift
enum WordSplitter { static func split(_ text: String) -> [String] }   // 拼起来等于原文
struct RowFit: Equatable {
    let scale: Double; let rows: [Range<Int>]; let isTruncated: Bool
    static let smoothScales: [Double]   // 1, 0.95 ... 0.6
    static func fit(maxWidth: Double, scales: [Double], widths: (Double) -> [Double]) -> RowFit
}
struct TimedLine: Equatable { let text: String; let start: TimeInterval; let end: TimeInterval? }
struct StageLines: Equatable { let previous: TimedLine?; let current: TimedLine?; let next: String? }
extension LyricTimeline { func stageLines(at time: TimeInterval) -> StageLines }
```

- [ ] **Step 1: 写断词测试**

```swift
@Test(arguments: [
    ("Write me when", ["Write ", "me ", "when"]),
    ("La nuit s’éveille", ["La ", "nuit ", "s’éveille"]),
    ("夜里的风 慢慢", ["夜", "里", "的", "风 ", "慢", "慢"]),
    ("你好, 世界!", ["你", "好, ", "世", "界!"]),
    ("「夜」の風", ["「夜」", "の", "風"]),
    ("사랑해 너를", ["사랑해 ", "너를"]),
    ("我love你", ["我", "love", "你"]),
    ("Hey(oh) 👨‍👩‍👧", ["Hey(oh) ", "👨‍👩‍👧"]),
    ("...", ["..."]), ("", []),
]) func splits(text: String, words: [String]) {
    #expect(WordSplitter.split(text) == words)
    #expect(WordSplitter.split(text).joined() == text)
}
```

- [ ] **Step 2: 写分行测试**

```swift
@Test func balancesTwoRows() {
    let fit = RowFit.fit(maxWidth: 500, scales: RowFit.smoothScales) { Array(repeating: 100 * $0, count: 6) }
    #expect(fit == RowFit(scale: 1, rows: [0..<3, 3..<6], isTruncated: false))
}
@Test func shrinksToThreeRows() {   // 0.9 时一行 4 个, 0.8 时一行 5 个
    let fit = RowFit.fit(maxWidth: 400, scales: [1, 0.9, 0.8, 0.7, 0.6]) { Array(repeating: 100 * $0, count: 15) }
    #expect(fit.scale == 0.8 && fit.rows.count == 3 && !fit.isTruncated)
}
@Test func truncatesAtTheSmallestSize() {
    let fit = RowFit.fit(maxWidth: 400, scales: [1, 0.6]) { Array(repeating: 100 * $0, count: 40) }
    #expect(fit.scale == 0.6 && fit.rows.count == 3 && fit.isTruncated)
}
@Test func oneWordWiderThanTheScreenStillFitsARow()   // [2000 * scale], maxWidth 400: 一行, isTruncated == true
@Test func emptyLineHasNoRows()                       // []: rows == [], scale 1
```

- [ ] **Step 3: 写起止时间测试**

放进 `LyricTimelineTests`, 用 `IslandModelTests.lines` 那组歌词 (甲 10, 乙 20, 空 24, 丙 27, 空 30, 丁 40, 空 45):

```swift
@Test func stageLinesKeepTheSameEndForTheWholeLine() {
    for time in [20.0, 23.9, 24.5, 26.9] {   // 24 的空行不算间奏
        #expect(timeline.stageLines(at: time).current == TimedLine(text: "乙", start: 20, end: 27))
    }
}
@Test func stageLinesInAnInterlude() {
    #expect(timeline.stageLines(at: 32) == StageLines(previous: TimedLine(text: "丙", start: 27, end: 30), current: nil, next: "丁"))
}
@Test func lastLineHasNoEnd()            // 50 秒: current == 丁(40, nil), previous == 丙(27, 30)
@Test func nothingBeforeTheFirstLine()   // 5 秒: previous nil, current nil, next "甲"
@Test func sameTimestampTranslationIsNotTheNextStart()
// 原文 10, 译文 10, 下一句 14: 12 秒时 current == TimedLine(原文, 10, 14), previous nil
```

`current` 和 `next` 必须始终和 `frame(at:)` 一致: 对 0 到 50 秒每 0.5 秒比较一次.

- [ ] **Step 4: 运行, 确认失败**

Run: `swift test --filter "WordSplitter|RowFit|LyricTimeline"`
Expected: 编译失败, 提示找不到 `WordSplitter`, `RowFit`, `stageLines`.

- [ ] **Step 5: 实现**

- 断词按 `Character` 走, 不按 Unicode 码位. 汉字和假名各成一个, 其他字母和数字连在一起. 空格和标点跟着前一个词. 只有开头标点的词 (如 "「") 继续接下一个字.
- 分行: 取第一个能放进 3 行的比例, 再在行数不变的前提下找最小的行宽, 让各行长度接近. 都放不下时用最小的比例, 第三行从末尾去掉词, 留一个词宽给省略号.
- 起止时间只由歌词决定, 不记状态.

- [ ] **Step 6: 运行全部测试并提交**

Run: `swift test`
Expected: 全部通过.

```bash
git add Sources Tests && git commit -m "feat: split, fit and time full-screen lyric lines"
```

---

### Task 3: 动效的计算

**Files:**
- Create: `Sources/LyricCore/MotionStyle.swift`, `LineTiming.swift`, `WordMotion.swift`
- Test: `Tests/LyricCoreTests/LineTimingTests.swift`, `WordMotionTests.swift`

**Interfaces:**
- Consumes: `TimedLine` (任务 2)
- Produces (全部 `public`, `Sendable`):

```swift
enum MotionStyle: String, CaseIterable, Codable { case dance, jazz, rock, folk }
enum MotionStrength: String, CaseIterable, Codable { case light, medium, strong; var factor: Double }   // 0.5, 1, 1.5
struct LineTiming {
    init(line: TimedLine, wordCount: Int, style: MotionStyle)
    let enterDuration: TimeInterval
    func appears(_ word: Int) -> TimeInterval                       // 歌曲时间
    func enter(_ word: Int, at time: TimeInterval) -> Double        // 0 还没出现, 1 完全清楚
    /// `nextLength`: 后面那句的时长, nil 表示后面是间奏或不知道.
    func leave(_ word: Int, at time: TimeInterval, nextLength: TimeInterval?) -> Double   // 0 还在, 1 已离开
}
/// 位移和模糊以字号为单位, 角度是度.
struct WordPose: Equatable {
    var opacity = 1.0, x = 0.0, y = 0.0, scale = 1.0, rotation = 0.0, blur = 0.0
    var reveal = 1.0      // 从左到右露出的比例
    var misprint = 0.0    // 套色错开的距离
}
struct WordMotion {
    init(style: MotionStyle, strength: MotionStrength, isReduced: Bool, keepsPixelGrid: Bool)
    /// `beat`: nil 表示没有可信的鼓点, 否则是 0...1 的跳动强弱.
    func pose(word: Int, enter: Double, leave: Double, time: TimeInterval, beat: Double?) -> WordPose
    func lineRotation(at time: TimeInterval) -> Double
}
```

动作数值 (中档, 来自样稿). `enter` 和 `leave` 从 0 走到 1:

| 风格 | 出现时长 | 出现 | 停留 | 离开时长 (+ 每词错开) | 离开 |
|---|---|---|---|---|---|
| dance | 0.34 | y 0.6 到 -0.16 (一半处) 到 0, scale 0.3 到 1.2 到 1 | 没鼓点: y 起伏 0.05, 周期 2.4 秒, 相邻词错开 0.15 周期. 有鼓点: y -0.2 和 -0.08 相间, scale 1.05, 都乘以 `beat` | 0.18 + 0.012 | y -0.7, scale 0.7 |
| jazz | 1.5 | blur 0.19 到 0, x -0.35, y 0.55 到 0, 小角度转正 | y 浮动 0.03 到 0.09, 角度 2.5 以内, 周期 4 到 7 秒, 每词不同 | 1.9 + 0.045 | blur 0.24, x 0.2 到 0.9, y -0.8 到 -1.6, 角度 14 以内, scale 1.25 |
| rock | 0.52 | y -0.42 到 0.07 到 0, 角度 1.4 以内, misprint 0.16 到 0.045 | 词不动, 整句左右 0.7 度, 周期 3 秒 | 0.42 + 0.018 | y 0.35 |
| folk | 0.9 | reveal 0 到 1 | 静止 | 1.0 + 0.02 | 只变淡 |

除 folk 出现时靠 `reveal` 外, 出现都带 opacity 0 到 1. 离开都带 opacity 到 0. 每个词的随机差别由词的序号算出, 同一时刻总得到同样结果. 停留的幅度乘以 `enter`, 免得出现完那一刻跳一下.

- [ ] **Step 1: 写时间测试**

```swift
func timing(_ words: Int, _ length: Double?, _ style: MotionStyle) -> LineTiming {
    LineTiming(line: TimedLine(text: "", start: 100, end: length.map { 100 + $0 }), wordCount: words, style: style)
}
@Test func shortLineSpeedsUp() {
    let line = timing(10, 3, .jazz)
    #expect(abs(line.appears(9) - 101.62) < 0.001)
    #expect(abs(line.enterDuration - 0.63) < 0.001)
}
@Test func longLineKeepsItsPace() {
    let line = timing(5, 6, .jazz)
    #expect(abs(line.appears(4) - 101.8) < 0.001 && line.enterDuration == 1.5)
}
@Test func lastLineTakesPointThreeSecondsPerWord()   // timing(4, nil, .folk): appears(3) 约 100.9, enterDuration 0.9

@Test(arguments: MotionStyle.allCases, [0.1, 1.5, 3, 6, 40]) func isReadableInTime(style: MotionStyle, length: Double) {
    for words in [1, 7, 30] {
        let line = timing(words, length, style)
        #expect(line.enter(words - 1, at: 100 + 0.75 * length + 0.0001) == 1)
        let gone = 100 + length + 0.25 * 2 + 0.0001   // 后面那句长 2 秒
        #expect((0..<words).allSatisfy { line.leave($0, at: gone, nextLength: 2) == 1 })
    }
}
@Test func rewindsWithTheSong() {   // Review Focus 1
    let line = timing(5, 6, .dance)
    #expect(line.enter(4, at: 105) == 1)
    #expect(line.enter(4, at: 100.5) == 0)
}
@Test(arguments: MotionStyle.allCases) func survivesLinesWithoutLength(style: MotionStyle) {   // Review Focus 3
    for line in [timing(5, 0, style), timing(0, 3, style), timing(0, 0, style)] {
        for time in [99.0, 100, 101] {
            #expect(line.enter(0, at: time).isFinite && line.leave(0, at: time, nextLength: 0).isFinite)
        }
    }
}
```

- [ ] **Step 2: 写姿势测试**

```swift
@Test(arguments: MotionStyle.allCases) func startsInvisibleAndEndsGone(style: MotionStyle)
// enter 0: opacity == 0 或 reveal == 0. leave 1: opacity == 0.
@Test func folkIsStillOnceWritten()           // enter 1, 任意时刻: == WordPose()
@Test func strengthScalesMovementOnly() {
    let poses = MotionStrength.allCases.map {
        WordMotion(style: .rock, strength: $0, isReduced: false, keepsPixelGrid: false).pose(word: 0, enter: 1, leave: 1, time: 0, beat: nil)
    }
    #expect(poses.map(\.opacity) == [0, 0, 0])
    #expect(abs(poses[0].y - 0.175) < 0.001 && abs(poses[1].y - 0.35) < 0.001 && abs(poses[2].y - 0.525) < 0.001)
}
@Test func wordsDoNotBounceTogetherWithoutABeat()   // dance, enter 1, beat nil: 某时刻词 0 和词 3 的 y 相差超过 0.02, 且所有 |y| <= 0.05
@Test func danceBouncesOnTheBeat()                  // beat 1: 词 0 和词 1 的 y 是 -0.2 和 -0.08 (顺序不限), scale 1.05. beat 0: y == 0
@Test func reducedMotionOnlyFades()                 // 每种风格, enter 0, 0.5, 1 和 leave 0.5: 除 opacity 外都等于 WordPose(), lineRotation == 0
@Test func pixelGridNeverScalesOrTurns()            // 每种风格: scale == 1, rotation == 0, x == 0, lineRotation == 0
@Test func sameMomentLooksTheSame()                 // 同样输入两次, 结果相等
```

- [ ] **Step 3: 运行, 确认失败**

Run: `swift test --filter "LineTiming|WordMotion"`
Expected: 编译失败, 提示找不到这些类型.

- [ ] **Step 4: 实现**

- 句长 `d`, 词数 `n`: 相邻词间隔 `min(0.6 * d / n, 0.45)`, 没有结束时间时 0.3. 出现时长 `min(自然时长, 0.75 * d - (n - 1) * 间隔)`.
- 离开从 `line.end` 开始. 自然总时长是 `时长 + (n - 1) * 错开`, 上限 `0.25 * nextLength`, 超过时整体按比例压缩.
- 像素字体的 y 由界面取整到屏幕像素, 这里只去掉缩放, 旋转和横移.

- [ ] **Step 5: 运行全部测试并提交**

Run: `swift test`
Expected: 全部通过.

```bash
git add Sources Tests && git commit -m "feat: compute word motion from song time"
```

---

### Task 4: 取色

**Files:**
- Create: `Sources/LyricCore/CoverPalette.swift`
- Test: `Tests/LyricCoreTests/CoverPaletteTests.swift`

**Interfaces:**
- Consumes: `MotionStyle` (任务 3)
- Produces (全部 `public`, `Sendable`):

```swift
struct RGB: Equatable { var red, green, blue: Double   // sRGB, 0...1
    func mixed(with other: RGB, _ amount: Double) -> RGB
    func contrast(with other: RGB) -> Double }         // WCAG 相对亮度
struct CoverPalette: Equatable {
    static let nextLineOpacity = 0.6
    static let peakBrightening = 0.1                   // 随拍子变亮时往白色混多少
    let base: RGB; let blobs: [RGB]                    // 正好 3 个
    let ink: RGB; let isLight: Bool
    static func make(pixels: [RGB], style: MotionStyle) -> CoverPalette
    static func make(imageData: Data?, style: MotionStyle) -> CoverPalette   // 用 ImageIO 缩到 64 x 64 以内
}
```

- [ ] **Step 1: 写测试**

```swift
static let covers: [[RGB]]   // 纯白, 纯黑, 黑白各半, 全灰, 米黄加橙加青, 亮黄加品红, 浅粉加浅绿, 只有 1 个像素, 空数组

@Test(arguments: covers, MotionStyle.allCases) func textIsAlwaysReadable(cover: [RGB], style: MotionStyle) {
    let palette = CoverPalette.make(pixels: cover, style: style)
    #expect(palette.blobs.count == 3)
    let colors = [palette.base] + palette.blobs
    let mixes = colors.flatMap { a in colors.map { a.mixed(with: $0, 0.5) } }
    for color in colors + mixes {
        let peak = palette.isLight ? color : color.mixed(with: RGB(red: 1, green: 1, blue: 1), CoverPalette.peakBrightening)
        #expect(palette.ink.contrast(with: peak) >= 4.5)
        #expect(peak.mixed(with: palette.ink, CoverPalette.nextLineOpacity).contrast(with: peak) >= 3)
    }
}
@Test func onlyFolkIsLight()                     // folk: isLight, ink 比背景暗. 其他: ink 是纯白
@Test func picksDifferentColors()                // 橙 50%, 青 30%, 米黄 20%, style .dance: 三个 blob 的色相各不相同
@Test func fillsUpWithShadesOfOneColor()         // 纯蓝: 三个 blob 深浅不同, 都偏蓝
@Test func contrastMatchesTheStandard()          // 黑白 21, 相同颜色 1
@Test func badImagesFallBackToDarkGray()         // Review Focus 5: nil, Data(), Data("not an image".utf8), 全透明 PNG 都得到 pixels: [] 的结果, 且不崩溃
@Test func readsARealImage()                     // 测试里用 CGContext 画一张 8 x 8 红色 PNG: blob 偏红
```

- [ ] **Step 2: 运行, 确认失败**

Run: `swift test --filter CoverPalette`
Expected: 编译失败, 提示找不到 `CoverPalette`.

- [ ] **Step 3: 实现**

选色照样稿的 `palette()`: 每个通道分 8 格统计, 分数是 `像素数 * (0.04 + 饱和度)`, 依次取和已选颜色距离超过 80 (0...255) 的. 不足三个时用第一个颜色的深浅变化补. 再照样稿的 `show()` 往黑或白混: blob 是 dance 0.22, jazz 0.22, rock 0.3, folk 0.5, base 是 dance 0.72, jazz 0.4, rock 0.5, folk 0.62. 最后继续往同一方向混, 直到每个颜色, 以及任意两个颜色各半的混合色, 都满足测试里的两条对比度. 浅色混合后可能比两边都暗, 所以混合色要单独检查. 半透明像素不计入.

- [ ] **Step 4: 运行全部测试并提交**

Run: `swift test`
Expected: 全部通过.

```bash
git add Sources Tests && git commit -m "feat: derive a readable palette from the cover"
```

---

### Task 5: 画面, 实测动效

**Files:**
- Create: `Sources/LyricCore/StageState.swift`, `FlowClock.swift`, `Sources/LyricBar/StageFonts.swift`, `StageLyrics.swift`, `StageBackground.swift`, `StageView.swift`, `StageCheck.swift`
- Modify: `Sources/LyricBar/Snapshots.swift`, `main.swift`, `docs/notes.md`
- Test: `Tests/LyricCoreTests/StageStateTests.swift`

**Interfaces:**
- Consumes: 任务 2 到 4 的全部类型
- Produces:

```swift
// LyricCore, public, Sendable
struct StageClock: Equatable {
    init(position: TimeInterval, takenAt: Date, isPlaying: Bool, confirmedAt: Date)
    let isPlaying: Bool
    func time(at now: Date) -> TimeInterval   // 离 confirmedAt 超过 10 秒后停住
}
enum StageStatus: Equatable { case idle, permissionNeeded, titleOnly, lyrics }
struct StageCover: Equatable { let id: Int; let data: Data? }   // 只比较 id. data 为 nil 表示读不到
struct StageState: Equatable {
    var status: StageStatus; var track: Track?; var cover: StageCover?
    var lines: StageLines; var clock: StageClock; var offset: TimeInterval; var pausedAt: Date?
}
struct FlowClock { mutating func run(at: Date); mutating func stop(at: Date); func elapsed(at: Date) -> TimeInterval }
enum StageFont: String, CaseIterable, Codable { case followStyle, standard, pixel, script }
struct StageLook: Equatable { var motion: MotionStyle; var strength: MotionStrength; var font: StageFont }

// LyricBar
@MainActor struct StageView: View { init(state: @escaping () -> StageState, look: @escaping () -> StageLook) }
extension StageFont { func font(for text: String, motion: MotionStyle, size: CGFloat) -> NSFont }
```

- [ ] **Step 1: 写时钟测试**

```swift
@Test func clockRunsOnlyWhilePlaying()      // position 30, takenAt 0 秒: 播放时 2 秒后是 32, 暂停时是 30
@Test func clockStopsWithoutConfirmation()  // confirmedAt 4 秒: 14 秒时是 44, 20 秒时仍是 44
@Test func flowPausesAndContinues()         // 0 秒 run, 3 秒 stop, 10 秒 run: 12 秒时 elapsed 是 5
@Test func coversCompareById()
```

Run: `swift test --filter StageState`, Expected: 编译失败. 实现后通过.

- [ ] **Step 2: 写画面**

- 布局: 左右边距 5%, 封面宽 28%, 间隔 10%, 歌词 52%. 当前句底边在画面高度约 64% 处, 往上长. 下一句在它下面, 字号是当前句的 0.42, 不透明度 `CoverPalette.nextLineOpacity`. 封面下面是歌名, 歌手和专辑.
- 字号是屏幕宽的 5.6%, rock 5.1%. 像素字体取不超过它的最大合格字号 (2x 屏幕是 6 的倍数, 1x 是 12 的倍数), 缩小时逐级往下到 60%.
- 自带字体: dance 是 SF Rounded 加 PingFang SC, jazz 是 Didot 斜体加 Songti SC, rock 是 Rockwell Bold 加 PingFang SC, folk 是花体. 花体和像素沿用 `LyricStyle` 的字体选择和 `displayed(_:)`.
- 歌词用一个 `TimelineView(.animation(minimumInterval: 1/60))`, 每次用 `clock.time(at:)` 算出每个词的 `WordPose`. 每个词一个视图. 当前句和正在离开的上一句叠放, 上一句全部离开后不再画.
- 暂停, 看不见窗口时, `TimelineView` 停止刷新.
- 背景是三个大的径向渐变色块, 用渐变代替模糊滤镜. 流动速度照样稿: dance 0.5, jazz 0.16, rock 0.26, folk 0.05. 用 `FlowClock`, 暂停时停住. rock 加一层静态颗粒, 不透明度不超过 0.08.
- 换封面时颜色和封面用 1 秒过渡. 取色放在后台.
- `titleOnly` 时右边显示大号歌名和歌手, 等 0.3 秒再淡入, 免得有缓存歌词时闪一下. `idle` 时显示 "在 '音乐' 里放一首歌". `permissionNeeded` 时显示和歌词岛相同的说明和按钮.
- 封面 `data` 为 nil 时显示灰底音符图标.
- 打开 "减弱动态效果" 时, `WordMotion.isReduced` 为 true, 背景不动.

- [ ] **Step 3: 加 `--snapshot` 图片**

每种风格一张, 1512 x 982, 时间取句子中间和换句后 0.2 秒. 另加: 四种字体, 最长的一句, 没有歌词, 没有封面, 白色, 黑色和黑白封面, `idle`, `permissionNeeded`.

Run: `swift build && .build/debug/LyricBar --snapshot <scratchpad>/stage`
Expected: 逐张查看, 没有截断, 重叠, 看不清的字. 像素字体放大后边缘是整齐的方块.

- [ ] **Step 4: 加 `--stage-check <风格> <秒数>`**

用任务 1 选定的窗口做法打开全屏, 播放自编歌曲, 句长依次是 1.5, 3, 6 秒, 含一句最长的. 用 `NSView.displayLink` 记录帧间隔, 结束后打印: 总帧数, 间隔超过 25 毫秒的比例, 本软件 CPU 平均值.

- [ ] **Step 5: 测性能**

先 `scripts/build-app.sh`, 再对每种风格运行 60 秒: `build/LyricBar.app/Contents/MacOS/LyricBar --stage-check <风格> 60`. 同时每 5 秒记录 `WindowServer` 的 CPU 和 `ioreg -r -c IOAccelerator` 里的显卡占用.

通过标准: 每种风格超过 25 毫秒的帧少于 1%, 本软件 CPU 平均低于 20%. 不通过时先减少同时模糊的词, 再考虑把每个词预先画成图片, 仍不行就停下来.

- [ ] **Step 6: 请用户对照样稿**

用户看四种风格, 以及白色, 黑色, 黑白封面. 按反馈调整数值. **用户不满意或性能不达标, 就停下来商量, 不做后面的任务.**

- [ ] **Step 7: 记录结果并提交**

数字写进 `docs/notes.md`.

```bash
git add -A && git commit -m "feat: draw the full-screen lyrics"
```

---

### Task 6: 接上 "音乐" 的播放状态

**Files:**
- Modify: `Sources/LyricCore/Models.swift`, `IslandModel.swift`, `Sources/LyricBar/MusicPlayer.swift`, `DemoPlayer.swift`
- Test: `Tests/LyricCoreTests/IslandModelTests.swift`

**Interfaces:**
- Consumes: `StageState`, `StageClock`, `StageCover`, `LyricTimeline.stageLines(at:)`
- Produces:

```swift
// Track 新增, 不参与 isSameSong 和 key
init(title:artist:album:duration:albumArtist: String = "", genre: String = "")
// IslandModel 新增
public private(set) var stage: StageState
public var isStageVisible: Bool      // true 时歌词岛隐藏
init(player:lyrics:offsets:artworkRetries: [Duration] = [.seconds(1), .seconds(3), .seconds(10)])
```

- [ ] **Step 1: 写测试**

`FakePlayer.artwork()` 改成可以设定每次返回什么, 也可以按歌名卡住, 默认仍返回 `Data([1])`.

```swift
@Test func stageShowsLyricsAtOnce()             // 0 秒读到歌, 歌词找到后立刻 status == .lyrics, 不等 2 秒
@Test func stageStaysWhenPaused()               // 暂停 5 秒: 岛是 .collapsed, stage.status == .lyrics, clock.isPlaying == false, pausedAt 是暂停那刻
@Test func stageLinesFollowTheTimeline()        // position 25: current == TimedLine("乙", 20, 27)
@Test func stageClockIncludesBothOffsets()      // 位置 15, 单曲 +0.5, 全局 -2: clock.time(at: 0 秒) == 13.5, offset == 0.5
@Test func visibleStageHidesTheIsland() {
    model.isStageVisible = true
    #expect(model.content == .hidden && model.stage.status == .lyrics && !model.isUserHidden)
    model.isStageVisible = false
    #expect(model.content != .hidden)
}
@Test func stageReportsPermissionWhileIslandIsHidden()   // permissionDenied 且 isBlocked: content .hidden, stage.status == .permissionNeeded
@Test func stageIsIdleWithoutMusic()                     // notRunning: .idle, track nil, cover nil
@Test func stageShowsTitleWithoutLyrics()                // .notFound, .failed, 还没查完: 都是 .titleOnly
@Test func coverStaysUntilTheNextOneArrives()            // 切歌后新封面卡住: cover.id 不变. 放行后 id 改变
@Test func coverIsGivenUpAfterAllRetries()               // artworkRetries: [.zero, .zero], 一直 nil: 共读 3 次, 之后 cover.data == nil 且 id 改变
@Test func lateCoverOfASkippedSongIsIgnored()            // Review Focus 2: 歌一封面卡住, 切到歌二并得到封面, 再放行歌一: cover 仍是歌二的
@Test func genreArrivingLaterKeepsTheSong()              // 先读到没有曲风的歌一, 再读到有曲风的: stage.track.genre 更新, 歌词只查了一次
@Test func genreIsNotLostToAPoorerReading()              // 顺序反过来: 曲风保留
```

- [ ] **Step 2: 运行, 确认失败**

Run: `swift test --filter IslandModel`
Expected: 编译失败, 提示找不到 `stage`, `isStageVisible`.

- [ ] **Step 3: 实现**

- `stage` 在 `update(now:)` 里算, 值变了才赋值. `clock.confirmedAt` 是 `clockConfirmedAt`.
- `isStageVisible` 只加进 `isSuppressed`. 歌词岛自己的 `artwork` 行为不变.
- 封面读完或放弃后调用 `update` 和 `onScheduleChange`.
- `MusicPlayer` 的脚本多读 `album artist` 和 `genre`. 这两项单独放在一个 `try` 里, 读不到就是空文字, 不影响其他信息. 通知里的 `Album Artist` 和 `Genre` 有就用.
- `DemoPlayer` 的四首歌分别填 `Pop`, `Rock`, `Jazz`, `Dance`.

- [ ] **Step 4: 运行全部测试, 用 `--probe` 看真实数据, 提交**

Run: `swift test`
Expected: 全部通过, 原有的歌词岛测试没有改动.

"音乐" 正在播放时运行 `build/LyricBar.app/Contents/MacOS/LyricBar --probe` (重新打包后), Expected: 能看到曲风和专辑歌手. 没在播放就留到任务 11.

```bash
git add Sources Tests && git commit -m "feat: provide full-screen state from the island model"
```

---

### Task 7: 曲风和专辑设置

**Files:**
- Create: `Sources/LyricCore/AlbumLook.swift`
- Modify: `Sources/LyricCore/MotionStyle.swift`
- Test: `Tests/LyricCoreTests/AlbumLookTests.swift`

**Interfaces:**
- Consumes: `StageLook`, `StageFont`, `Track.genre`, `Track.albumArtist`, `LyricsMatcher.normalize`
- Produces:

```swift
extension MotionStyle { public init(genre: String) }
@MainActor public final class AlbumLookStore {
    public init(defaults: UserDefaults)
    public func look(for track: Track?) -> StageLook        // 没改过的项: 风格看曲风, 中档, 跟随风格
    public func setMotion(_: MotionStyle, for: Track)
    public func setStrength(_: MotionStrength, for: Track)
    public func setFont(_: StageFont, for: Track)
}
```

- [ ] **Step 1: 写测试**

```swift
@Test(arguments: [
    ("Rock", .rock), ("Alternative", .rock), ("Heavy Metal", .rock), ("Punk", .rock), ("Pop/Rock", .rock),
    ("摇滚", .rock), ("另类音乐", .rock), ("Alternatif", .rock), ("Métal", .rock),
    ("Jazz", .jazz), ("Blues", .jazz), ("R&B/Soul", .jazz), ("爵士乐", .jazz), ("蓝调", .jazz), ("節奏藍調", .jazz),
    ("Dance", .dance), ("Electronic", .dance), ("Hip-Hop/Rap", .dance), ("Disco", .dance), ("K-Pop", .dance),
    ("舞曲", .dance), ("电子音乐", .dance), ("嘻哈", .dance), ("Électronique", .dance),
    ("Dance Rock", .rock),                    // 同时符合时按顺序取第一个
    ("Pop", .folk), ("Mandopop", .folk), ("国语流行", .folk), ("Variété française", .folk), ("", .folk),
] as [(String, MotionStyle)]) func mapsGenres(genre: String, style: MotionStyle) {
    #expect(MotionStyle(genre: genre) == style)
}
@Test func choicesBelongToTheAlbum()           // 同专辑另一首歌: 得到同样的风格. 另一张专辑: 默认值
@Test func compilationSharesOneLook()          // albumArtist "群星", 两首歌手不同: 共用
@Test func choicesSurviveARestart()            // 用同一个 UserDefaults 新建 store
@Test func untouchedChoicesFollowTheGenre()    // 只改过字体的专辑, 曲风从空变成 Rock: motion 变成 .rock, 字体保留
@Test func songsWithoutAlbumAreNotSaved()      // 改动立刻有效, 重新建 store 后回到默认. 另一首没有专辑名的歌不受影响
@Test func noTrackUsesDefaults()               // nil: folk, medium, followStyle
```

- [ ] **Step 2: 运行, 确认失败; 实现; 再运行**

Run: `swift test --filter AlbumLook`
Expected: 先编译失败, 实现后通过. 比较曲风前去掉大小写和重音.

- [ ] **Step 3: 运行全部测试并提交**

```bash
git add Sources Tests && git commit -m "feat: choose motion by genre and remember it per album"
```

---

### Task 8: 窗口, 按键, 控制条, 菜单

**Files:**
- Create: `Sources/LyricCore/StageKeys.swift`, `StageAwake.swift`, `Sources/LyricBar/StageWindow.swift`, `StageControls.swift`
- Modify: `Sources/LyricBar/AppDelegate.swift`, `StageView.swift`
- Test: `Tests/LyricCoreTests/StageKeysTests.swift`, `StageAwakeTests.swift`

**Interfaces:**
- Consumes: `IslandModel.stage`, `isStageVisible`, `send`, `adjustOffset`, `resetOffset`; `AlbumLookStore`; `StageView`
- Produces:

```swift
// LyricCore, public
enum StageCommand: Equatable { case player(PlayerCommand), nudge(TimeInterval), close }
enum StageKeys { static func command(keyCode: UInt16, characters: String, isRepeat: Bool, hasModifiers: Bool) -> StageCommand? }
enum StageAwake { static func keepsDisplayOn(isVisible: Bool, state: StageState, now: Date) -> Bool }
// LyricBar
@MainActor final class StageWindow {
    init(content: some View, onCommand: @escaping (StageCommand) -> Void)
    var onVisibilityChange: ((Bool) -> Void)?
    var isOpen: Bool { get }
    func open(); func close()
    func keepDisplayOn(_ isOn: Bool)
}
```

- [ ] **Step 1: 写测试**

```swift
@Test func mapsKeys() {
    #expect(command(49, " ") == .player(.playPause))
    #expect(command(45, "n") == .player(.next) && command(45, "N") == .player(.next))
    #expect(command(35, "p") == .player(.previous))
    #expect(command(123, "") == .nudge(-0.5) && command(124, "") == .nudge(0.5))
    #expect(command(53, "") == .close && command(0, "a") == nil)
}
@Test func holdingAKeyActsOnce()       // Review Focus 4: isRepeat 时空格, n, p, Esc 都是 nil, 左右方向键仍有效
@Test func leavesShortcutsAlone()      // hasModifiers 时都是 nil
@Test func keepsDisplayOnWhilePlaying()        // 可见且播放: true. 不可见: false
@Test func letsDisplaySleepAfterALongPause()   // 暂停 9 分 59 秒: true, 10 分钟: false
@Test func letsDisplaySleepWithoutMusic()      // idle, permissionNeeded: false
```

- [ ] **Step 2: 运行, 确认失败; 实现; 再运行**

Run: `swift test --filter "StageKeys|StageAwake"`
Expected: 先编译失败, 实现后通过.

- [ ] **Step 3: 写窗口**

- 用任务 1 选定的做法, 在鼠标所在的屏幕打开. 打开前记下最前面的软件, 退出后激活它.
- 看得见 = `occlusionState` 含 `.visible` 且 `isOnActiveSpace`. 变化时通知 `onVisibilityChange`.
- 所在屏幕被拔掉时关闭.
- `StageCheck` 改用 `StageWindow`, 删掉它自己开窗口的代码.
- 屏幕常亮用 `ProcessInfo.beginActivity(.idleDisplaySleepDisabled)`.

- [ ] **Step 4: 写控制条**

- 从左到右: 上一首, 暂停, 下一首, 慢 0.5 秒, 当前快慢 (点一下归零), 快 0.5 秒, 风格, 档位, 字体, 退出. 文字: 风格 "Dance pop, 爵士, 摇滚, 民谣", 档位 "轻, 中, 强", 字体 "跟随风格, 默认, 像素, 花体".
- 鼠标移动时出现, 3 秒不动就和鼠标指针一起隐藏. 菜单打开时不隐藏. 点过按钮后, 空格仍是暂停, 不能触发刚点过的按钮.

- [ ] **Step 5: 接到 `AppDelegate`**

- 菜单第一项 "全屏歌词", 开着时打勾, 再选一次关闭.
- `onVisibilityChange` 设置 `model.isStageVisible` 并更新. 每次 `finishUpdate` 里按 `StageAwake` 设置屏幕常亮.
- 命令转给 `model`. 快慢和歌词岛是同一个设置.

- [ ] **Step 6: 用 `--demo` 检查**

Run: `swift test && scripts/build-app.sh && build/LyricBar.app/Contents/MacOS/LyricBar --demo`
Expected: 从菜单打开全屏; 按键和控制条都有效; 全屏时岛消失, 滑到别的桌面时岛出现, 退出后恢复; `pmset -g assertions` 只在播放且看得见时有 LyricBar 的 `PreventUserIdleDisplaySleep`.

- [ ] **Step 7: 提交**

```bash
git add Sources Tests && git commit -m "feat: open full-screen lyrics from the menu"
```

---

### Task 9: 鼓点分析, 实测

**Files:**
- Create: `Sources/LyricCore/BeatDetector.swift`, `Sources/LyricBar/MusicAudioTap.swift`, `AudioProbe.swift`
- Modify: `Support/Info.plist`, `Sources/LyricBar/main.swift`, `docs/notes.md`
- Test: `Tests/LyricCoreTests/BeatDetectorTests.swift`

**Interfaces:**
- Produces:

```swift
public struct BeatDetector: Sendable {
    public init(sampleRate: Double)
    /// 单声道声音, 可以任意长短分段送入. 返回新鼓点离开始送入的秒数.
    public mutating func process(_ samples: [Float]) -> [TimeInterval]
    public private(set) var silentFor: TimeInterval   // 连续静音多久了
}
enum TapTarget { case music, process(pid_t) }
final class MusicAudioTap: @unchecked Sendable {
    init(target: TapTarget, onAudio: @escaping @Sendable (_ mono: [Float], _ sampleRate: Double, _ startedAt: Date) -> Void)
    func start() throws; func stop()
}
```

- [ ] **Step 1: 写测试**

声音由测试生成: 鼓点是 60 Hz, 长 0.12 秒的衰减正弦.

```swift
@Test(arguments: [70.0, 100, 122, 160]) func findsKicks(bpm: Double)
// 30 秒鼓点加小声白噪声和持续的 220 Hz 和弦: 前 3 秒之后至少 90% 的鼓点在 0.05 秒内被找到, 多出来的少于 5%
@Test func chunkSizeDoesNotMatter()       // 每次 37, 512, 4800 个采样: 结果相差不超过 0.02 秒
@Test func silenceHasNoBeats()            // 10 秒 0: 没有鼓点, silentFor 约 10
@Test func steadyBassHasNoBeats()         // 10 秒 60 Hz 正弦: 1 秒之后没有鼓点, silentFor == 0
@Test func quietSongsStillCount()         // 同样的鼓点, 音量是 5%: 仍满足第一条
```

- [ ] **Step 2: 运行, 确认失败; 实现; 再运行**

Run: `swift test --filter BeatDetector`
Expected: 先编译失败, 实现后通过. 方法: 150 Hz 低通, 每 10 毫秒算一次能量, 能量的上升超过最近 1.5 秒的平均加若干倍标准差时算一个鼓点, 两个鼓点至少隔 0.25 秒.

- [ ] **Step 3: 写 `MusicAudioTap`**

`CATapDescription` 只含目标进程, 不静音原来的声音. `.music` 用 `bundleIDs = ["com.apple.Music"]` 并打开 `isProcessRestoreEnabled`. 默认输出设备变化时重建. 时间取回调里的 host time. `Info.plist` 加 `NSAudioCaptureUsageDescription`: "用来听 '音乐' 里的鼓点, 让歌词跟着跳. 声音只在这台电脑上分析, 不保存."

- [ ] **Step 4: 写 `--probe-audio [pid] <输出文件>`**

不带 pid 时听 "音乐", 带 pid 时听那个进程. 运行 40 秒, 写出每秒音量, 每个鼓点的时间, 静音时长. 再把鼓点按 20 秒一段对到最接近的等距节拍上, 写出: 落在 0.08 秒内的节拍比例, 多出来的比例.

- [ ] **Step 5: 用不受保护的声音试**

生成一段 120 BPM 的鼓点文件, 用 `afplay` 播放, 对它的 pid 运行探针. 必须用 `open -n build/LyricBar.app --args ...` 启动, 这样系统询问的是 LyricBar 而不是终端. 由用户点允许. Expected: 至少 80% 落在 0.08 秒内.

- [ ] **Step 6: 和用户一起测 "音乐"**

用户放 3 首节奏稳定, 快慢不同的流媒体歌曲, 每首运行一次. 第三首中途切换一次输出设备.

通过标准: 每首至少 80% 落在 0.08 秒内, 多出来的少于 10%, 切换设备后仍有鼓点. 真实歌曲没有标准答案, 所以比的是它和等距节拍是否一致, 最后还要用户在任务 10 里看着觉得准.

- [ ] **Step 7: 记录结果并决定**

数字写进 `docs/notes.md`. **不通过: 删除 `MusicAudioTap`, `AudioProbe`, `BeatDetector` 和 Info.plist 的那一项, 设计第 6 节写明原因, 跳过任务 10.** 通过: 删除 `AudioProbe` 和 `--probe-audio`.

- [ ] **Step 8: 提交**

```bash
git add -A && git commit -m "feat: detect beats in what Music plays"
```

不通过时用 `docs: record that beats cannot be read from Music`.

---

### Task 10: 画面跟着鼓点

**Files:**
- Create: `Sources/LyricCore/BeatFollower.swift`
- Modify: `Sources/LyricBar/StageView.swift`, `StageLyrics.swift`, `StageBackground.swift`, `StageControls.swift`, `AppDelegate.swift`
- Test: `Tests/LyricCoreTests/BeatFollowerTests.swift`

**Interfaces:**
- Consumes: `BeatDetector`, `MusicAudioTap`, `WordMotion.pose(beat:)`, `CoverPalette.peakBrightening`
- Produces:

```swift
public struct BeatFollower: Equatable, Sendable {
    public init(delay: TimeInterval)                       // 声音比软件听到的晚多少
    public mutating func add(_ beat: Date)
    public func pulse(at now: Date) -> Double?             // nil: 没有可信的鼓点
    public func light(at now: Date) -> Double              // 背景变亮, 0...1
}
```

- [ ] **Step 1: 写测试**

```swift
@Test func needsSeveralBeatsFirst()        // 3 个鼓点: nil. 8 个等距鼓点: 刚到鼓点时 1, 0.33 秒后接近 0
@Test func irregularBeatsAreNotTrusted()   // 间隔 0.3, 1.1, 0.4, 0.9 ...: nil
@Test func givesUpWhenBeatsStop()          // 最后一个鼓点 3 秒后: nil, light 0
@Test func waitsForTheSpeaker()            // delay 2: 鼓点后 2 秒才跳
@Test func lightsAtMostTwicePerSecond()    // 100 BPM: 每拍亮. 122 和 160 BPM: 隔一拍亮
```

- [ ] **Step 2: 运行, 确认失败; 实现; 再运行**

Run: `swift test --filter BeatFollower`
Expected: 先编译失败, 实现后通过.

- [ ] **Step 3: 接到画面**

- 控制条加开关 "跟着鼓点", 默认关, 记在 `UserDefaults`. 只有开关打开, 全屏看得见, 正在播放时才启动 `MusicAudioTap`.
- `delay` 是 `max(0, -globalOffset)`.
- dance: 词跟着跳, 封面最多放大到 1.035, 背景按 `light` 变亮, 最多 `peakBrightening`. 其他风格不受鼓点影响.
- 在播放但连续 5 秒静音: 开关旁边显示 "听不到声音, 可能没有允许录制" 和打开系统设置的按钮, 画面改用轻柔起伏.
- 打开 "减弱动态效果" 时不跳, 背景不变亮.

- [ ] **Step 4: 请用户放一首舞曲看**

Expected: 用户觉得踩得准. 觉得乱就按任务 9 "不通过" 处理.

- [ ] **Step 5: 运行全部测试并提交**

```bash
git add Sources Tests && git commit -m "feat: let dance lyrics follow the beat"
```

---

### Task 11: 说明, 安装, 整体检查

**Files:**
- Modify: `README.md`, `Support/Info.plist` (版本 1.1), `docs/ROADMAP.md`, `docs/notes.md`, 本计划的执行情况表

- [ ] **Step 1: 更新 README**

加全屏歌词的打开方法, 按键表, 风格怎么选, "跟着鼓点" 的权限说明 (做了才写).

- [ ] **Step 2: 安装**

先退出旧版 (只停止自己启动的那个进程, 否则请用户退出), 再运行 `swift test && scripts/build-app.sh --install`.

- [ ] **Step 3: 人工检查**

用真实的 "音乐", 逐项记录通过或没查:

- 四种风格, 四种字体, 三个档位. 换专辑再换回来, 选择还在.
- 切歌, 拖进度, 单曲循环, 暂停很久再继续.
- 同专辑连续播放时封面和背景不闪. 换专辑时约 1 秒过渡.
- 没有歌词的歌, 电台, 很长的句子, 浅色和黑白封面.
- 断网, 退出 "音乐", 滑到别的桌面, 锁屏后回来, 外接屏幕, 拔掉外接屏幕.
- 退出全屏后, 焦点和歌词岛都恢复.
- 全屏播放 60 秒的 CPU 平均值, 关闭全屏后 60 秒的 CPU 平均值 (和现在的约 1.9% 比较).

- [ ] **Step 4: 更新文档并提交**

```bash
git add -A && git commit -m "docs: describe full-screen lyrics"
```

合并到 `main` 和推送到 GitHub 都要先得到用户同意.
