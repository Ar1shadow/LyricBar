import AppKit
import LyricCore
import SwiftUI

/// What the control bar can do.
struct StageActions {
    let send: (StageCommand) -> Void
    let resetOffset: () -> Void
    let setMotion: @MainActor @Sendable (MotionStyle) -> Void
    let setStrength: @MainActor @Sendable (MotionStrength) -> Void
    let setFont: @MainActor @Sendable (StageFont) -> Void
    let toggleBeat: () -> Void
    let setSource: @MainActor @Sendable (StageSource) -> Void
    let changeRecord: () -> Void
}

/// The full-screen picture with a control bar that comes and goes with the pointer.
struct StageScreen: View {
    let state: () -> StageState
    let look: () -> StageLook
    let isActive: () -> Bool
    let source: () -> StageSource
    let isPicking: () -> Bool
    let suggestsRestart: () -> Bool
    let beats: MusicBeats
    let browser: RecordBrowser
    let actions: StageActions

    @State private var pointer = PointerActivity()

    var body: some View {
        let isPicking = isPicking()
        ZStack {
            Color.black
            if isPicking {
                RecordPicker(browser: browser) { actions.send(.close) }.transition(.opacity)
            } else {
                stage.transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: isPicking)
        // The pointer is needed to pick something.
        .onChange(of: isPicking) { if isPicking { pointer.rest() } else { pointer.show() } }
    }

    private var stage: some View {
        let state = state(), source = source()
        return StageView(state: self.state, look: look, isActive: isActive, playRecord: { actions.setSource(.vinyl) },
                  beat: StageBeat(pulse: { [beats] in beats.follower.pulse(at: $0) }, light: { [beats] in beats.follower.light(at: $0) })) { palette in
            AnyView(VStack(spacing: 14) {
                if suggestsRestart(), pointer.isRecent || !state.clock.isPlaying {
                    Text("刚翻面? 唱针落下时按 P").font(.system(size: 15, weight: .medium)).foregroundStyle(Color(palette.ink))
                }
                StageControls(state: state, look: look(), palette: palette, source: source, followsBeat: beats.isOn, isDeaf: beats.isDeaf, actions: actions)
                    .opacity(pointer.isRecent ? 1 : 0)
                    .allowsHitTesting(pointer.isRecent)
            }
            .padding(.bottom, 32)
            .animation(.easeOut(duration: pointer.isRecent ? 0.25 : 0.6), value: pointer.isRecent))
        }
            .contentShape(.rect)
            .onContinuousHover(coordinateSpace: .global) { phase in
                if case .active(let location) = phase { pointer.moved(to: location) }
            }
            // The arrow keys would otherwise change the offset without a trace.
            .onChange(of: SongOffset(song: state.track?.key, offset: state.offset)) { old, new in
                if old.song == new.song { pointer.show() }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in pointer.menuOpened() }
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in pointer.menuClosed() }
    }
}

private struct SongOffset: Equatable {
    let song: String?
    let offset: TimeInterval
}

/// Whether the pointer moved a moment ago.
@MainActor @Observable private final class PointerActivity {
    private(set) var isRecent = false
    @ObservationIgnored private var location: CGPoint?
    @ObservationIgnored private var isMenuOpen = false
    @ObservationIgnored private var hiding: Task<Void, Never>?

    /// Also called without any movement, when something under the pointer changes.
    func moved(to location: CGPoint) {
        guard location != self.location else { return }
        self.location = location
        show()
    }

    func show() {
        if !isRecent { isRecent = true }
        hiding?.cancel()
        guard !isMenuOpen else { return }
        hiding = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            isRecent = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    /// Stays visible until the next movement.
    func rest() {
        hiding?.cancel()
        NSCursor.setHiddenUntilMouseMoves(false)
    }

    func menuOpened() {
        isMenuOpen = true
        hiding?.cancel()
    }

    func menuClosed() {
        isMenuOpen = false
        if isRecent { show() }
    }
}

struct StageControls: View {
    let state: StageState
    let look: StageLook
    let palette: CoverPalette
    let source: StageSource
    let followsBeat: Bool
    let isDeaf: Bool
    let actions: StageActions

    private var ink: Color { Color(palette.ink) }

    var body: some View {
        VStack(spacing: 10) {
            if source == .music, look.motion == .dance, followsBeat, isDeaf {
                HStack(spacing: 4) {
                    Text("听不到声音, 可能没有允许录制").font(.system(size: 13)).padding(.leading, 12)
                    Button("打开系统设置") { NSWorkspace.shared.open(Self.audioSettings) }
                }
                .foregroundStyle(ink)
                .buttonStyle(StageButtonStyle(ink: ink))
                .padding(5)
                .background(ink.opacity(0.07), in: .capsule)
            }
            bar
        }
        .environment(\.colorScheme, palette.isLight ? .light : .dark)
        .fixedSize()
    }

