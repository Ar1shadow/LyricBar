import LyricCore
import SwiftUI

/// Chooses the record on the turntable: a search, the records played before, and the songs of one album.
struct RecordPicker: View {
    @Bindable var browser: RecordBrowser
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [Color(white: 0.16), Color(white: 0.09)], startPoint: .top, endPoint: .bottom)
            Group {
                if let candidate = browser.vinyl.candidate {
                    SongList(browser: browser, candidate: candidate, close: close).transition(.opacity)
                } else {
                    AlbumList(browser: browser).transition(.opacity)
                }
            }
            .frame(maxWidth: 1180)
            .padding(.horizontal, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if browser.vinyl.candidate == nil {
                Button(browser.vinyl.isLoaded ? "回到歌词" : "退出", action: close)
                    .buttonStyle(PickerButtonStyle()).padding(28)
            }
        }
        .animation(.easeOut(duration: 0.2), value: browser.vinyl.candidate?.album.id)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }
}

// MARK: Albums

private struct AlbumList: View {
    @Bindable var browser: RecordBrowser
    @FocusState private var isSearching: Bool

    private let columns = [GridItem(.adaptive(minimum: 176, maximum: 220), spacing: 28, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack(spacing: 14) {
                Image(systemName: "magnifyingglass").opacity(0.6)
                TextField("搜索专辑或歌手, 按回车", text: $browser.text)
                    .textFieldStyle(.plain).focused($isSearching)
                    .onSubmit(browser.search)
            }
            .font(.system(size: 24, weight: .medium))
            .padding(.horizontal, 20).frame(height: 60)
            .background(.white.opacity(0.1), in: .rect(cornerRadius: 16))
            .padding(.top, 84)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let message = browser.message { Text(message).font(.system(size: 17)).opacity(0.85) }
                    switch browser.page {
                    case .shelf: shelf
                    case .searching: ProgressView("正在搜索").controlSize(.small).font(.system(size: 17))
                    case .results(let albums): results(albums)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.never)
        }
        .onAppear { isSearching = true }
    }

    @ViewBuilder private var shelf: some View {
        if browser.vinyl.records.isEmpty {
            Text("搜索手里的唱片, 选好后放下唱针, 按一次空格, 歌词就会跟着走.").font(.system(size: 17)).opacity(0.7)
        } else {
            Text("最近放过").font(.system(size: 20, weight: .semibold))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 32) {
                ForEach(browser.vinyl.records) { record in
                    let album = record.album
                    AlbumCard(browser: browser, id: album.id, coverURL: album.coverURL, title: album.title, artist: album.artist,
                              details: details(album.year, album.tracks.count)) { browser.open(record) }
                        .contextMenu {
                            if record.id != browser.vinyl.record?.id { Button("从列表里删除", role: .destructive) { browser.remove(record) } }
                        }
                }
            }
        }
    }

    @ViewBuilder private func results(_ albums: [AlbumSummary]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 32) {
            ForEach(albums) { album in
                AlbumCard(browser: browser, id: album.id, coverURL: album.coverURL, title: album.title, artist: album.artist,
                          details: details(album.year, album.trackCount)) { browser.open(album) }
            }
        }
        if !albums.isEmpty, !browser.hasSearchedElsewhere {
            Button("没有想要的? 再查其他地区", action: browser.searchElsewhere).buttonStyle(PickerButtonStyle())
        }
    }

    private func details(_ year: Int?, _ songs: Int) -> String {
        [year.map(String.init), "\(songs) 首"].compactMap(\.self).joined(separator: "  ")
    }
}

private struct AlbumCard: View {
    let browser: RecordBrowser
    let id: Int
    let coverURL: URL?
    let title: String
    let artist: String
    let details: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                CoverPicture(image: browser.covers[id])
                    .overlay { if browser.opening == id { ProgressView().padding(12).background(.black.opacity(0.5), in: .circle) } }
                    .padding(.bottom, 6)
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                Text(artist).font(.system(size: 14)).opacity(0.75).lineLimit(1)
                Text(details).font(.system(size: 13)).opacity(0.55)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(isHovered ? 0.8 : 1)
        .onHover { isHovered = $0 }
        .task(id: id) { await browser.loadCover(id, from: coverURL) }
    }
}

private struct CoverPicture: View {
    let image: NSImage?

    var body: some View {
        Color(white: 0.24)
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note").font(.system(size: 40)).foregroundStyle(.white.opacity(0.35))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.1)) }
    }
}

// MARK: Songs

private struct SongList: View {
    let browser: RecordBrowser
    let candidate: VinylModel.Candidate
    let close: () -> Void

