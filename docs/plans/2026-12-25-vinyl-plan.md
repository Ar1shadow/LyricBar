# 黑胶歌词实现计划 (全屏歌词阶段二)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

## 执行情况

| 任务 | 状态 | 备注 |
|---|---|---|
| 1 唱片计时和转速校正 | 完成 |  |
| 2 查专辑 | 完成 |  |
| 3 本机唱片库 | 完成 |  |
| 4 黑胶的状态 | 完成 |  |
| 5 选唱片的界面, 按键, 接到全屏 | 完成 | 屏幕锁着时走过一遍流程. 真全屏和在搜索框里打字没试 |
| 6 整体检查和说明 | 完成 | 三张真专辑能搜到, 每张抽查 8 首都有歌词. 没有用真唱机试 |

独立 agent 在写代码前审查过设计和计划, 改了 13 处, 见 notes 53 到 57.

**Goal:** 用户选好专辑, 落针时按一次空格, 全屏歌词就跟着唱片走完一面.

**Architecture:** `RecordDeck` 是不碰界面和时钟的计时器, 时间都由调用者传入, 所以自动测试能用模拟时间放完一整面. `VinylModel` 把计时, 专辑和歌词合成现有的 `StageState`, 全屏画面不用知道声音来自哪里. 专辑来自 iTunes 搜索接口, 存进本机唱片库后可以断网使用.

**Tech Stack:** Swift 6, SwiftUI, AppKit, Swift Testing, Swift Package Manager. 无第三方代码库.

**Spec:** [2026-12-24-fullscreen-lyrics-design.md](2026-12-24-fullscreen-lyrics-design.md), 标 "(阶段二)" 的部分和第 2 节的表.

## Global Constraints

- 最低 macOS 26. 不用第三方代码库. 界面用中文, 标点一律半角.
- 用户在一面开始时按一次空格, 之后不要求按任何键. 歌词不准时按左右方向键.
- 不用麦克风, 黑胶不听鼓点, 不显示 "跟着鼓点".
- 只发送搜索文字, 地区和专辑编号. 请求头只有 `User-Agent: LyricBar/1.0`.
- 不打开也不控制 "音乐". 歌词岛和 Apple Music 的全屏歌词行为不变. 现有测试一直通过.
- 转速偏差限制在 1% 以内.
- "所有歌的快慢" 对黑胶不起作用. 每首歌保存的快慢仍然有效, 黑胶的微调不改它.
- 测试, 示例和截图只用自编专辑和歌词.

## Review Focus

1. 搜索框里输入空格, `n`, `p`, 或用拼音输入法按 `Esc` 取消选字时, 应只影响文字, 不触发播放按键, 也不退出全屏. (任务 5)
2. 按早了, 歌词要往回调到曲目开头之前: 应等到时间走回来再开始, 不能跳到上一面的歌. (任务 1)
3. 切到别的桌面或关掉全屏几分钟再回来: 唱片还在转, 歌词应直接在正确的位置. 中途到了翻面处要停在翻面处. (任务 1, 4)
4. 快速换两张专辑时, 前一张迟到的歌词和封面不能出现在后一张上. (任务 4)
5. 接口返回缺时长的曲目, 音乐视频, 多张碟, 空结果, 或存下的文件损坏: 不崩溃, 说清楚原因. (任务 2, 3)

## 文件

```
Sources/LyricCore/
  RecordDeck.swift      计时, 换歌, 翻面, 微调, 学转速
  Album.swift           专辑, 曲目, 搜索结果
  AlbumCatalog.swift    iTunes 搜索接口
  RecordShelf.swift     本机唱片库
  VinylModel.swift      合成 StageState, 后台找歌词
  StageState.swift      (改) 等落针, 等翻面, 时钟的快慢比例
  StageAwake.swift      (改) 等落针和翻面时也算暂停
  LyricsMatcher.swift   (改) 去掉 "(2019 Mix)"
Sources/LyricBar/
  StageController.swift (从 AppDelegate 移出) 全屏窗口, 两种来源的切换
  RecordPicker.swift    搜索, 最近放过, 曲目表
  StageControls.swift, StageView.swift, StageWindow.swift, AppDelegate.swift, DemoPlayer.swift, Snapshots.swift (改)
```

---

### Task 1: 唱片计时和转速校正

