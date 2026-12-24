import Foundation

/// How a word is drawn at one moment. Distances are in multiples of the font size, angles in degrees.
public struct WordPose: Equatable, Sendable {
    public var opacity = 1.0
    public var x = 0.0
    public var y = 0.0
    public var scale = 1.0
    public var rotation = 0.0
    public var blur = 0.0
    /// The part that is written already, from the left.
    public var reveal = 1.0
    /// How far the coloured layers of a badly registered print are apart.
    public var misprint = 0.0

    public init() {}
}

/// Turns progress and song time into a pose. It remembers nothing, so pausing and seeking just work.
public struct WordMotion: Sendable {
    private let style: MotionStyle
    private let factor: Double
    private let isReduced: Bool
    private let keepsPixelGrid: Bool

    public init(style: MotionStyle, strength: MotionStrength, isReduced: Bool, keepsPixelGrid: Bool) {
        self.style = style
        self.factor = strength.factor
        self.isReduced = isReduced
        self.keepsPixelGrid = keepsPixelGrid
    }

    /// `beat` is how strongly a beat is felt right now, or nil when no beat can be trusted.
    public func pose(word: Int, enter: Double, leave: Double, time: TimeInterval, beat: Double?) -> WordPose {
        var pose = WordPose()
        if isReduced {
            pose.opacity = enter * (1 - leave)
            return pose
        }
        switch style {
        case .dance: dance(&pose, word, enter, leave, time, beat)
        case .jazz: jazz(&pose, word, enter, leave, time)
        case .rock: rock(&pose, word, enter, leave)
        case .folk:
            pose.reveal = enter
            pose.opacity = 1 - leave
        }

        pose.y *= factor
        if keepsPixelGrid {
            (pose.x, pose.scale, pose.rotation) = (0, 1, 0)
        } else {
            pose.x *= factor
            pose.rotation *= factor
            pose.scale = max(1 + (pose.scale - 1) * factor, 0.1)
        }
        return pose
    }

    /// The whole line swaying, in degrees.
    public func lineRotation(at time: TimeInterval) -> Double {
        guard style == .rock, !isReduced, !keepsPixelGrid else { return 0 }
        return 0.7 * factor * wave(time, period: 3)
    }

    // MARK: Styles

    private func dance(_ pose: inout WordPose, _ word: Int, _ enter: Double, _ leave: Double, _ time: TimeInterval, _ beat: Double?) {
        // Pops up past its place, then settles.
        if enter < 0.5 {
            let rise = easeOut(enter * 2)
            pose.opacity = rise
            pose.y = mix(0.6, -0.16, rise)
            pose.scale = mix(0.3, 1.2, rise)
        } else {
            let settle = easeOut(enter * 2 - 1)
            pose.y = mix(-0.16, 0, settle)
            pose.scale = mix(1.2, 1, settle)
        }
        if let beat {
            pose.y += (word.isMultiple(of: 2) ? -0.2 : -0.08) * beat * enter
            pose.scale += 0.05 * beat * enter
        } else {
            pose.y += 0.05 * wave(time, period: 2.4, phase: Double(word) * 0.15) * enter
        }
        let going = leave * leave
        pose.y -= 0.7 * going
        pose.scale -= 0.3 * going
        pose.opacity *= 1 - leave
    }

    private func jazz(_ pose: inout WordPose, _ word: Int, _ enter: Double, _ leave: Double, _ time: TimeInterval) {
        let arrived = easeOut(enter), tilt = random(word, 0, -2.5, 2.5)
        pose.opacity = arrived
        pose.blur = mix(0.19, 0, arrived)
        pose.x = mix(-0.35, 0, arrived)
        pose.y = mix(0.55, 0, arrived)
        pose.rotation = mix(tilt * 3, 0, arrived)

        let float = wave(time, period: random(word, 1, 4, 7), phase: random(word, 2, 0, 1))
        pose.y -= random(word, 3, 0.03, 0.09) * (0.5 + 0.5 * float) * enter
        pose.rotation += tilt * float * enter

        // Drifts apart like smoke.
        let going = leave * leave * (3 - 2 * leave)
        pose.opacity *= 1 - going
        pose.blur += 0.24 * going
        pose.x += random(word, 4, 0.2, 0.9) * going
        pose.y -= random(word, 5, 0.8, 1.6) * going
        pose.rotation += random(word, 6, -14, 14) * going
        pose.scale += 0.25 * going
    }

    private func rock(_ pose: inout WordPose, _ word: Int, _ enter: Double, _ leave: Double) {
        // Drops in and springs back a little, like a plucked string.
        let tilt = random(word, 0, -1.4, 1.4)
        if enter < 0.55 {
            let fall = easeOut(enter / 0.55)
            pose.opacity = fall
            pose.y = mix(-0.42, 0.07, fall)
            pose.rotation = mix(tilt * 4, -tilt, fall)
        } else {
            let settle = easeOut((enter - 0.55) / 0.45)
            pose.y = mix(0.07, 0, settle)
            pose.rotation = mix(-tilt, tilt, settle)
        }
        pose.misprint = mix(0.16, 0.045, easeOut(enter))
        pose.y += 0.35 * leave * leave
        pose.opacity *= 1 - leave
    }

    // MARK: Curves

    private func mix(_ from: Double, _ to: Double, _ amount: Double) -> Double {
        from * (1 - amount) + to * amount
    }

    private func easeOut(_ progress: Double) -> Double {
        1 - (1 - progress) * (1 - progress)
    }

    private func wave(_ time: TimeInterval, period: Double, phase: Double = 0) -> Double {
        sin(2 * .pi * (time / period + phase))
    }

    /// Looks random from word to word, but is always the same for the same word.
    private func random(_ word: Int, _ salt: Int, _ low: Double, _ high: Double) -> Double {
        let noise = sin(Double(word) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return mix(low, high, noise - noise.rounded(.down))
    }
}
