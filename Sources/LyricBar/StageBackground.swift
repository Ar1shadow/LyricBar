import LyricCore
import SwiftUI

/// Three large pools of colour that drift slowly over the base colour.
struct StageBackground: View {
    let palette: CoverPalette
    let motion: MotionStyle
    let isFlowing: Bool
    var beat = StageBeat()

    @State private var flow = FlowClock()
    @Environment(\.accessibilityReduceMotion) private var isReduced

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size, unit = max(size.width, size.height) / 100
            ZStack {
                Color(palette.base)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !isFlowing || isReduced)) { context in
                    let phase = flow.elapsed(at: context.date) * speed
                    ZStack {
                        pool(0, at: CGPoint(x: 15 * unit, y: 5 * unit), phase, unit)
                        pool(1, at: CGPoint(x: size.width - 15 * unit, y: 25 * unit), phase, unit)
                        pool(2, at: CGPoint(x: 55 * unit, y: size.height + 15 * unit), phase, unit)
                        if motion == .dance, !isReduced {
                            Color.white.opacity(CoverPalette.peakBrightening * beat.light(context.date))
                        }
                    }
                }
                if motion == .rock {
                    Image(decorative: Self.grain, scale: 2).resizable(resizingMode: .tile)
                        .opacity(0.08).blendMode(.overlay)
                }
            }
        }
        .clipped()
        .onAppear { if isFlowing { flow.run(at: Date()) } }
        .onChange(of: isFlowing) { isFlowing ? flow.run(at: Date()) : flow.stop(at: Date()) }
        .accessibilityHidden(true)
    }

    private var speed: Double {
        switch motion {
        case .dance: 0.5
        case .jazz: 0.16
        case .rock: 0.26
        case .folk: 0.05
        }
    }

    private func pool(_ index: Int, at center: CGPoint, _ phase: Double, _ unit: CGFloat) -> some View {
        let color = Color(palette.blobs[index]), radius = 48 * unit
        return Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0.75), color.opacity(0)], center: .center, startRadius: 0, endRadius: radius))
            .frame(width: 2 * radius, height: 2 * radius)
            .position(center)
            .offset(x: 12 * unit * sin(phase + Double(index) * 2), y: 9 * unit * cos(phase * 0.8 + Double(index)))
    }

    /// Paper grain, the same every time.
    private static let grain: CGImage = {
        let side = 256
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<side * side).map { _ in UInt8.random(in: 0...255, using: &generator) }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)!
    }()
}