**Files:** Create `Sources/LyricCore/RecordDeck.swift`; Test `Tests/LyricCoreTests/RecordDeckTests.swift`

**Interfaces:** Produces:

```swift
public struct RecordDeck: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case waiting, playing, paused, flipping, finished }
    public private(set) var phase: Phase
    public private(set) var flips: Set<Int>             // 从这些曲目开始是新的一面
    public private(set) var speed: Double               // 1.005: 唱机快 0.5%
    public private(set) var nudged: TimeInterval        // 落针后一共调了多少, 给界面显示
    public private(set) var stoppedAt: Date?            // 什么时候开始等待或暂停
    public init(durations: [TimeInterval], flips: Set<Int>, start: Int, speed: Double, now: Date)
    public mutating func advance(to now: Date)          // 过曲目交界, 停在翻面处或结尾
    public func place(at now: Date) -> (track: Int, position: TimeInterval)   // position 可以是负数
    public func nextBoundary(after now: Date) -> Date?
    public mutating func playPause(at now: Date)
    public mutating func nudge(by delta: TimeInterval, at now: Date)   // 正数: 歌词早一些
    public mutating func next(at now: Date)
    public mutating func previous(at now: Date)
    public mutating func pause(at now: Date)            // 电脑睡眠, 只在播放中起作用
    public mutating func toggleFlip(at track: Int)
    public var suggestsRestart: Bool                    // 现在这首可能是刚翻面的第一首, 界面提示按 P
}
```

规则, 时间都是歌曲里的秒数, 除非写明 "实际时间":

- **空格:** 等待或翻面时, 从当前曲目的 0 秒开始走. 播放中暂停, 再按从原处继续. `finished` 后不起作用.
- 位置 = 上次记下的位置 + 实际时间 * `speed`.
- 到了 `flips` 里的曲目, 停成 `flipping`, 当前曲目是翻面后的第一首. 走完最后一首变成 `finished`.
- **N:** "下一首现在开始". 播放或暂停时, 从下一首的 0 秒开始走. 等待时只换当前曲目. 最后一首时不起作用. `flipping` 时表示 "这里不用翻面": 去掉这个标记, 像没有停过一样接着走, 停下的时间也算进去.
- **P:** "这首现在从头开始". 播放或暂停时, 位置超过 3 秒就从这首的 0 秒开始走, 否则从上一首的 0 秒. 等待和翻面时只换当前曲目. 第一首时回到 0 秒.
- **翻面后按 P:** 当前曲目是自动换到的, 不是第一首, 而且进入它还不到 180 秒时, `suggestsRestart` 是 true. 这时按 P 除了从头开始, 还把这首加进 `flips`. 没有别的自动加标记.
- **微调** 只移动这一次的位置. 往回调不会早于这一面第一首的 -15 秒. 这一面的第一首, 是用空格, N 或 P 开始的那一首; 自动换歌不改变它. 等待, 翻面和放完时微调不起作用. 暂停时可以调, 但不用来学转速.
- **学转速:** 用空格, N 或 P 开始走的那一刻是 "起点". 起点后 120 秒内的微调只算起点没按准, 测量从最后一次这样的微调重新开始. 之后, 间隔不到 10 秒的连续按键算同一次微调. 每次按键后, 满足下面全部条件就学: 最近两次微调方向相同; 测量已经过了至少 180 秒; 算出的偏差不超过 1.5%. 学到的 `speed` = 测量开始时的 `speed` + 测量期间全部微调的总和 / 测量经过的实际时间, 再限制在 0.99...1.01. 偏差超过 1.5% 说明是在重新对位置, 不学, 从现在重新测量. 同一次微调里继续按键时重新算一遍. 学到之后的下一次微调, 从学到的那一刻重新开始测量.
- **猜翻面处:** `RecordDeck.guessedFlips(durations:discs:) -> Set<Int>`: 每张碟的第一首 (第一张除外), 加上每张碟里最接近一半时间的曲目交界. 一张碟少于 4 首或短于 25 分钟时不猜这张碟的中间.

- [ ] **Step 1: 写测试.** 用 `Date(timeIntervalSince1970:)` 和自编时长, 每条都断言具体数值.

