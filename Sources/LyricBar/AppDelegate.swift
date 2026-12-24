import AppKit
import LyricCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let styleKey = "lyricStyle"

    private let player: any PlayerSource
    private let model: IslandModel
    private let presentation: IslandPresentation
    /// nil in the demo, which caches nothing.
    private let store: LyricsStore?
    private let looks = AlbumLookStore(defaults: .standard)
    private let beats = MusicBeats()
    private var window: IslandWindow?
    private var stage: StageWindow?
    private var statusItem: NSStatusItem?
    private var timer: Timer?

    init(isDemo: Bool) {
        let lyrics: any LyricsProviding
        if isDemo {
            player = DemoPlayer()
            lyrics = DemoLyrics()
            store = nil
        } else {
            player = MusicPlayer()
            let directory = URL.applicationSupportDirectory.appending(path: "LyricBar/lyrics")
            let store = LyricsStore(directory: directory)
            lyrics = LyricsService(client: LRCLIBClient(http: URLSessionHTTP()), store: store)
            self.store = store
        }
        model = IslandModel(player: player, lyrics: lyrics, offsets: OffsetStore(defaults: .standard))
        let style = UserDefaults.standard.string(forKey: Self.styleKey).flatMap(LyricStyle.init) ?? .standard
        presentation = IslandPresentation(style: style)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = IslandWindow(model: model, presentation: presentation)
        setUpStage()
        setUpMenu()
        player.onChange = { [weak self] in self?.update(refresh: true) }
        model.onScheduleChange = { [weak self] in self?.update(refresh: false) }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(refresh: true) }
        }
        update(refresh: true)
    }

    // MARK: Updating

    private func update(refresh: Bool) {
        if refresh {
            // Starts at once so that the model knows about this read before the next one is scheduled.
            Task.immediate {
                await model.refresh(now: Date())
                finishUpdate()
            }
        }
        // Lines keep changing on time even while Music is slow to answer.
        finishUpdate()
    }

    private func finishUpdate() {
        model.advance(now: Date())
        window?.sync()
        // Only dance lyrics move with the beat, so nothing listens for the other styles.
        beats.update(isNeeded: model.isStageVisible && model.stage.clock.isPlaying && looks.look(for: model.stage.track).motion == .dance,
                     song: model.stage.track?.key, delay: max(0, -model.globalOffset))
        stage?.keepDisplayOn(StageAwake.keepsDisplayOn(isVisible: model.isStageVisible, state: model.stage, now: Date()))

        let next = model.nextUpdate(after: Date())
        timer?.invalidate()
        let timer = Timer(fire: next.date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(refresh: next.needsRefresh) }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // MARK: Full screen

    private func setUpStage() {
        let actions = StageActions(
            send: { [weak self] in self?.perform($0) },
            resetOffset: { [model] in model.resetOffset(now: Date()) },
            setMotion: { [weak self, model, looks] motion in
                model.stage.track.map { looks.setMotion(motion, for: $0) }
                self?.update(refresh: false)
            },
            setStrength: { [model, looks] strength in model.stage.track.map { looks.setStrength(strength, for: $0) } },
            setFont: { [model, looks] font in model.stage.track.map { looks.setFont(font, for: $0) } },
            toggleBeat: { [weak self, beats] in
                beats.isOn.toggle()
                self?.update(refresh: false)
            })
        let screen = StageScreen(state: { [model] in model.stage }, look: { [model, looks] in looks.look(for: model.stage.track) },
                                 isActive: { [model] in model.isStageVisible }, beats: beats, actions: actions)
        let stage = StageWindow(content: screen) { [weak self] in self?.perform($0) }
        stage.onVisibilityChange = { [weak self] isVisible in
            self?.model.isStageVisible = isVisible
            self?.update(refresh: isVisible)
        }
        self.stage = stage
    }

    private func perform(_ command: StageCommand) {
        switch command {
        case .player(let command): model.send(command)
        case .nudge(let seconds): model.adjustOffset(by: seconds, now: Date())
        case .close: stage?.close()
        }
    }

    @objc private func toggleStage() {
        guard let stage else { return }
        if stage.isOpen { stage.close() } else { stage.open() }
    }

    // MARK: Menu

    private func setUpMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "LyricBar")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        presentation.showMenu = { menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("全屏歌词", #selector(toggleStage), to: menu).state = stage?.isOpen == true ? .on : .off
        menu.addItem(.separator())
        for style in LyricStyle.allCases {
            let item = add(style.title, #selector(chooseStyle), to: menu)
            item.representedObject = style.rawValue
            item.state = style == presentation.style ? .on : .off
        }
        menu.addItem(.separator())
        addGlobalOffsets(to: menu)
        menu.addItem(.separator())
        add("暂时隐藏", #selector(toggleHidden), to: menu).state = model.isUserHidden ? .on : .off
        if store != nil { add("清除歌词缓存", #selector(clearCache), to: menu) }
        menu.addItem(.separator())
        add("退出", #selector(quit), to: menu)
    }

    /// Sound sent over AirPlay can lag by seconds, so most choices make lyrics slower.
    private func addGlobalOffsets(to menu: NSMenu) {
        let choices = NSMenu()
        for step in (-6...2).reversed() {
            let value = Double(step) / 2
            let title = step == 0 ? "正常" : String(format: "%@ %.1f 秒", step > 0 ? "快" : "慢", abs(value))
            let item = add(title, #selector(chooseGlobalOffset), to: choices)
            item.representedObject = value
            item.state = value == model.globalOffset ? .on : .off
        }
        let parent = NSMenuItem(title: "所有歌的快慢", action: nil, keyEquivalent: "")
        parent.submenu = choices
        menu.addItem(parent)
    }

    @discardableResult private func add(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func chooseStyle(_ sender: NSMenuItem) {
        guard let style = (sender.representedObject as? String).flatMap(LyricStyle.init) else { return }
        presentation.style = style
        UserDefaults.standard.set(style.rawValue, forKey: Self.styleKey)
    }

    @objc private func chooseGlobalOffset(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? Double else { return }
        model.setGlobalOffset(value, now: Date())
    }

    @objc private func toggleHidden() {
        model.isUserHidden.toggle()
        update(refresh: !model.isUserHidden)
    }

    /// The song now playing keeps its lyrics on screen. Others are looked up again when they play.
    @objc private func clearCache() {
        Task {
            do { try await store?.removeAll() } catch { NSApp.presentError(error) }
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
