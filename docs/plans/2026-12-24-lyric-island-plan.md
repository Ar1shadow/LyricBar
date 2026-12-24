# 歌词岛实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

## 执行情况

| 任务 | 状态 | 备注 |
|---|---|---|
| 1 建仓库, 实测可行性 | 完成 | 三种歌曲都能读到. 读取要放后台, 全屏判断改用未公开接口, 见 notes 13, 15 到 18 |
| 2 歌词解析和时间轴 | 完成 |  |
| 3 找歌词 | 完成 |  |
| 4 岛的状态和尺寸 | 完成 |  |
| 5 读取和控制 "音乐" | 完成 |  |
| 6 总控 | 完成 |  |
| 7 三种字体风格 | 完成 | 字体已下载并校验 |
| 8 窗口和界面 | 完成 | 加了 "..." 菜单按钮, 见 notes 19 |
| 9 打包, 安装, 整体检查 | 部分完成 | 已安装. 断网, 合盖, 拒绝权限, 播放中退出 "音乐", 冷门歌还没逐项人工检查 |

**Goal:** 在 Mac 刘海处用两行显示 Apple Music 当前歌词, 悬停刘海可展开看歌曲信息和切歌.

**Architecture:** 一个 Swift 包分两层. `LyricCore` 不碰界面, 负责解析, 找歌词, 时间轴和状态, 全部可自动测试. `LyricBar` 是软件本身, 负责访问 "音乐", 窗口, 字体和菜单. 时间一律由外部传入, 测试不需要等待.

**Tech Stack:** Swift 6, SwiftUI, AppKit, Swift Testing, Swift Package Manager. 无第三方代码库.

**Spec:** [2026-12-24-lyric-island-design.md](2026-12-24-lyric-island-design.md)

## Global Constraints

- 最低 macOS 26. 只支持带刘海的内置屏幕. 刘海尺寸运行时读取, 不写死.
- 不使用第三方代码库. 唯一的外部文件是 Fusion Pixel 字体, 下载前必须得到用户同意.
- Bundle ID `local.lyricbar.app`, 名称 `LyricBar`. 无 Dock 图标, 不做开机自启动.
- 访问 `com.apple.Music` 前必须确认它在运行. 任何情况下都不能把它打开.
- 发给 LRCLIB 的只有歌名, 歌手, 专辑, 时长. 请求头 `User-Agent: LyricBar/1.0`, 不带个人信息.
- 仓库里的测试和示例只用自编歌词, 不放真实歌词.
- 窗口不接受键盘焦点, 不让前面的软件失去焦点.
- 界面文字用中文, 标点一律半角.
- 不做逐字点亮, 翻译, 其他播放器.

## Review Focus

1. 拖动进度条或单曲循环后, 歌词应跳到新位置, 而不是停在旧句子. (任务 6)
2. 快速连续切歌时, 上一首迟到的歌词不能显示在新歌上. (任务 6)
3. 播放中退出 "音乐", 岛应消失, 且 "音乐" 不会被重新打开. (任务 5, 6)
4. 电台等没有时长的歌曲, 应只显示歌名和歌手, 不查询也不乱配歌词. (任务 3)
5. 歌词文件有 Windows 换行, 一行多个时间, 顺序错乱时, 仍应正常显示. (任务 2)

## 文件

```
Package.swift
Sources/LyricCore/
  Models.swift          Track, PlayerState, PlayerReading, LyricLine 等共用类型
  LRCParser.swift       LRC 文本 -> [LyricLine]
  LyricTimeline.swift   时间 -> 当前句和下一句
  LyricsMatcher.swift   从候选里挑对的歌词
  LRCLIBClient.swift    网络请求
  LyricsStore.swift     本机缓存和每首歌的偏移
  LyricsService.swift   按顺序找歌词
  IslandContent.swift   当前该显示哪种样子
  IslandLayout.swift    岛的尺寸和长句处理
  IslandModel.swift     总控
Sources/LyricBar/
  main.swift, AppDelegate.swift   启动, 菜单栏图标, 定时
  MusicPlayer.swift     和 "音乐" 打交道的唯一文件
  DemoPlayer.swift      自编歌曲, 用来检查界面
  LyricStyle.swift      三种风格的字体
  LyricLabel.swift      画一行歌词
  IslandWindow.swift    岛的窗口, 刘海热区, 屏幕和全屏判断
  IslandView.swift      平时和展开的界面
  Resources/Fonts/      Fusion Pixel 字体和许可证
Tests/LyricCoreTests/   每个 LyricCore 文件对应一个测试文件
Support/Info.plist
scripts/build-app.sh
```

---