    private static let audioSettings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!

    private var bar: some View {
        HStack(spacing: 4) {
            choice("来源", source, StageSource.allCases, \.title, actions.setSource)
            if source == .vinyl { Button("换唱片", action: actions.changeRecord) }
            divider
            button("backward.fill", "上一首", .player(.previous))
            button(state.clock.isPlaying ? "pause.fill" : "play.fill", state.clock.isPlaying ? "暂停" : "播放", .player(.playPause))
            button("forward.fill", "下一首", .player(.next))
            divider
            Group {
                Button("慢 0.5") { actions.send(.nudge(-0.5)) }.accessibilityLabel("歌词慢 0.5 秒")
                if source == .music {
                    Button(offsetText, action: actions.resetOffset).monospacedDigit()
                        .accessibilityLabel("偏移归零").accessibilityValue(offsetText)
                } else {
                    // All corrections of this side. Taking them back would only make the lyrics wrong again.
                    Text(offsetText).monospacedDigit().font(.system(size: 13, weight: .medium)).foregroundStyle(ink.opacity(0.65)).padding(.horizontal, 12)
                        .accessibilityLabel("一共调了 \(offsetText)")
                }
                Button("快 0.5") { actions.send(.nudge(0.5)) }.accessibilityLabel("歌词快 0.5 秒")
            }
            .disabled(state.status != .lyrics)
            divider
            Group {
                choice("风格", look.motion, MotionStyle.allCases, \.title, actions.setMotion)
                choice("档位", look.strength, MotionStrength.allCases, \.title, actions.setStrength)
                choice("字体", look.font, StageFont.allCases, \.title, actions.setFont)
                // The other styles have a rhythm of their own.
                if source == .music, look.motion == .dance {
                    Button(action: actions.toggleBeat) {
                        HStack(spacing: 5) {
                            Text("跟着鼓点").opacity(0.65)
                            Text(followsBeat ? "开" : "关")
                        }
                    }
                    .accessibilityLabel("跟着鼓点").accessibilityValue(followsBeat ? "开" : "关")
                }
            }
            .disabled(state.track == nil)
            divider
            button("xmark", "退出全屏歌词", .close)
        }
        .buttonStyle(StageButtonStyle(ink: ink))
        .padding(5)
        // Only a hint of a bar, in the colour of the lyrics, so that it belongs to the picture.
        .background(ink.opacity(0.07), in: .capsule)
    }

    private var offsetText: String { state.offset == 0 ? "0 秒" : String(format: "%+.1f 秒", state.offset) }

    private var divider: some View { Rectangle().fill(ink.opacity(0.15)).frame(width: 1, height: 16).padding(.horizontal, 4) }

    private func button(_ symbol: String, _ label: String, _ command: StageCommand) -> some View {
        Button { actions.send(command) } label: { Image(systemName: symbol) }
            .accessibilityLabel(label).help(label)
    }

    private func choice<Value: Hashable>(_ name: String, _ value: Value, _ all: [Value], _ title: KeyPath<Value, String>,
                                         _ set: @escaping @MainActor @Sendable (Value) -> Void) -> some View {
        Menu {
            Picker(name, selection: Binding(get: { value }, set: set)) {
                ForEach(all, id: \.self) { Text($0[keyPath: title]).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Text(name).opacity(0.65)
                Text(value[keyPath: title])
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityValue(value[keyPath: title])
    }
}

private struct StageButtonStyle: ButtonStyle {
    let ink: Color
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(ink.opacity(!isEnabled ? 0.3 : isHovered ? 1 : 0.8))
            .padding(.horizontal, 12)
            .frame(minWidth: 40)
            .frame(height: 32)
            .background(ink.opacity(!isEnabled ? 0 : configuration.isPressed ? 0.22 : isHovered ? 0.12 : 0), in: .capsule)
            .contentShape(.capsule)
            .onHover { isHovered = $0 }
    }
}

private extension MotionStyle {
    var title: String {
        switch self {
        case .dance: "Dance pop"
        case .jazz: "爵士"
        case .rock: "摇滚"
        case .folk: "民谣"
        }
    }
}

private extension MotionStrength {
    var title: String {
        switch self {
        case .light: "轻"
        case .medium: "中"
        case .strong: "强"
        }
    }
}

private extension StageFont {
    var title: String {
        switch self {
        case .followStyle: "跟随风格"
        case .standard: "默认"
        case .pixel: "像素"
        case .script: "花体"
        }
    }
}
