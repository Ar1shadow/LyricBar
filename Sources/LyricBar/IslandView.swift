import LyricCore
import SwiftUI

/// What the window decides and the view shows.
@MainActor @Observable final class IslandPresentation {
    var isExpanded = false
    var notch = CGSize(width: 185, height: 32)
    var style: LyricStyle
    /// Opens the same menu as the menu bar icon, which the island or the notch can cover.
    @ObservationIgnored var showMenu: () -> Void = {}

    init(style: LyricStyle) { self.style = style }
}

struct IslandView: View {
    static let windowSize = CGSize(width: IslandLayout.maximumWidth, height: 260)

    let model: IslandModel
    let presentation: IslandPresentation

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = Self.size(model: model, presentation: presentation)
        let shape = UnevenRoundedRectangle(
            bottomLeadingRadius: presentation.isExpanded ? 22 : radius(for: size),
            bottomTrailingRadius: presentation.isExpanded ? 22 : radius(for: size)
        )
        ZStack(alignment: .top) {
            if presentation.isExpanded {
                ExpandedIsland(model: model, presentation: presentation)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            } else {
                RestingIsland(model: model, presentation: presentation)
                    .transition(.opacity)
            }
        }
        // The contents keep their own size, so only the black shape is animated from frame to frame.
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(.black)
        .clipShape(shape)
        .animation(reduceMotion ? nil : .spring(duration: 0.42, bounce: 0.16), value: size)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: presentation.isExpanded)
        .frame(width: Self.windowSize.width, height: Self.windowSize.height, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    static func size(model: IslandModel, presentation: IslandPresentation) -> CGSize {
        if model.content == .hidden { return presentation.notch }
        if presentation.isExpanded {
            return CGSize(width: IslandLayout.expandedWidth,
                          height: presentation.notch.height + ExpandedIsland.height(model: model))
        }
        return RestingIsland.layout(model: model, presentation: presentation).size
    }

    private func radius(for size: CGSize) -> CGFloat { size.height > presentation.notch.height ? 14 : 8 }
}

private struct RestingIsland: View {
    let model: IslandModel
    let presentation: IslandPresentation

    static func layout(model: IslandModel, presentation: IslandPresentation) -> IslandLayout {
        let style = presentation.style
        let width: CGFloat = switch model.content {
        case .lyrics(let frame): frame.current.map { style.width(of: $0, role: .current) } ?? 0
        case .trackInfo(let track): LyricStyle.standard.width(of: track.summary, role: .current)
        case .hidden, .collapsed, .permissionNeeded: 0
        }
        let isLyrics = if case .lyrics = model.content { true } else { false }
        return .resting(model.content, notch: presentation.notch, currentWidth: width,
                        canShrink: isLyrics ? style.canShrink : true)
    }

    var body: some View {
        let layout = Self.layout(model: model, presentation: presentation)
        let width = layout.size.width - 2 * IslandLayout.horizontalPadding
        VStack(spacing: 0) {
            switch model.content {
            case .hidden, .collapsed:
                EmptyView()
            case .permissionNeeded:
                info("需要允许控制音乐", width: width, fit: .normal)
            case .trackInfo(let track):
                // Long names are cut off rather than scrolled: this line may only show for two seconds.
                info(track.summary, width: width, fit: layout.fit == .scrolling ? .normal : layout.fit)
            case .lyrics(let frame):
                LyricLines(frame: frame, style: presentation.style, currentRole: .current, nextRole: .next,
                           width: width, fit: layout.fit, lineStart: model.lineStart, lineEndsAt: model.lineEndsAt, isPlaying: model.isPlaying)
            }
        }
        .padding(.top, presentation.notch.height - 1)
        .frame(width: layout.size.width, alignment: .top)
        .fixedSize()
    }

    private func info(_ text: String, width: CGFloat, fit: LineFit) -> some View {
        LyricLabel(text: text, style: .standard, role: .current, width: width, fit: fit)
            .id(text)
            .transition(.opacity)
    }
}

/// The current line above the next one. New lines rise into place.
private struct LyricLines: View {
    let frame: LyricFrame
    let style: LyricStyle
    let currentRole: LineRole
    let nextRole: LineRole
    let width: CGFloat
    let fit: LineFit
    let lineStart: TimeInterval?
    let lineEndsAt: Date?
    let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            line(frame.current, role: currentRole, fit: fit, id: lineStart)
            line(frame.next, role: nextRole, fit: .normal, id: nil)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: frame)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: lineStart)
    }

    /// `id` makes a repeated line a new view, so that it scrolls from its beginning again.
    private func line(_ text: String?, role: LineRole, fit: LineFit, id: TimeInterval?) -> some View {
        ZStack {
            if let text {
                LyricLabel(text: text, style: style, role: role, width: width, fit: fit, scrollEnd: lineEndsAt, isPlaying: isPlaying)
                    .id("\(style.rawValue)|\(id ?? 0)|\(text)")
                    .transition(.asymmetric(insertion: .offset(y: 8).combined(with: .opacity), removal: .opacity))
            }
        }
        .frame(width: width, height: role.lineHeight)
    }
}