```swift
@Test func startsWithOneKeyAndRunsThroughTheSide()   // 三首 100, 200, 150 秒: 350 秒时在第 3 首 50 秒
@Test func stopsAtTheFlipAndStartsTheNextSide()      // flips [2]: 300 秒停下, flipping, 当前第 3 首 0 秒. 空格后从 0 走
@Test func catchesUpAfterALongAbsence()              // 一次 advance 跨过两首; 跨过翻面处时停在翻面处, 不多走
@Test func finishesAfterTheLastSong()
@Test func pausesAndResumesInPlace()                 // 含 pause(at:) 之后空格继续
@Test func movesBetweenSongs()                       // N, P 在播放, 等待, 暂停, 第一首, 最后一首. 暂停时按 N 或 P 会开始走
@Test func nudgesAcrossABoundary()                   // 新的一首 0.2 秒时 -0.5: 回到上一首末尾
@Test func nudgesBeforeTheFirstSong()                // 第 1 秒 -3: 位置 -2, 2 秒后是 0. 第二面开头也一样, 不回到第一面
@Test func earlyNudgesDoNotChangeTheSpeed()          // 60 秒和 100 秒各 -0.5: speed 1
@Test func oneNudgeDoesNotChangeTheSpeed()
@Test func oppositeNudgesDoNotChangeTheSpeed()       // +0.5, 300 秒后 -0.5
@Test func quickPressesAreOneNudge()                 // 2 秒内三次 +0.5: speed 1
@Test(arguments: [0.99, 0.995, 1.005, 1.01]) func learnsTheSpeedOfATurntable(real: Double)
    // 模拟用户: 差 1 秒时按两次方向键. 一面 5 首, 每首 240 秒. 学到以后误差 < 0.5 秒.
    // 偏 0.5%: 最多调 2 次. 偏 1%: 最多 3 次. 用学到的 speed 放第二面, 一次都不用调.
@Test(arguments: [-0.5, 0.5]) func learnsDespiteALateFinger(late: TimeInterval)   // 落针差半秒: speed 误差 <= 0.002, 第二面最多调 1 次
@Test func twoQuickCorrectionsTeachNothing()         // +0.5 在 110, 125, 140 秒: speed 1
@Test func aTouchUpKeepsWhatWasLearned()             // 400 秒学到 1.005, 415 秒再 +0.5: 仍是 1.005
@Test func findingTheRightPlaceTeachesNothing()      // 130 秒时 +20 秒, 330 秒时 +1: speed 1
@Test func speedStaysWithinOnePercent()
@Test func pAfterTurningTheRecord()                  // 自动进入第 3 首 40 秒, 暂停, P: 从 0 走, flips 有它. 200 秒时按 P: 不加
@Test func nMeansThereIsNoFlip()                     // flipping 7 秒后按 N: 标记没了, 位置是 7 秒
@Test func guessesWhereToTurn()                      // 10 首 240 秒: [5]. 两张碟: 第二张的第一首和各自的中间. 3 首: []
```

- [ ] **Step 2:** `swift test --filter RecordDeck`. Expected: 编译失败, 找不到 `RecordDeck`.
- [ ] **Step 3:** 实现, 再跑. Expected: 全部通过. 然后跑全部测试.
- [ ] **Step 4:** `git commit -m "feat: keep time for a record without hearing it"`

### Task 2: 查专辑

**Files:** Create `Sources/LyricCore/Album.swift`, `Sources/LyricCore/AlbumCatalog.swift`; Modify `Sources/LyricCore/LyricsMatcher.swift`; Test `Tests/LyricCoreTests/AlbumCatalogTests.swift`, `LyricsMatcherTests.swift`

**Interfaces:** Consumes `HTTPFetching`. Produces:

```swift
public struct AlbumTrack: Equatable, Codable, Sendable { title, artist: String; duration: TimeInterval; disc: Int }
public struct AlbumSummary: Equatable, Identifiable, Sendable { id: Int; title, artist: String; year: Int?; trackCount: Int; genre: String; coverURL: URL?; country: String }
public struct Album: Equatable, Codable, Identifiable, Sendable { id: Int; title, artist, genre: String; year: Int?; coverURL: URL?; tracks: [AlbumTrack]
    public func track(_ index: Int) -> Track }          // albumArtist 是专辑歌手, genre 是专辑曲风
public enum CatalogError: Error, Equatable { case offline, busy, incomplete }
public struct AlbumCatalog: Sendable {
    public init(http: any HTTPFetching, region: String)  // 两个字母的地区
    public func search(_ text: String) async throws(CatalogError) -> [AlbumSummary]      // 第一个有结果的地区
    public func searchElsewhere(_ text: String) async throws(CatalogError) -> [AlbumSummary]   // 其他地区, 合在一起
    public func album(_ summary: AlbumSummary) async throws(CatalogError) -> Album
    public func cover(_ url: URL, side: Int) async -> Data?
}
```