### Task 1: 建仓库, 实测可行性

**Files:**
- Create: `.gitignore`, `spikes/probe-music.swift`, `spikes/probe-window.swift`
- Modify: `docs/notes.md`

`spikes/` 是一次性代码, 本任务结束时删除, 不得拷进正式代码.

- [ ] **Step 1: 建仓库**

`.gitignore` 内容: `.build/`, `build/`, `.superpowers/`, `.DS_Store`.

```bash
git init -b main && git add .gitignore docs && git commit -m "docs: add design and plan" && git switch -c feat/first-version
```

- [ ] **Step 2: 写 `probe-music.swift`**

确认 "音乐" 在运行后, 用 `NSAppleScript` 一次读取 `name, artist, album, duration` (current track), `player state`, `player position`, 以及 `raw data of artwork 1` 的字节数. 脚本包在 `with timeout of 1 second` 里. 连续读 20 次, 每次间隔 0.5 秒, 打印: 读取结果, 错误编号, 单次耗时的中位数和最大值, 进度与本机时钟的最大偏差. 同时监听 `DistributedNotificationCenter` 的 `com.apple.Music.playerInfo`, 打印收到的字段名.

- [ ] **Step 3: 和用户一起测三种歌曲**

系统会弹出允许控制 "音乐" 的提示, 由用户点击. 这次授权给的是运行脚本的软件, 不是以后的 LyricBar. 请用户依次播放: 资料库里的歌, 不在资料库的流媒体歌曲, 自动播放或电台歌曲. 每种运行一次: `swift spikes/probe-music.swift`. 期间请用户暂停一次, 切歌一次.

通过标准:
- 三种歌曲的歌名, 歌手, 状态, 进度都读得到, 前两种还有时长.
- 进度最大偏差不超过 0.3 秒.
- 暂停和切歌各收到一次通知.
- 单次读取耗时中位数不超过 20 毫秒.

曲目信息读不到但通知里有时, 用通知里的信息, 仍算通过, 在备注里写明. 封面读不到不算失败.

- [ ] **Step 4: 写 `probe-window.swift` 并测试**

一个 340 x 78 的黑色 `NSPanel` 加一个 185 x 32 的透明热区 `NSPanel`, 都用 `.nonactivatingPanel`, 层级高于菜单栏, `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]`. 黑色窗口平时 `ignoresMouseEvents = true`, 热区收到悬停后改为 `false` 并显示一个按钮.

通过标准:
- 黑色窗口盖住菜单栏, 与刘海连成一片.
- 平时点黑色区域, 下面的窗口能收到点击.
- 热区悬停有反应. 点按钮一次就生效, 且前面的软件仍有键盘焦点.
- 进入全屏后窗口消失. 若不消失, 试 `NSApp.currentSystemPresentationOptions` 能否判断全屏, 记下可用的办法.

- [ ] **Step 5: 记录结果并决定是否继续**

结果写进 `docs/notes.md` 第 13 条, 并补一条窗口的结论. **曲目信息, 进度, 或窗口任何一项不通过, 就停下来找用户商量, 不做后面的任务.**

- [ ] **Step 6: 删除 `spikes/` 并提交**

```bash
git add -A && git commit -m "docs: record feasibility results"
```

---

### Task 2: 歌词解析和时间轴

**Files:**
- Create: `Package.swift`, `Sources/LyricCore/Models.swift`, `LRCParser.swift`, `LyricTimeline.swift`, `Sources/LyricBar/main.swift` (只含一行占位输出)
- Test: `Tests/LyricCoreTests/LRCParserTests.swift`, `LyricTimelineTests.swift`

**Interfaces:**
- Produces (全部 `public`, `Sendable`):

```swift
struct Track: Equatable { let title, artist, album: String; let duration: TimeInterval }  // 未知时长为 0
enum PlayerState { case playing, paused, stopped }
struct PlayerSnapshot: Equatable { let track: Track?; let state: PlayerState; let position: TimeInterval; let takenAt: Date
  func position(at now: Date) -> TimeInterval }   // 播放中随 now 增长, 否则不变
enum PlayerReading: Equatable { case notRunning, permissionDenied, unavailable, snapshot(PlayerSnapshot) }
struct LyricLine: Equatable, Codable { let time: TimeInterval; let text: String }  // 空行 text 为 ""
enum LRCParser { static func parse(_ text: String) -> [LyricLine] }
struct LyricFrame: Equatable { let current: String?; let next: String? }
struct LyricTimeline { init(lines: [LyricLine])
  func frame(at time: TimeInterval) -> LyricFrame
  func nextChange(after time: TimeInterval) -> TimeInterval? }
```

