import SwiftUI

/// A row of controls that is rolled up in a ball at its right end. The ball rolls to the left and leaves the row behind it.
struct RollingBar<Controls: View>: View {
    static var height: CGFloat { 42 }

    let isOpen: Bool
    let ink: Color
    let toggle: () -> Void
    @ViewBuilder let controls: Controls

    @Environment(\.accessibilityReduceMotion) private var isReduced

    var body: some View {
        controls
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
            .padding(.leading, Self.height + 4)
            .padding(.trailing, 5)
            .frame(height: Self.height)
            .modifier(Roll(progress: isOpen ? 1 : 0, ink: ink, ball: Ball(isOpen: isOpen, ink: ink, toggle: toggle)))
            .animation(isReduced ? nil : .smooth(duration: 0.7), value: isOpen)
    }
}

struct Roll: ViewModifier, Animatable {
    /// 0 is a ball at the right end, 1 the whole row with the ball at its left end.
    var progress: Double
    let ink: Color
    let ball: Ball

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            // The ball is see-through, so a control appears only when the ball has passed it.
            .mask { row { width, side in Rectangle().frame(width: (width - side) * progress).frame(maxWidth: .infinity, alignment: .trailing) } }
            // Only a hint of a bar, in the colour of the lyrics, so that it belongs to the picture.
            .background {
                row { width, side in
                    Capsule().fill(ink.opacity(0.07)).frame(width: side + (width - side) * progress).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .overlay {
                row { width, side in
                    ball
                        .frame(width: side, height: side)
                        .rotationEffect(.degrees(-360 * turns(distance: width - side, side: side) * progress))
                        .offset(x: (width - side) * (1 - progress))
                }
            }
    }

    private func row(@ViewBuilder _ content: @escaping (_ width: CGFloat, _ side: CGFloat) -> some View) -> some View {
        GeometryReader { content($0.size.width, $0.size.height) }
    }

    /// As many as a real ball would make, but whole, so that it ends upright.
    private func turns(distance: CGFloat, side: CGFloat) -> Double { (distance / (.pi * side)).rounded() }
}

struct Ball: View {
    let isOpen: Bool
    let ink: Color
    let toggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: toggle) {
            Image(systemName: "music.note")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(ink.opacity(isHovered || isOpen ? 1 : 0.6))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ink.opacity(isHovered ? 0.2 : 0.1), in: .circle)
                .overlay { Circle().strokeBorder(ink.opacity(0.12)) }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isOpen ? "收起" : "控制")
        .accessibilityLabel(isOpen ? "收起控制栏" : "展开控制栏")
    }
}