- 搜索: `https://itunes.apple.com/search`, 参数 `term`, `country`, `media=music`, `entity=album`, `limit=50`, `lang=en_us`. 依次查 `region`, `TW`, `US`, 去掉重复的地区, 第一个有结果的为准. 某个地区返回 400 或 404 时当作没有结果. `lang=en_us` 只影响曲风名称, 实测歌名仍是原文.
- 曲目: `https://itunes.apple.com/lookup`, 参数 `id`, `entity=song`, `country`, `limit=200`, `lang=en_us`. 只要 `kind == "song"`, 按碟号再按曲号排序. 没有歌曲, 任何一首缺时长, 或某张碟的曲号不是从 1 连续到底时抛 `incomplete`, 因为少一首后面就全错位. 音乐视频不算歌曲, 但算占了它的曲号.
- 搜索是模糊的, 本地区有一个不相干的结果就不会再问别的地区, 所以结果下面有一个按钮再查其他地区, 按专辑编号去掉重复.
- 403 和 429 是 `busy`. 网络错误和其他状态是 `offline`. 任务被取消时也抛 `offline`, 由调用者忽略.
- 封面地址把末尾 `100x100bb` 换成 `<side>x<side>bb`. 只用 https 地址.
- `LyricsMatcher.strippedTitle` 也去掉 `(2019 Mix)` 和 ` - 2019 Mix`. 必须有四位年份, `(Club Mix)` 和 `(Remix)` 保留. 时长仍要相差 2 秒以内.

- [ ] **Step 1: 写测试**, 回答用自编 JSON:

```swift
@Test func searchesOneRegionAfterAnother()      // 第一地区空, TW 有: 两次请求, country 正确, summary.country == "TW"
@Test func searchesElsewhereOnRequest()         // region "FR": 问 TW 和 US, 重复的编号只留一个
@Test func asksAnotherRegionOnlyOnce()          // region "TW", 全空: 只问 TW 和 US, 结果 []
@Test func sendsNothingButTheSearch()           // 参数恰好是上面那些, 请求头只有 User-Agent: LyricBar/1.0
@Test func readsSongsInOrder()                  // 打乱的两张碟, 夹一个 music-video
@Test func refusesAnAlbumWithGaps()             // 缺 trackTimeMillis, 没有歌曲, 曲号 1 2 4: incomplete. 1 2 视频 4: 可以
@Test func tellsErrorsApart()                   // 断网 offline, 429 和 403 busy, 500 offline
@Test func asksForALargerCover()                // .../600x600bb.jpg
@Test func dropsYearlyMixes()                   // LyricsMatcher: "Song (2019 Mix)", "Song - 2019 Mix" -> "Song"; "Song (Club Mix)" 不变
```

- [ ] **Step 2:** `swift test --filter "AlbumCatalog|LyricsMatcher"`. Expected: 失败.
- [ ] **Step 3:** 实现, 再跑全部测试. Expected: 全部通过.
- [ ] **Step 4:** `git commit -m "feat: look up albums and their songs"`

### Task 3: 本机唱片库

**Files:** Create `Sources/LyricCore/RecordShelf.swift`; Test `Tests/LyricCoreTests/RecordShelfTests.swift`

**Interfaces:** Consumes `Album`, `LyricsStore`. Produces:

```swift
public struct ShelfRecord: Equatable, Codable, Identifiable, Sendable { album: Album; flips: Set<Int>; playedAt: Date; id: Int { album.id } }
public actor RecordShelf {
    public init(directory: URL)                      // Application Support/LyricBar/records
    public func records() -> [ShelfRecord]           // 最近放的在前, 跳过读不了的
    public func save(_ record: ShelfRecord) throws   // <directory>/<id>/record.json
    public func cover(_ id: Int) -> Data?
    public func saveCover(_ data: Data, for id: Int) // 只存已有记录的专辑
    public func remove(_ id: Int) throws             // 连歌词和封面一起
    public func removeLeftovers()                    // 没有 record.json 的文件夹: 只看过没放过的专辑
    public nonisolated func lyricsStore(for id: Int) -> LyricsStore   // <directory>/<id>/lyrics
}
```