- [ ] **Step 1: 写解析测试**

```swift
@Test func parsesTwoAndThreeDigitFractions() {
  #expect(LRCParser.parse("[00:01.50]一\n[01:02.345]二") == [.init(time: 1.5, text: "一"), .init(time: 62.345, text: "二")])
}
@Test func handlesCRLFMultipleStampsAndDisorder() {
  #expect(LRCParser.parse("[00:09.00]尾\r\n[00:05.00][00:01.00] 副歌 \r\n") ==
    [.init(time: 1, text: "副歌"), .init(time: 5, text: "副歌"), .init(time: 9, text: "尾")])
}
@Test func keepsTimedBlanksAndSkipsMetadata() {
  #expect(LRCParser.parse("[ar:某人]\n没有时间\n[00:03.00]") == [.init(time: 3, text: "")])
}
@Test func returnsEmptyForUntimedText() { #expect(LRCParser.parse("一\n二").isEmpty) }
```

- [ ] **Step 2: 写时间轴测试**

```swift
let t = LyricTimeline(lines: [.init(time: 10, text: "甲"), .init(time: 20, text: "乙"), .init(time: 24, text: ""),
  .init(time: 27, text: "丙"), .init(time: 30, text: ""), .init(time: 40, text: "丁"), .init(time: 45, text: "")])
@Test(arguments: [
  (0.0, nil, "甲"),      // 前奏
  (19.0, "甲", "乙"),    // 慢歌, 没有空行就不算间奏
  (25.0, "乙", "丙"),    // 空行后只隔 3 秒, 保留当前句
  (31.0, nil, "丁"),     // 空行后隔 10 秒, 间奏
  (41.0, "丁", nil),
  (50.0, "丁", nil),     // 结尾空行后保留最后一句
] as [(Double, String?, String?)])
func frames(at time: Double, current: String?, next: String?) {
  #expect(t.frame(at: time) == LyricFrame(current: current, next: next))
}
@Test func nextChangeIsStrictlyLater() { #expect(t.nextChange(after: 10) == 20); #expect(t.nextChange(after: 45) == nil) }
@Test func exactlyFiveSecondsIsNotInterlude() {
  let s = LyricTimeline(lines: [.init(time: 1, text: "甲"), .init(time: 5, text: ""), .init(time: 10, text: "乙")])
  #expect(s.frame(at: 6) == LyricFrame(current: "甲", next: "乙"))
}
@Test func pausedPositionDoesNotAdvance()  // paused 的 snapshot, 5 秒后 position(at:) 不变; playing 的增加 5
```

连续多个空行按第一个空行计时.

- [ ] **Step 3: 运行, 确认失败.** Run: `swift test`. Expected: 编译失败, 找不到类型.
- [ ] **Step 4: 按上面的接口实现三个文件**
- [ ] **Step 5: 运行, 确认通过.** Run: `swift test`. Expected: 全部通过.
- [ ] **Step 6: 提交.** `git add -A && git commit -m "feat: parse lyrics and compute current line"`

---

### Task 3: 找歌词

**Files:**
- Create: `Sources/LyricCore/LyricsMatcher.swift`, `LRCLIBClient.swift`, `LyricsStore.swift`, `LyricsService.swift`
- Test: 同名的四个测试文件

**Interfaces:**
- Consumes: `Track`, `LyricLine`, `LRCParser`
- Produces:

```swift
struct LRCLIBRecord: Codable, Equatable, Sendable { let trackName, artistName: String; let albumName: String?
  let duration: Double; let instrumental: Bool; let syncedLyrics: String? }
enum LyricsMatcher {
  static func normalize(_ s: String) -> String
  static func strippedTitle(_ s: String) -> String
  static func best(in records: [LRCLIBRecord], for track: Track) -> LRCLIBRecord? }
protocol HTTPFetching: Sendable { func get(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) }
struct LRCLIBClient { init(http: any HTTPFetching)
  func get(_ track: Track) async throws -> LRCLIBRecord?      // 404 返回 nil
  func search(title: String, artist: String) async throws -> [LRCLIBRecord] }
extension Track { var key: String }                            // 归一化歌名|归一化歌手|取整时长
actor LyricsStore { init(directory: URL)
  func load(_ key: String, now: Date) -> LyricsResult?; func save(_ r: LyricsResult, key: String, now: Date) }
enum LyricsResult: Equatable, Sendable { case found([LyricLine]), notFound, failed }
protocol LyricsProviding: Sendable { func lyrics(for track: Track, now: Date) async -> LyricsResult }
struct LyricsService: LyricsProviding { init(client: LRCLIBClient, store: LyricsStore) }
@MainActor final class OffsetStore { init(defaults: UserDefaults)
  subscript(key: String) -> TimeInterval { get set } }          // 默认 0, 设为 0 时删除该项
```