private struct ExpandedIsland: View {
    private enum Metric {
        static let padding: CGFloat = 20
        static let gap: CGFloat = 12
        static let details: CGFloat = 40
        static let offsets: CGFloat = 26
    }

    let model: IslandModel
    let presentation: IslandPresentation

    /// Height below the notch.
    static func height(model: IslandModel) -> CGFloat {
        if model.content == .permissionNeeded { return 80 }
        let base = Metric.gap + Metric.details + 16
        let lyrics = 6 + LineRole.expandedCurrent.lineHeight + LineRole.expandedNext.lineHeight + 6 + Metric.offsets
        return model.hasLyrics ? base + lyrics : base
    }

    var body: some View {
        let width = IslandLayout.expandedWidth - 2 * Metric.padding
        VStack(spacing: 0) {
            if model.content == .permissionNeeded {
                PermissionPrompt()
            } else {
                if model.hasLyrics {
                    lyrics(width: width).padding(.top, 6)
                }
                TrackDetails(model: model).frame(height: Metric.details).padding(.top, Metric.gap)
                if model.hasLyrics {
                    OffsetControls(model: model).frame(height: Metric.offsets).padding(.top, 6)
                }
            }
        }
        .frame(width: width)
        .padding(.top, presentation.notch.height)
        .frame(width: IslandLayout.expandedWidth, alignment: .top)
        .overlay(alignment: .topTrailing) {
            Button(action: presentation.showMenu) {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(RoundButtonStyle(diameter: 26))
            .accessibilityLabel("菜单")
            .padding(.top, 4)
            .padding(.trailing, 20)
        }
        .fixedSize()
    }

    private func lyrics(width: CGFloat) -> some View {
        let style = presentation.style
        let textWidth = model.frame.current.map { style.width(of: $0, role: .expandedCurrent) } ?? 0
        return LyricLines(frame: model.frame, style: style, currentRole: .expandedCurrent, nextRole: .expandedNext,
                          width: width, fit: .fitting(textWidth, into: width, canShrink: style.canShrink),
                          lineStart: model.lineStart, lineEndsAt: model.lineEndsAt, isPlaying: model.isPlaying)
    }
}

private struct PermissionPrompt: View {
    private static let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!

    var body: some View {
        VStack(spacing: 10) {
            Text("需要允许控制音乐").font(.system(size: 13, weight: .semibold))
            Button("打开系统设置") { NSWorkspace.shared.open(Self.settings) }
                .buttonStyle(PillButtonStyle())
        }
        .padding(.top, 8)
    }
}

private struct TrackDetails: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 10) {
            cover.frame(width: 38, height: 38).clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 1) {
                Text(model.track?.title ?? "").font(.system(size: 12, weight: .semibold))
                Text(model.track?.artist ?? "").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                control("backward.fill", label: "上一首", .previous)
                control(model.isPlaying ? "pause.fill" : "play.fill", label: model.isPlaying ? "暂停" : "播放", .playPause)
                control("forward.fill", label: "下一首", .next)
            }
        }
    }

    @ViewBuilder private var cover: some View {
        if let data = model.artwork, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().scaledToFill()
        } else {
            ZStack {
                Color(white: 0.2)
                Image(systemName: "music.note").foregroundStyle(.secondary)
            }
        }
    }

    private func control(_ symbol: String, label: String, _ command: PlayerCommand) -> some View {
        Button { model.send(command) } label: {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(RoundButtonStyle())
        .accessibilityLabel(label)
    }
}

private struct OffsetControls: View {
    let model: IslandModel

    var body: some View {
        HStack(spacing: 8) {
            Button("慢 0.5") { model.adjustOffset(by: -0.5, now: Date()) }
                .accessibilityLabel("歌词慢 0.5 秒")
            Button { model.resetOffset(now: Date()) } label: {
                Text(offsetText).monospacedDigit().frame(minWidth: 56)
            }
            .accessibilityLabel("偏移归零")
            .accessibilityValue(offsetText)
            Button("快 0.5") { model.adjustOffset(by: 0.5, now: Date()) }
                .accessibilityLabel("歌词快 0.5 秒")
        }
        .buttonStyle(PillButtonStyle())
    }

    private var offsetText: String {
        model.offset == 0 ? "0 秒" : String(format: "%+.1f 秒", model.offset)
    }
}

private struct RoundButtonStyle: ButtonStyle {
    var diameter: CGFloat = 34
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(.white.opacity(configuration.isPressed ? 0.28 : isHovered ? 0.16 : 0), in: .circle)
            .contentShape(.circle)
            .onHover { isHovered = $0 }
    }
}

private struct PillButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(.white.opacity(configuration.isPressed ? 0.28 : isHovered ? 0.18 : 0.1), in: .capsule)
            .contentShape(.capsule)
            .onHover { isHovered = $0 }
    }
}

extension Track {
    var summary: String { artist.isEmpty ? title : "\(title) - \(artist)" }
}