- [ ] **Step 1: 写测试**

```swift
@Test func keepsRecordsNewestFirst()       // 重新打开后仍在, 顺序正确, flips 保留
@Test func skipsADamagedRecord()           // 坏 JSON 和空文件夹: 其他唱片照常列出
@Test func removesEverythingOfARecord()    // 封面和歌词都没了, 别的唱片还在
@Test func aLateCoverDoesNotBringARecordBack()   // remove 之后 saveCover: 文件夹不存在
@Test func removesLeftovers()              // 只有歌词的文件夹没了, 完整的还在
@Test func emptyShelf()                    // 目录不存在: []
```

- [ ] **Step 2:** `swift test --filter RecordShelf`. Expected: 失败.
- [ ] **Step 3:** 实现, 再跑全部测试. Expected: 全部通过.
- [ ] **Step 4:** `git commit -m "feat: keep records that were played"`

### Task 4: 黑胶的状态

**Files:** Create `Sources/LyricCore/VinylModel.swift`; Modify `StageState.swift`, `StageAwake.swift`; Test `Tests/LyricCoreTests/VinylModelTests.swift`, `StageStateTests.swift`, `StageAwakeTests.swift`

**Interfaces:** Consumes 任务 1 到 3 的类型, `OffsetStore`, `LyricTimeline.stageLines(at:)`. Produces:

```swift
// StageState.swift
StageClock.init(position:takenAt:isPlaying:confirmedAt:rate: Double = 1)   // time(at:) 按 rate 走
enum StageStatus { ..., needle, flip }              // "唱针落下时按空格", "翻面后按空格"

/// 一张专辑的歌词, 一次最多同时找 2 首.
@MainActor @Observable public final class AlbumLyrics {
    public init(album: Album, provider: any LyricsProviding)
    public private(set) var results: [Int: LyricsResult]
    public var found: Set<Int>
    public func load(first: Int, now: Date)          // 先找这一首, 再找其他还没找的
    public func retry(_ track: Int, now: Date)       // 只在 failed 之后
    public func cancel()
}

@MainActor @Observable public final class VinylModel {
    public struct Candidate { public let album: Album; public internal(set) var flips: Set<Int>; public let lyrics: AlbumLyrics; public let isGuessed: Bool }
    public init(shelf: RecordShelf, defaults: UserDefaults, offsets: OffsetStore,
                provider: @escaping (LyricsStore) -> any LyricsProviding, cover: @escaping @Sendable (Album) async -> Data?)
    public private(set) var candidate: Candidate?    // 正在看曲目表的专辑, 不影响正在放的
    public private(set) var record: ShelfRecord?     // 正在放的
    public private(set) var stage: StageState
    public private(set) var suggestsRestart: Bool
    public var isLoaded: Bool                        // 有唱片在放, 或在等落针, 翻面, 继续
    public var isRunning: Bool                       // 正在计时, 这时电脑不能自动睡眠
    public var onScheduleChange: (@MainActor () -> Void)?
    public func look(at album: Album, now: Date) async   // 打开曲目表, 开始找歌词. 翻面处用存过的, 没有就用猜的
    public func closeCandidate()
    public func toggleFlip(at track: Int)            // 改 candidate; 正在放的是同一张时也改正在放的
    public func start(at track: Int, now: Date) async    // candidate 变成 record, 等落针, 存进唱片库
    public func send(_ command: PlayerCommand, now: Date)
    public func nudge(by delta: TimeInterval, now: Date)
    public func sleep(now: Date)
    public func advance(now: Date)
    public func nextUpdate(after now: Date) -> Date?   // 没在计时就是 nil
}
```

- `stage.clock.position` = 曲目位置 + 这首歌保存的快慢. `stage.offset` = `deck.nudged`. `rate` = `deck.speed`. 放完后 `stage` 是 `.idle`, `isLoaded` 是 false, `record` 保留.
- 每次 `advance` 都更新 `confirmedAt`, 否则 `StageClock.trust` 的 10 秒会让歌词停住. `failed` 的当前曲目 30 秒后再找一次, 其他的在变成当前曲目时再找.
- `nextUpdate`: 下一句, 下一个交界, 30 秒重试和 5 秒里最早的一个.
- 学到的 `speed` 和加上的 `flips` 一变就保存. 转速存在 `UserDefaults` 的 `recordSpeed`, 读到 0.99...1.01 以外的值时用 1.
- `keepsDisplayOn`: 等落针和等翻面时 `pausedAt` 是开始等待的时间, 超过 10 分钟就允许变暗.