- [ ] **Step 1: 写挑选测试**

`normalize`: 小写, 全角转半角, 去重音, 繁体转简体 (`StringTransform("Hant-Hans")`), 去掉空格和标点.

```swift
@Test func normalizes() { #expect(LyricsMatcher.normalize("Ｄernière  Danse!") == "dernieredanse"); #expect(LyricsMatcher.normalize("後來") == "后来") }
@Test(arguments: [("Song (feat. A)", "Song"), ("Song [ft. A]", "Song"), ("Song - Remastered 2011", "Song"), ("Song (2011 Remaster)", "Song"),
  ("Song (Live)", "Song (Live)"), ("Song - Acoustic", "Song - Acoustic"), ("Song (Remix)", "Song (Remix)")])
func stripsOnlyFeatAndRemaster(input: String, expected: String) { #expect(LyricsMatcher.strippedTitle(input) == expected) }
```

`best` 的测试, 目标是 `Track(title: "歌", artist: "甲", album: "专辑", duration: 200)`:
- `rejectsDurationOver2Seconds`: 202.5 返回 nil, 202 被选中.
- `rejectsWrongTitleOrArtist`: 歌名或歌手不同返回 nil. "歌 (Live)" 不匹配 "歌".
- `rejectsWithoutSyncedLyrics`: `syncedLyrics` 为 nil 或空返回 nil.
- `prefersSameAlbumThenClosestDuration`: 专辑相同且差 1.5 秒的, 胜过专辑不同且差 0 秒的. 专辑都不同时选差得最少的.
- `matchesJointArtists`: "甲 & 乙" 匹配 "甲" 和 "甲, 乙". 按 `&`, `,`, `/`, `、`, `feat`, `ft` 拆开后有一个相同就算. "周杰倫 Jay Chou" 匹配 "周杰伦" (归一化后一方包含另一方, 且较短的至少 2 个字符).

- [ ] **Step 2: 写网络, 缓存和流程测试**

用假的 `HTTPFetching` 记录请求并返回预设内容.

- `sendsOnlyAllowedFields`: get 的参数名恰好是 `track_name, artist_name, album_name, duration`, 时长取整. search 的恰好是 `track_name, artist_name`. `User-Agent` 为 `LyricBar/1.0`.
- `fallsBackToSearchWhenGetHasNoSyncedLyrics`: get 返回只有纯文本的记录, search 有匹配, 结果为 `.found`.
- `searchesStrippedTitleLast`: get 404, 第一次 search 空, 第二次用 "Song" 命中. 去后缀前后相同时只搜一次.
- `zeroDurationMakesNoRequests`: 时长为 0 时结果 `.notFound`, 请求数 0.
- `cachesFoundForever`: 保存后过 400 天仍命中, 请求数不变.
- `retriesNotFoundAfterOneDay`: 23 小时内不再请求, 25 小时后再请求.
- `doesNotCacheFailures`: 网络出错或 5xx 返回 `.failed`, 下次重新请求.
- `waitsForRetryAfter`: 429 加 `Retry-After: 1`, 等待后重试一次并成功. 等待上限 60 秒. 第二次仍 429 返回 `.failed`.
- `removesCorruptCacheFile`: 缓存文件写入乱码, `load` 返回 nil, 文件被删除.
- `offsetsPersistPerKey`: 存 0.5 后新建 `OffsetStore` 仍读到 0.5. 不同 key 互不影响.

- [ ] **Step 3: 运行, 确认失败.** Run: `swift test`. Expected: 编译失败.
- [ ] **Step 4: 实现四个文件**

缓存每首歌一个 JSON 文件, 文件名为 `key` 的 SHA-256. 正式目录 `~/Library/Application Support/LyricBar/lyrics/`. 纯音乐按 `.notFound` 处理. 请求超时 10 秒.

- [ ] **Step 5: 运行, 确认通过.** Run: `swift test`. Expected: 全部通过.
- [ ] **Step 6: 提交.** `git add -A && git commit -m "feat: find and cache lyrics"`

---

### Task 4: 岛的状态和尺寸

**Files:**
- Create: `Sources/LyricCore/IslandContent.swift`, `IslandLayout.swift`
- Test: 同名的两个测试文件

**Interfaces:**
- Consumes: `Track`, `PlayerReading`, `LyricsResult`, `LyricFrame`
- Produces:

