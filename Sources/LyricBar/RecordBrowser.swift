import AppKit
import LyricCore
import Observation

/// Finds a record: among those that were played, or with a search.
@MainActor @Observable final class RecordBrowser {
    enum Page: Equatable {
        case shelf
        case searching
        case results([AlbumSummary])
    }

    var text = "" {
        didSet { if text.isEmpty, text != oldValue { showShelf() } }
    }
    private(set) var page = Page.shelf
    private(set) var message: String?
    /// Results of other regions are there, or on their way.
    private(set) var hasSearchedElsewhere = false
    /// The album whose songs are being fetched.
    private(set) var opening: Int?
    private(set) var covers: [Int: NSImage] = [:]

    let vinyl: VinylModel
    @ObservationIgnored var onStart: (() -> Void)?

    @ObservationIgnored private let catalog: AlbumCatalog
    @ObservationIgnored private let shelf: RecordShelf
    @ObservationIgnored private var task: Task<Void, Never>?
    /// What the results on the page were found with.
    @ObservationIgnored private var searched = ""

    init(vinyl: VinylModel, catalog: AlbumCatalog, shelf: RecordShelf) {
        self.vinyl = vinyl
        self.catalog = catalog
        self.shelf = shelf
    }

    // MARK: Searching

    func search() {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        searched = query
        hasSearchedElsewhere = false
        page = .searching
        // Covers of earlier results would pile up.
        covers = covers.filter { id, _ in vinyl.records.contains { $0.id == id } }
        run { [catalog] in
            let found = try await catalog.search(query)
            return { browser in
                browser.page = .results(found)
                if found.isEmpty { browser.message = "没有找到. 试试只写专辑名或歌手, 或换一种文字." }
            }
        }
    }

    func searchElsewhere() {
        guard case .results(let known) = page, !hasSearchedElsewhere else { return }
        hasSearchedElsewhere = true
        run { [catalog, searched] in
            let found = try await catalog.searchElsewhere(searched)
            return { browser in
                let new = found.filter { album in !known.contains { $0.id == album.id } }
                browser.page = .results(known + new)
                if new.isEmpty { browser.message = "其他地区也没有更多结果." }
            }
        }
    }

    func open(_ summary: AlbumSummary) {
        if let record = vinyl.records.first(where: { $0.id == summary.id }) { return open(record) }
        opening = summary.id
        run { [catalog] in
            let album = try await catalog.album(summary)
            return { $0.vinyl.look(at: album, now: Date()) }
        }
    }

    func open(_ record: ShelfRecord) {
        cancel()
        vinyl.look(at: record.album, now: Date())
    }

    func start(at track: Int) {
        vinyl.start(at: track, now: Date())
        onStart?()
    }

    func remove(_ record: ShelfRecord) {
        Task { await vinyl.remove(record.id) }
    }

    private func showShelf() {
        cancel()
        page = .shelf
    }

    private func cancel() {
        task?.cancel()
        opening = nil
        message = nil
    }

    /// Only the latest request may change the page.
    private func run(_ work: @escaping @Sendable () async throws -> @MainActor (RecordBrowser) -> Void) {
        task?.cancel()
        message = nil
        task = Task {
            do {
                let show = try await work()
                guard !Task.isCancelled else { return }
                opening = nil
                show(self)
            } catch {
                guard !Task.isCancelled else { return }
                opening = nil
                if page == .searching { page = .results([]) }
                hasSearchedElsewhere = false
                message = switch error as? CatalogError ?? .offline {
                case .offline: "连不上网络. 放过的唱片仍然可以放."
                case .busy: "查得太快了, 请等一分钟再试."
                case .incomplete: "这张专辑的曲目不完整, 后面的歌会对不上. 请换一个版本."
                }
            }
        }
    }

    // MARK: Covers

    func loadCover(_ id: Int, from url: URL?) async {
        guard covers[id] == nil else { return }
        var data = await shelf.cover(id)
        if data == nil, let url { data = await catalog.cover(url, side: 400) }
        if let image = data.flatMap(NSImage.init(data:)) { covers[id] = image }
    }
}