- [ ] **Step 1: 写测试**, 用假的歌词来源和临时目录:

```swift
@Test func waitsForTheNeedle()                  // start 后 status .needle, track 是选的那首; 空格后 .lyrics
@Test func showsTheNextSongRightAtTheBoundary() // advance 到交界: track, lines 都换了
@Test func titleOnlyWithoutLyrics()
@Test func appliesTheOffsetOfTheSong()          // offsets[key] = 1: 时钟早 1 秒. nudge 不改 offsets
@Test func lookingAtAnotherAlbumKeepsTheRecord()   // 放 A, 看 B 的曲目表, 关掉: A 的位置和歌词没变
@Test func anEarlierAlbumArrivesTooLate()       // start A, start B, A 的歌词和封面迟到: B 不变
@Test func guessesFlipsOnlyForNewAlbums()       // 存过的专辑用存过的翻面处, 空的也算
@Test func looksUpTwoSongsAtATime()
@Test func triesTheCurrentSongAgain()           // failed, 30 秒后 found
@Test func remembersSpeedAndFlips()             // 新建一个 model, 从同一目录和 defaults 读: 都在
@Test func ignoresAStrangeSpeed()               // defaults 里是 0 或 3: 用 1
@Test func stopsWhenTheMacSleeps()              // sleep(now) 后过 1 小时, 位置不变, paused
@Test func goesBackToTheShelfAtTheEnd()         // 放完: idle, isLoaded false, nextUpdate nil
@Test func clockFollowsTheSpeed()               // StageClock rate 1.01, 5 秒 -> 5.05
@Test func aForgottenRecordLetsTheDisplaySleep()   // .needle 和 .flip 9 分钟 true, 11 分钟 false
```

- [ ] **Step 2:** `swift test --filter "Vinyl|StageState|StageAwake"`. Expected: 失败.
- [ ] **Step 3:** 实现, 再跑全部测试. Expected: 全部通过.
- [ ] **Step 4:** `git commit -m "feat: turn a record into stage lyrics"`

### Task 5: 选唱片的界面, 按键, 接到全屏

**Files:** Create `Sources/LyricBar/StageController.swift`, `RecordPicker.swift`; Modify `AppDelegate.swift`, `StageControls.swift`, `StageView.swift`, `StageWindow.swift`, `StageKeys.swift`, `DemoPlayer.swift`, `Snapshots.swift`; Test `StageKeysTests.swift`

**Interfaces:** Consumes `VinylModel`, `AlbumCatalog`, `RecordShelf`. Produces:

```swift
enum StageSource { case music, vinyl }
@MainActor final class StageController {   // 拥有 StageWindow, looks, beats, vinyl 和它的定时器
    init(model: IslandModel, vinyl: VinylModel, catalog: AlbumCatalog, shelf: RecordShelf)
    func toggle(); func openVinyl(); func update(now: Date); var isOpen: Bool }
// StageKeys: 选唱片时只有 Esc 是命令, 其他按键都给界面
public static func command(keyCode:characters:isRepeat:hasModifiers:isPicking: Bool = false, isComposing: Bool = false) -> StageCommand?
```

行为:

