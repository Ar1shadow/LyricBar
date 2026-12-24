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
}

/// The full-screen picture with a control bar that comes and goes with the pointer.
struct StageScreen: View {
    let state: () -> StageState
    let look: () -> StageLook
    let isActive: () -> Bool
    let actions: StageActions

    @State private var pointer = PointerActivity()

    var body: some View {
        let state = state()
        StageView(state: self.state, look: look, isActive: isActive)
            .overlay(alignment: .bottom) {
                StageControls(state: state, look: look(), actions: actions)
                    .padding(.bottom, 32)
                    .opacity(pointer.isRecent ? 1 : 0)
                    .allowsHitTesting(pointer.isRecent)
                    .animation(.easeOut(duration: 0.25), value: pointer.isRecent)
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

    func menuOpened() {
        isMenuOpen = true
        hiding?.cancel()
    }

    func menuClosed() {
        isMenuOpen = false
        if isRecent { show() }
    }
}

private struct StageControls: View {
    let state: StageState
    let look: StageLook
    let actions: StageActions

    var body: some View {
        HStack(spacing: 6) {
            button("backward.fill", "上一首", .player(.previous))
            button(state.clock.isPlaying ? "pause.fill" : "play.fill", state.clock.isPlaying ? "暂停" : "播放", .player(.playPause))
            button("forward.fill", "下一首", .player(.next))
            divider
            Group {
                Button("慢 0.5") { actions.send(.nudge(-0.5)) }.accessibilityLabel("歌词慢 0.5 秒")
                Button(offsetText, action: actions.resetOffset).monospacedDigit()
                    .accessibilityLabel("偏移归零").accessibilityValue(offsetText)
                Button("快 0.5") { actions.send(.nudge(0.5)) }.accessibilityLabel("歌词快 0.5 秒")
            }
            .disabled(state.status != .lyrics)
            divider
            Group {
                choice("风格", look.motion, MotionStyle.allCases, \.title, actions.setMotion)
                choice("档位", look.strength, MotionStrength.allCases, \.title, actions.setStrength)
                choice("字体", look.font, StageFont.allCases, \.title, actions.setFont)
            }
            .disabled(state.track == nil)
            divider
            button("xmark", "退出全屏歌词", .close)
        }
        .buttonStyle(StageButtonStyle())
        .padding(6)
        .background(.black.opacity(0.62), in: .capsule)
        .overlay { Capsule().strokeBorder(.white.opacity(0.14)) }
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }

    private var offsetText: String { state.offset == 0 ? "0 秒" : String(format: "%+.1f 秒", state.offset) }

    private var divider: some View { Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 20).padding(.horizontal, 4) }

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
            Text("\(name): \(value[keyPath: title])")
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
    }
}

private struct StageButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.35))
            .padding(.horizontal, 12)
            .frame(minWidth: 40)
            .frame(height: 36)
            .background(.white.opacity(!isEnabled ? 0 : configuration.isPressed ? 0.28 : isHovered ? 0.16 : 0), in: .capsule)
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