```swift
enum IslandContent: Equatable, Sendable { case hidden, collapsed, permissionNeeded, trackInfo(Track), lyrics(LyricFrame) }
struct IslandInput { var reading: PlayerReading; var lyrics: LyricsResult?   // nil 表示还在找
  var frame: LyricFrame; var sinceTrackChange: TimeInterval; var sincePause: TimeInterval?; var isSuppressed: Bool }
extension IslandContent { static func resolve(_ i: IslandInput) -> IslandContent }
enum LineFit: Equatable { case normal, shrunk(CGFloat), scrolling }
struct IslandLayout: Equatable { let size: CGSize; let fit: LineFit
  static func resting(_ c: IslandContent, notch: CGSize, currentWidth: CGFloat, canShrink: Bool) -> IslandLayout
  static let expandedWidth: CGFloat = 380 }
```

- [ ] **Step 1: 写状态测试**

`resolve` 从上到下取第一个符合的:

| 条件 | 结果 |
|---|---|
| `isSuppressed` | `.hidden` |
| `.notRunning`, `.unavailable`, 状态 `stopped`, 或没有曲目 | `.hidden` |
| `.permissionDenied` | `.permissionNeeded` |
| 暂停满 3 秒 | `.collapsed` |
| 切歌不满 2 秒 | `.trackInfo` |
| 歌词为 `.found` | `.lyrics(frame)` |
| 其余 (还在找, 没找到, 失败) | `.trackInfo` |

每行一个测试, 另加边界: 暂停 2.9 秒仍显示歌词, 3.0 秒为 `.collapsed`. 切歌 2.0 秒显示歌词.

- [ ] **Step 2: 写尺寸测试** (刘海 185 x 32, 文字左右各留 14)

```swift
// .lyrics 高 78, .trackInfo 和 .permissionNeeded 高 58, .collapsed 等于刘海尺寸, .hidden 为 .zero
// 宽度: 文字宽 200 -> 340; 400 -> 428; 452 -> 480, 都是 .normal
// 文字宽 500 -> 480, .shrunk(452/500); 565 -> .shrunk(0.8); 600 -> .scrolling
// canShrink 为 false 时, 500 -> .scrolling
```

比较缩放值时允许 0.001 误差. 高度按 `刘海高 + 46` 和 `刘海高 + 26` 计算.

- [ ] **Step 3: 运行, 确认失败.** Run: `swift test`. Expected: 编译失败.
- [ ] **Step 4: 实现两个文件**
- [ ] **Step 5: 运行, 确认通过.** Run: `swift test`. Expected: 全部通过.
- [ ] **Step 6: 提交.** `git add -A && git commit -m "feat: decide island content and size"`

---

### Task 5: 读取和控制 "音乐"

**Files:**
- Create: `Sources/LyricCore/PlayerSource.swift`, `Sources/LyricBar/MusicPlayer.swift`, `Support/Info.plist`, `scripts/build-app.sh`
- Modify: `Sources/LyricBar/main.swift`

**Interfaces:**
- Consumes: `PlayerReading`, `PlayerSnapshot`
- Produces:

```swift
enum PlayerCommand: Sendable { case playPause, next, previous }
@MainActor protocol PlayerSource: AnyObject {
  func read() async -> PlayerReading      // 在后台线程读, 见 notes 15
  func send(_ command: PlayerCommand)
  func artwork() async -> Data?
  var onChange: (@MainActor () -> Void)? { get set } }   // 收到系统通知, 或 "音乐" 打开, 退出时调用
@MainActor final class MusicPlayer: PlayerSource
```

- [ ] **Step 1: 写 `Info.plist` 和 `build-app.sh`**

Info.plist: `CFBundleIdentifier` `local.lyricbar.app`, `CFBundleExecutable` 和 `CFBundleName` `LyricBar`, `CFBundleShortVersionString` `1.0`, `LSUIElement` true, `LSMinimumSystemVersion` `26.0`, `NSAppleEventsUsageDescription` `用来读取正在播放的歌曲, 以及切歌和暂停.`

脚本: `swift build -c release`, 组成 `build/LyricBar.app` (连同 SwiftPM 资源包), 用 `security find-identity -v -p codesigning` 的第一个身份签名, 找不到身份就报错退出. 不开启 hardened runtime. 参数 `--install` 时再拷到 `/Applications/LyricBar.app`.

- [ ] **Step 2: 实现 `MusicPlayer`**