- 菜单在 "全屏歌词" 下面加 "放黑胶...", 打开全屏并显示选唱片. 已经在放唱片时直接回到歌词. 控制条最左边加一个按钮, 在 "黑胶" 和 "音乐" 之间切换. "在 '音乐' 里放一首歌" 的画面上也有 "放黑胶" 按钮. "全屏歌词" 打开时用上一次的来源: 有唱片在放就是黑胶, 否则是 "音乐".
- 切到 "音乐" 或关掉全屏时, 唱片继续计时.
- 选唱片: 上面搜索框, 自动得到焦点, 回车搜索. 没搜索时显示最近放过的, 每张右键可以 "从列表里删除", 正在放的那张除外. 搜索结果显示封面, 专辑名, 歌手, 年份, 曲目数. 结果下面有 "没有想要的? 再查其他地区".
- 曲目表: 左边封面, 右边曲目, 有歌词的标出来. 点一首就从这首开始, 进入 "唱针落下时按空格". 第二首起, 每首前面有 "翻面" 开关. 猜的时候写明 "翻面处是猜的, 和唱片不一样就点一下改掉".
- 状态文字: 正在搜索; 没有找到这张专辑; 连不上网络; 查得太快了, 请等一分钟; 这张专辑的曲目不完整, 换一个版本.
- 等落针和翻面时, 右边显示说明和将要放的曲名. 翻面时还有一行小字 "还没到翻面的地方? 按 N 继续".
- `suggestsRestart` 而且在暂停, 或控制条正显示时, 控制条上方提示 "刚翻面? 唱针落下时按 P".
- 控制条在黑胶时: 有 "换唱片" 按钮, 不显示 "跟着鼓点", 中间的数字显示这次一共调了多少, 点它不起作用.
- 选唱片时, 包括曲目表, 除 `Esc` 以外的按键都给界面, 不控制后面正在放的唱片. `Esc`: 正在选字时给输入法; 否则在曲目表回到搜索, 在搜索时有唱片就回到歌词, 没有就退出全屏.
- 加一个最小的 "编辑" 菜单 (剪切, 拷贝, 粘贴, 全选), 否则这种没有菜单栏的软件里 Command-V 不起作用.
- 唱片在计时时阻止电脑自动睡眠, 屏幕可以变暗. 真的睡眠后, 唱片停在睡眠前的位置.
- 鼠标在选唱片界面不自动隐藏. 选唱片时屏幕按系统设置变暗.
- `AppDelegate` 只留菜单, 歌词岛和 "音乐" 的定时器. 睡眠前调用 `vinyl.sleep`.
- `--demo` 用自编专辑 (三首, 每首 20 到 40 秒) 和写死的回答, 不联网, 唱片库放临时目录.

- [ ] **Step 1: 写测试:** `isPicking` 时空格, `n`, `p`, 方向键是 nil; `Esc` 在 `isComposing` 时是 nil, 否则 `.close`. 运行, 确认失败.
- [ ] **Step 2:** 实现. `swift test`. Expected: 全部通过, 没有编译警告.
- [ ] **Step 3:** `Snapshots` 导出: 空的唱片库, 有四张唱片, 搜索结果, 每种错误, 曲目表, 等落针, 等翻面, 用 1512x982. 曲目表再加 1920x1080 和 2560x1440. 逐张看: 没有截断, 没有重叠.
- [ ] **Step 4:** `--demo` 自动走一遍: 打开黑胶, 搜索, 输入带空格的文字, 粘贴, 选专辑, 标翻面, 开始, 空格, 自动换歌, 翻面, 放完, 回到选唱片. 记录每一步的状态.
- [ ] **Step 5:** `git commit -m "feat: play a record in full screen"`

### Task 6: 整体检查和说明

**Files:** Modify `README.md`, `docs/ROADMAP.md`, `docs/notes.md`, 设计第 2 节, 本计划的执行情况表

- [ ] **Step 1: 真实数据.** 用临时测试连真实接口, 查 6 张用户可能有的专辑 (Beatles, Queen, Velvet Underground 各一张, 加三张不同语言的), 记录: 能否找到, 曲目数, 有歌词的比例, 时长和 LRCLIB 的差. 临时测试不提交, 不打印歌词.
- [ ] **Step 2:** `--demo` 全屏放一张唱片时测 CPU, 目标和阶段一相同. 关掉全屏后唱片继续计时, CPU 不比不放唱片时多 1%.
- [ ] **Step 3: 请用户做的一次检查.** 用手机放一张专辑代替唱机, 从头到尾放一面, 中间暂停一次, 翻面一次. 用户醒来后做.
- [ ] **Step 4:** README 加 "放黑胶" 一节: 怎么开始, 按键, 翻面, 数据来源 (iTunes 搜索接口, 只发送搜索文字, 地区和专辑编号; 选中一张专辑后, 会向 LRCLIB 查它每一首的歌词), 存在哪里, 怎么删. 卸载一节加上唱片库.
- [ ] **Step 5:** 更新文档, `swift test`, 提交 `docs: describe playing records`.

合并到 `main` 和推送到 GitHub 要先得到用户同意.
