import AppKit
import LyricCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let styleKey = "lyricStyle"

    private let player: any PlayerSource
    private let model: IslandModel
    private let presentation: IslandPresentation
    /// nil in the demo, which caches nothing.
    private let store: LyricsStore?
    private let stage: StageController
    private var window: IslandWindow?
    private var statusItem: NSStatusItem?
    private var timer: Timer?

    init(isDemo: Bool) {
        let lyrics: any LyricsProviding, catalog: AlbumCatalog, shelf: RecordShelf, defaults: UserDefaults
        let recordLyrics: (LyricsStore) -> any LyricsProviding
        if isDemo {
            player = DemoPlayer()
            lyrics = DemoLyrics()
            store = nil
            catalog = AlbumCatalog(http: DemoRecords(), region: "US")
            shelf = RecordShelf(directory: FileManager.default.temporaryDirectory.appending(path: "LyricBar-demo-\(UUID().uuidString)"))
            defaults = DemoRecords.defaults()
            recordLyrics = { _ in DemoRecords() }
        } else {
            player = MusicPlayer()
            let directory = URL.applicationSupportDirectory.appending(path: "LyricBar/lyrics")
            let store = LyricsStore(directory: directory)
            lyrics = LyricsService(client: LRCLIBClient(http: URLSessionHTTP()), store: store)
            self.store = store
            catalog = AlbumCatalog(http: URLSessionHTTP(), region: Locale.current.region?.identifier ?? "US")
            shelf = RecordShelf(directory: URL.applicationSupportDirectory.appending(path: "LyricBar/records"))
            defaults = .standard
            recordLyrics = { LyricsService(client: LRCLIBClient(http: URLSessionHTTP()), store: $0) }
        }
        model = IslandModel(player: player, lyrics: lyrics, offsets: OffsetStore(defaults: .standard))
        let vinyl = VinylModel(shelf: shelf, defaults: defaults, offsets: OffsetStore(defaults: defaults), provider: recordLyrics) { album in
            guard let url = album.coverURL else { return nil }
            return await catalog.cover(url, side: 1000)
        }
        stage = StageController(model: model, vinyl: vinyl, browser: RecordBrowser(vinyl: vinyl, catalog: catalog, shelf: shelf),
                                songs: AlbumSongs(catalog: catalog))
        let style = UserDefaults.standard.string(forKey: Self.styleKey).flatMap(LyricStyle.init) ?? .standard
        presentation = IslandPresentation(style: style)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = IslandWindow(model: model, presentation: presentation)
        stage.onChange = { [weak self] in self?.update(refresh: $0) }
        setUpMenu()
        NSApp.mainMenu = Self.editMenu()
        player.onChange = { [weak self] in self?.update(refresh: true) }
        model.onScheduleChange = { [weak self] in self?.update(refresh: false) }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(refresh: true) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stage.sleep() }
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
        stage.update()

        let next = model.nextUpdate(after: Date())
        timer?.invalidate()
        let timer = Timer(fire: next.date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(refresh: next.needsRefresh) }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func toggleStage() { stage.toggle() }

    @objc private func playRecord() { stage.openVinyl() }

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
        add("全屏歌词", #selector(toggleStage), to: menu).state = stage.isOpen ? .on : .off
        add("放黑胶...", #selector(playRecord), to: menu)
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

    /// Never seen, because LyricBar has no menu bar, but without it Command-V does nothing in a text field.
    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let item = NSMenuItem()
        item.submenu = edit
        let menu = NSMenu()
        menu.addItem(item)
        return menu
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
