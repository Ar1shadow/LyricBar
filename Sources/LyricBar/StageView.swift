import LyricCore
import SwiftUI

/// The full-screen picture: cover on the left, lyrics on the right. Knows nothing about where the music comes from.
struct StageView: View {
    let state: () -> StageState
    let look: () -> StageLook
    /// False while nobody can see it, which stops all motion.
    let isActive: () -> Bool
    let beat: StageBeat
    /// Offered while Music plays nothing.
    let playRecord: (() -> Void)?
    /// Shown instead of the lyrics.
    let songs: AlbumSongs.Result?
    let findSongsAgain: () -> Void
    /// Drawn at the bottom in the colours of the cover.
    let controls: (CoverPalette) -> AnyView

    @State private var art: Art

    init(state: @escaping () -> StageState, look: @escaping () -> StageLook, isActive: @escaping () -> Bool = { true },
         playRecord: (() -> Void)? = nil, beat: StageBeat = StageBeat(),
         songs: AlbumSongs.Result? = nil, findSongsAgain: @escaping () -> Void = {},
         controls: @escaping (CoverPalette) -> AnyView = { _ in AnyView(EmptyView()) }) {
        self.beat = beat
        self.playRecord = playRecord
        self.songs = songs
        self.findSongsAgain = findSongsAgain
        self.controls = controls
        self.state = state
        self.look = look
        self.isActive = isActive
        _art = State(initialValue: Art(cover: state().cover, motion: look().motion))
    }

    var body: some View {
        let state = state(), look = look(), isActive = isActive()
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                StageBackground(palette: art.palette, motion: look.motion, isFlowing: isActive && state.clock.isPlaying, beat: beat)
                HStack(spacing: size.width * 0.1) {
                    CoverColumn(art: art, track: state.track, screen: size, isMoving: look.motion == .dance && isActive && state.clock.isPlaying, beat: beat)
                        .frame(width: size.width * 0.28)
                    ZStack {
                        if let songs {
                            StageSongs(result: songs, track: state.track, ink: Color(art.palette.ink), screen: size, retry: findSongsAgain)
                                .environment(\.colorScheme, art.palette.isLight ? .light : .dark)
                                .transition(.opacity)
                        } else {
                            LyricColumn(state: state, look: look, palette: art.palette, screen: size, isActive: isActive, beat: beat, playRecord: playRecord)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.3), value: songs == nil)
                    .frame(width: size.width * 0.52)
                }
                .padding(.horizontal, size.width * 0.05)
            }
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .bottom) { controls(art.palette) }
        }
        .ignoresSafeArea()
        .task(id: ArtKey(cover: state.cover?.id, motion: look.motion)) {
            guard !art.shows(state.cover, look.motion) else { return }
            let new = await Task.detached { [cover = state.cover] in Art(cover: cover, motion: look.motion) }.value
            if !Task.isCancelled { withAnimation(.easeInOut(duration: 1)) { art = new } }
        }
    }
}

private struct ArtKey: Hashable {
    let cover: Int?
    let motion: MotionStyle
}

/// A cover with the colours taken from it.
private struct Art: @unchecked Sendable {
    let cover: StageCover?
    let motion: MotionStyle
    let image: NSImage?
    let palette: CoverPalette

    init(cover: StageCover?, motion: MotionStyle) {
        self.cover = cover
        self.motion = motion
        image = cover?.data.flatMap(NSImage.init(data:))
        palette = .make(imageData: cover?.data, style: motion)
    }

    func shows(_ cover: StageCover?, _ motion: MotionStyle) -> Bool { self.cover == cover && self.motion == motion }
}

private struct CoverColumn: View {
    let art: Art
    let track: Track?
    let screen: CGSize
    let isMoving: Bool
    let beat: StageBeat

    @Environment(\.accessibilityReduceMotion) private var isReduced