    var body: some View {
        let album = candidate.album
        HStack(alignment: .top, spacing: 56) {
            VStack(alignment: .leading, spacing: 6) {
                Button(action: close) { Label("返回", systemImage: "chevron.left") }.buttonStyle(PickerButtonStyle())
                    .padding(.bottom, 18)
                CoverPicture(image: browser.covers[album.id]).padding(.bottom, 14)
                Text(album.title).font(.system(size: 22, weight: .semibold)).lineLimit(3)
                Text(album.artist).font(.system(size: 17)).opacity(0.75).lineLimit(2)
                if let year = album.year { Text(String(year)).font(.system(size: 15)).opacity(0.55) }
                Button("从第一首开始") { browser.start(at: 0) }
                    .buttonStyle(PickerButtonStyle(isProminent: true)).keyboardShortcut(.defaultAction).padding(.top, 18)
            }
            .frame(width: 340)
            VStack(alignment: .leading, spacing: 14) {
                Text("点一首歌, 从那首开始放. 在每一面的第一首旁边点 \"翻面\", 放到那里会停下来等你.")
                    .font(.system(size: 15)).opacity(0.7)
                if candidate.isGuessed {
                    Text("现在的翻面处是猜的. 和手里的唱片不一样, 就点一下改掉.").font(.system(size: 15)).foregroundStyle(.yellow.opacity(0.9))
                }
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(album.tracks.indices, id: \.self) { index in
                            if index == 0 || candidate.flips.contains(index) { sideTitle(index) }
                            SongRow(number: index + 1, track: album.tracks[index], showsArtist: album.tracks[index].artist != album.artist,
                                    lyrics: candidate.lyrics.results[index], isFlip: candidate.flips.contains(index),
                                    toggleFlip: index == 0 ? nil : { browser.vinyl.toggleFlip(at: index) }) { browser.start(at: index) }
                        }
                    }
                    .padding(.bottom, 60)
                }
                .scrollIndicators(.never)
            }
            .fixedSize(horizontal: false, vertical: false)
        }
        .padding(.top, 72)
        .task(id: album.id) { await browser.loadCover(album.id, from: album.coverURL) }
    }

    private func sideTitle(_ index: Int) -> some View {
        Text("第 \(candidate.flips.filter { $0 <= index }.count + 1) 面")
            .font(.system(size: 14, weight: .semibold)).opacity(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, index == 0 ? 0 : 20).padding(.bottom, 6).padding(.leading, 12)
    }
}

private struct SongRow: View {
    let number: Int
    let track: AlbumTrack
    let showsArtist: Bool
    /// nil while it is being looked up.
    let lyrics: LyricsResult?
    let isFlip: Bool
    let toggleFlip: (() -> Void)?
    let start: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: start) {
                HStack(spacing: 14) {
                    Text("\(number)").monospacedDigit().opacity(0.5).frame(width: 26, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title).lineLimit(1)
                        if showsArtist { Text(track.artist).font(.system(size: 13)).opacity(0.6).lineLimit(1) }
                    }
                    Spacer(minLength: 12)
                    Text(lyricsText).font(.system(size: 13)).opacity(0.55)
                    Text(length).monospacedDigit().opacity(0.6).frame(width: 52, alignment: .trailing)
                }
                .font(.system(size: 17))
                .padding(.horizontal, 8).frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("从这首开始放")
            Button("翻面") { toggleFlip?() }
                .buttonStyle(PickerButtonStyle(isProminent: isFlip, isSmall: true))
                .opacity(toggleFlip == nil ? 0 : 1).disabled(toggleFlip == nil)
                .accessibilityLabel("在第 \(number) 首之前翻面").accessibilityValue(isFlip ? "开" : "关")
                .accessibilityHidden(toggleFlip == nil)
                .padding(.horizontal, 10)
        }
        .background(.white.opacity(isHovered ? 0.1 : 0), in: .rect(cornerRadius: 8))
        .onHover { isHovered = $0 }
    }

    private var length: String {
        let seconds = Int(track.duration.rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var lyricsText: String {
        switch lyrics {
        case nil: "正在找歌词"
        case .found: "有歌词"
        case .notFound: "没有歌词"
        case .failed: "歌词没查到, 放的时候再试"
        }
    }
}

private struct PickerButtonStyle: ButtonStyle {
    var isProminent = false
    var isSmall = false
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: isSmall ? 13 : 15, weight: .medium))
            .foregroundStyle(isProminent ? .black : .white)
            .padding(.horizontal, isSmall ? 12 : 18).frame(height: isSmall ? 28 : 38)
            .background(.white.opacity((isProminent ? 0.88 : 0.1) + (configuration.isPressed ? 0.12 : isHovered ? 0.08 : 0)), in: .capsule)
            .contentShape(.capsule)
            .onHover { isHovered = $0 }
    }
}