- 每次读取和发命令前检查 `NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music")`. 为空时 `read` 返回 `.notRunning`, `send` 什么都不做, `artwork` 返回 nil.
- 脚本只编译一次, 一次取回全部字段, 包在 `with timeout of 1 second` 里.
- 错误 -1743 返回 `.permissionDenied`. 曲目读取失败但状态和进度正常时, 用最近一次 `com.apple.Music.playerInfo` 通知的 `Name`, `Artist`, `Album`, `Total Time` (毫秒). 其他错误返回 `.unavailable`.
- 命令对应 `playpause`, `next track`, `back track`. 用 `back track` 是为了和 "音乐" 自己的按钮一致: 歌曲中途先回到开头.

- [ ] **Step 3: 加命令行检查入口**

`LyricBar --probe`: 每秒打印一次 `read` 的结果, 共 15 次后退出.

- [ ] **Step 4: 检查.** Run: `scripts/build-app.sh && open -W -n --stdout build/probe.txt build/LyricBar.app --args --probe; cat build/probe.txt`

必须用 `open` 启动. 直接运行里面的程序时, 系统会把权限算在终端头上, 测不出软件自己的授权.

Expected: 打印当前歌曲和递增的进度. 用户在中途退出 "音乐" 后打印 `notRunning`, 且 "音乐" 没有重新打开.

- [ ] **Step 5: 提交.** `git add -A && git commit -m "feat: read and control Music"`

---

### Task 6: 总控

**Files:**
- Create: `Sources/LyricCore/IslandModel.swift`
- Test: `Tests/LyricCoreTests/IslandModelTests.swift`

**Interfaces:**
- Consumes: `PlayerSource`, `LyricsProviding`, `OffsetStore`, `IslandContent.resolve`, `LyricTimeline`
- Produces:

```swift
@MainActor @Observable final class IslandModel {
  init(player: any PlayerSource, lyrics: any LyricsProviding, offsets: OffsetStore)
  private(set) var content: IslandContent
  private(set) var track: Track?
  private(set) var frame: LyricFrame
  private(set) var isPlaying: Bool
  private(set) var artwork: Data?
  private(set) var offset: TimeInterval
  private(set) var secondsToNextLine: TimeInterval?   // 给长句滚动用
  var isBlocked: Bool        // 全屏或没有内置屏幕
  var isUserHidden: Bool     // 菜单里的暂时隐藏
  func refresh(now: Date) async    // 读一次播放器, 再更新显示
  func advance(now: Date)    // 不读播放器, 只按时钟更新显示
  func nextUpdate(after now: Date) -> (date: Date, needsRefresh: Bool)
  func adjustOffset(by delta: TimeInterval, now: Date); func resetOffset(now: Date)
  func send(_ command: PlayerCommand, now: Date) }
```

- [ ] **Step 1: 写测试** (假播放器和可手动放行的假歌词来源)

- `showsTrackInfoThenLyrics`: 切歌后 1 秒为 `.trackInfo`, 2 秒后为 `.lyrics`.
- `followsSeekOnRefresh`: 进度从 15 跳到 41, `refresh` 后当前句为 "丁".
- `restartsOnRepeatOne`: 同一首歌进度从 199 回到 0, 当前句变为 nil, 下一句为 "甲", 不重新显示歌曲信息.
- `ignoresLateLyricsFromPreviousTrack`: 甲歌的歌词在切到乙歌后才返回, 内容仍是乙歌的 `.trackInfo`.
- `hidesWhenMusicQuits`: 读到 `.notRunning` 后 `content == .hidden`, `track == nil`.
- `retriesFailedLyricsAfter30Seconds`: 歌词 `.failed`, 29 秒内不再请求, 30 秒后再请求一次.
- `positiveOffsetShowsLyricsEarlier`: 进度 9.6, 偏移 0 时当前句为 nil. `adjustOffset(by: 0.5)` 后为 "甲". 换歌再换回来偏移仍为 0.5.
- `schedulesNextUpdate`: 播放中取以下最早的: 下次读取 (2 秒后), 下一次换句 (计入偏移), 歌曲信息满 2 秒. 刚暂停时包含满 3 秒的时刻. 不在播放时 10 秒后读取.
- `keepsContentThroughBriefStopOrFailure`: 读到 `.unavailable` 或 `stopped` 后 1.9 秒内内容不变, 满 2 秒变为 `.hidden`. 这期间每 0.5 秒重读一次.
- `missedNotificationIsCorrected`: 不触发 `onChange`, 只靠定时 `refresh` 也能发现换歌.

- [ ] **Step 2: 运行, 确认失败.** Run: `swift test`. Expected: 编译失败.
- [ ] **Step 3: 实现 `IslandModel`**

歌曲相同与否用 `Track` 相等判断. 属性值没变时不赋值, 避免多余刷新. 封面在换歌时读一次, 没有则 1 秒后再试一次.