    private var side: CGFloat { min(screen.width * 0.28, screen.height * 0.62) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !isMoving || isReduced)) { context in
                picture
                    .frame(width: side, height: side)
                    .clipShape(.rect(cornerRadius: 12))
                    // Keeps a black or white cover apart from a background of the same colour.
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color(art.palette.ink).opacity(0.12)) }
                    .shadow(color: .black.opacity(0.35), radius: 30, y: 20)
                    .scaleEffect(isMoving && !isReduced ? 1 + 0.035 * (beat.pulse(context.date) ?? 0) : 1)
            }
            .padding(.bottom, 18)
            Text(track?.title ?? "")
                .font(.system(size: min(max(screen.width * 0.015, 15), 26), weight: .semibold))
            Group {
                Text(track?.artist ?? "")
                Text(track?.album ?? "")
            }
            .font(.system(size: min(max(screen.width * 0.0115, 13), 20)))
            .opacity(0.75)
        }
        .lineLimit(1)
        .foregroundStyle(Color(art.palette.ink))
    }

    @ViewBuilder private var picture: some View {
        if let image = art.image {
            Color.clear.overlay { Image(nsImage: image).resizable().scaledToFill() }
                .id(art.cover?.id).transition(.opacity)
        } else {
            ZStack {
                Color(white: 0.24)
                Image(systemName: "music.note").font(.system(size: screen.width * 0.07)).foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}

private struct LyricColumn: View {
    let state: StageState
    let look: StageLook
    let palette: CoverPalette
    let screen: CGSize
    let isActive: Bool
    let beat: StageBeat
    let playRecord: (() -> Void)?

    /// Rockwell is wide, so it is set a little smaller.
    private var fontSize: CGFloat { screen.width * (look.motion == .rock && look.font == .followStyle ? 0.051 : 0.056) }

    var body: some View {
        ZStack(alignment: .leading) {
            switch state.status {
            case .lyrics:
                StageLyrics(state: state, look: look, palette: palette, width: screen.width * 0.52, fontSize: fontSize, isActive: isActive, beat: beat)
                    // Puts the bottom of the current line at 64% of the height.
                    .padding(.bottom, max(screen.height * 0.36 - fontSize * 1.75, 0))
            case .titleOnly:
                TitleCard(track: state.track, look: look, fontSize: fontSize)
                    // Lyrics that are on this Mac arrive sooner than this, and the title should not flash.
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.5).delay(0.3)), removal: .identity))
            case .needle:
                NeedleCard(prompt: "唱针落下时按空格", track: state.track, hint: nil, look: look, fontSize: fontSize)
            case .flip:
                NeedleCard(prompt: "翻面, 唱针落下时按空格", track: state.track, hint: "这里不用翻面? 按 N 继续", look: look, fontSize: fontSize)
            case .idle:
                VStack(alignment: .leading, spacing: 20) {
                    Text("在 \"音乐\" 里放一首歌").font(.system(size: fontSize * 0.5, weight: .semibold))
                    if let playRecord { Button("放黑胶", action: playRecord).controlSize(.large) }
                }
            case .permissionNeeded:
                VStack(alignment: .leading, spacing: 20) {
                    Text("需要允许控制音乐").font(.system(size: fontSize * 0.5, weight: .semibold))
                    Button("打开系统设置") { NSWorkspace.shared.open(PermissionPrompt.settings) }
                        .controlSize(.large)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .foregroundStyle(Color(palette.ink))
        .animation(.default, value: state.status)
    }
}

/// What to do with the record, and the song that comes next.
private struct NeedleCard: View {
    let prompt: String
    let track: Track?
    let hint: String?
    let look: StageLook
    let fontSize: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: fontSize * 0.6) {
            Text(prompt).font(.system(size: fontSize * 0.5, weight: .semibold))
            TitleCard(track: track, look: look, fontSize: fontSize)
            if let hint { Text(hint).font(.system(size: fontSize * 0.3)).opacity(0.75) }
        }
    }
}

private struct TitleCard: View {
    let track: Track?
    let look: StageLook
    let fontSize: CGFloat

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(alignment: .leading, spacing: fontSize * 0.3) {
            text(track?.title ?? "", size: fontSize).lineLimit(3)
            text(track?.artist ?? "", size: fontSize * 0.42).lineLimit(2).opacity(0.75)
        }
    }

    private func text(_ text: String, size: CGFloat) -> some View {
        let size = look.font.sizes(near: size, displayScale: displayScale)[0]
        return Text(look.font.displayed(text)).font(Font(look.font.font(for: text, motion: look.motion, size: size)))
    }
}