- [ ] **Step 4: 运行, 确认通过.** Run: `swift test`. Expected: 全部通过.
- [ ] **Step 5: 提交.** `git add -A && git commit -m "feat: drive island from player and lyrics"`

---

### Task 7: 三种字体风格

**Files:**
- Create: `Sources/LyricBar/LyricStyle.swift`, `LyricLabel.swift`, `Sources/LyricBar/Resources/Fonts/`
- Modify: `Package.swift` (加资源), `Sources/LyricBar/main.swift`

**Interfaces:**
- Consumes: `LineFit`
- Produces:

```swift
enum LineRole { case current, next, expandedCurrent, expandedNext }
enum LyricStyle: String, CaseIterable { case standard, pixel, script
  var title: String        // 默认, 像素, 花体
  var canShrink: Bool      // pixel 为 false
  func font(_ role: LineRole, for text: String) -> NSFont
  func width(of text: String, role: LineRole) -> CGFloat }
struct LyricLabel: NSViewRepresentable { init(text: String, style: LyricStyle, role: LineRole, fit: LineFit, scrollDuration: TimeInterval?) }
```

- [ ] **Step 1: 得到用户同意后下载字体**

文件: `fusion-pixel-font-12px-proportional-otf-v2026.11.10.zip`, 36.0 MB, 来自 `github.com/TakWolf/fusion-pixel-font` 的 2026.11.10 版. SHA-256 应为 `287f40992540e25f11fea7498e7ffff1f4c1da745695be2a584a4575598c6c5b`, 不符就停. 解压到临时目录, 只拷 `zh_hans`, `zh_hant`, `ja` 三个字体和许可证文件.

- [ ] **Step 2: 实现 `LyricStyle`**

| 风格 | current | next | expandedCurrent | expandedNext | 字体 |
|---|---|---|---|---|---|
| standard | 15 | 12 | 19 | 13 | 系统字体, current 类 Semibold, next 类 Regular |
| pixel | 18 | 12 | 24 | 12 | Fusion Pixel. 含假名用 `ja`, 其余用 `zh_hans`, 缺字依次退到 `zh_hant`, 系统字体 |
| script | 20 | 15 | 26 | 17 | current 类 `SnellRoundhand-Bold` 加 `STXingkaiSC-Bold`, next 类 `SnellRoundhand` 加 `STXingkaiSC-Light` |

用 `NSFontDescriptor` 的 `cascadeList` 接上后备字体. 行楷不存在时用 `STKaitiSC-Bold` 和 `STKaitiSC-Regular`.

- [ ] **Step 3: 实现 `LyricLabel`**

用 Core Text 画一行, 居中. current 类为白色, next 类为 `#98989E`. pixel 关闭抗锯齿和字体平滑, 起点对齐到整数屏幕像素. next 类超宽时末尾省略号. `.shrunk` 按比例缩小字号. `.scrolling` 先停 0.5 秒, 再匀速滚到末尾, 在 `scrollDuration` 结束前 0.5 秒到达. 没有时长时按 5 秒.

- [ ] **Step 4: 加检查入口并看图**

`LyricBar --render-styles <目录>`: 每种风格, 每种角色, 画中, 英, 法, 日四句自编歌词, 按 2 倍输出 PNG. 日文句含片假名, 法文句含 `é è œ ç`.

Run: `scripts/build-app.sh && build/LyricBar.app/Contents/MacOS/LyricBar --render-styles build/styles`

Expected: 没有方框缺字. 花体与草图的 "花体 1" 一致. 像素图放大后每个字体像素都是 2, 3 或 4 个屏幕像素见方, 边缘没有灰色.

- [ ] **Step 5: 提交.** `git add -A && git commit -m "feat: add three lyric styles"`

---

### Task 8: 窗口和界面

**Files:**
- Create: `Sources/LyricBar/IslandWindow.swift`, `IslandView.swift`, `DemoPlayer.swift`, `AppDelegate.swift`
- Modify: `Sources/LyricBar/main.swift`

**Interfaces:**
- Consumes: `IslandModel`, `IslandLayout`, `LyricStyle`, `LyricLabel`, `PlayerSource`, `LyricsProviding`

- [ ] **Step 1: 实现 `DemoPlayer`**

`LyricBar --demo` 时代替 `MusicPlayer` 和 `LyricsService`. 四首自编歌曲, 分别是中文 (含间奏和一句 40 字以上的长句), 英文, 日文, 找不到歌词的歌. 每句约 3 秒. 支持三个命令.

- [ ] **Step 2: 实现 `IslandWindow`**

- 用有 `auxiliaryTopLeftArea` 和 `auxiliaryTopRightArea` 的屏幕, 刘海宽为屏幕宽减去两者宽度, 高为 `safeAreaInsets.top`. 没有这样的屏幕时 `isBlocked = true`. 监听屏幕变化.
- 两个窗口: 岛和热区, 做法按任务 1 验证过的结果. 全屏判断也用任务 1 记下的办法.
- 岛的窗口固定为 480 宽, 高度够放展开的样子, 透明. 尺寸变化只发生在里面的黑色形状上, 用弹簧动画, 不改窗口大小. 展开时只有鼠标在黑色形状内才接收鼠标.
- 热区停留 0.15 秒展开, 离开展开后的岛 0.3 秒收回. 展开时岛接收鼠标, 收回后恢复穿透. `content` 为 `.hidden` 时两个窗口都移除.

- [ ] **Step 3: 实现 `IslandView`**

- 平时: 黑底, 底部圆角 14, 文字从刘海下沿开始. `.trackInfo` 显示 `歌名 - 歌手`. `.permissionNeeded` 显示 `需要允许控制音乐`. 间奏时第一行留空, 下一句仍在第二行, 灰色.
- 换句: 新句从下方 8 点处淡入, 0.35 秒. 尺寸变化用同样时长. 系统开启减弱动态效果时都不做动画.
- 展开: 宽 380, 底部圆角 22. 从上到下: 当前句, 下一句, 然后一行放封面 (38 x 38), 歌名和歌手, 三个按钮. 最下面一行是 `慢 0.5`, 当前偏移 (如 `+0.5 秒`, 点击归零), `快 0.5`. 没有封面时显示灰底音符. 没有歌词时不显示歌词和快慢调整. `.permissionNeeded` 展开后显示按钮 `打开系统设置`, 打开 `x-apple.systempreferences:com.apple.preference.security?Privacy_Automation`.
- 所有按钮有辅助功能标签: 上一首, 播放, 暂停, 下一首, 歌词慢 0.5 秒, 歌词快 0.5 秒, 偏移归零.

- [ ] **Step 4: 实现 `AppDelegate`**

菜单栏图标用 SF Symbol `music.note`. 菜单: 默认, 像素, 花体 (当前的打勾), 分隔线, 暂时隐藏 (打勾切换), 分隔线, 退出. 风格存在 `UserDefaults` 的 `lyricStyle`, 暂时隐藏不保存. 用一个单次定时器按 `nextUpdate` 安排 `advance` 或 `refresh`. `onChange` 和系统唤醒时立即 `refresh`.

- [ ] **Step 5: 用演示模式检查.** Run: `scripts/build-app.sh && build/LyricBar.app/Contents/MacOS/LyricBar --demo`

逐项确认并截图:
- 两行歌词与草图 C 一致, 与刘海连成一片.
- 三种风格切换后立即生效, 重新打开后保留.
- 长句先变宽, 再缩小或滚动. 像素风格只滚动.
- 间奏, 切歌, 找不到歌词, 暂停 3 秒, 各自符合设计第 5 节的表.
- 平时点击岛的位置, 下面的窗口有反应. 悬停刘海展开, 按钮一次点中, 前面的软件仍能打字.
- 全屏时消失, 退出全屏后回来.

- [ ] **Step 6: 运行全部测试并提交.** `swift test && git add -A && git commit -m "feat: show lyric island"`

---

### Task 9: 打包, 安装, 整体检查

**Files:**
- Create: `README.md`
- Modify: `docs/ROADMAP.md`, `docs/notes.md`, 本文件的执行情况表

- [ ] **Step 1: 安装.** Run: `scripts/build-app.sh --install && open /Applications/LyricBar.app`

Expected: 菜单栏出现音符图标. 系统提示时由用户点允许. 重新编译安装后不再提示.

- [ ] **Step 2: 和用户一起用真实歌曲检查**

中, 英, 法, 日各一首, 三种风格各看一遍. 另外检查: 拖动进度条后 2 秒内对上, 单曲循环, 连续快速切歌, 电台, 冷门歌, 断网后切歌, 播放中退出 "音乐", 合盖再打开, 拒绝权限后的提示.

- [ ] **Step 3: 测 CPU.** 播放时运行 `top -l 61 -s 1 -pid $(pgrep -x LyricBar) -stats cpu`, 去掉第一次, 取平均.

Expected: 低于 2%.

- [ ] **Step 4: 写 README, 更新文档**

README 写: 是什么, 怎么编译安装, 歌词来源, 字体许可. ROADMAP 更新进度. 新问题写进 notes.

- [ ] **Step 5: 提交.** `git add -A && git commit -m "docs: add readme and update roadmap"`
