import Foundation
import Testing
@testable import LyricCore

@Suite struct WordMotionTests {
    func motion(_ style: MotionStyle, _ strength: MotionStrength = .medium, reduced: Bool = false, grid: Bool = false) -> WordMotion {
        WordMotion(style: style, strength: strength, isReduced: reduced, keepsPixelGrid: grid)
    }

    @Test(arguments: MotionStyle.allCases) func startsInvisibleAndEndsGone(style: MotionStyle) {
        let hidden = motion(style).pose(word: 2, enter: 0, leave: 0, time: 7, beat: nil)
        #expect(hidden.opacity == 0 || hidden.reveal == 0)
        let gone = motion(style).pose(word: 2, enter: 1, leave: 1, time: 7, beat: nil)
        #expect(gone.opacity == 0)
        let shown = motion(style).pose(word: 2, enter: 1, leave: 0, time: 7, beat: nil)
        #expect(shown.opacity == 1 && shown.reveal == 1 && shown.blur == 0)
    }

    @Test func folkIsStillOnceWritten() {
        for time in [0.0, 1.3, 77] {
            #expect(motion(.folk).pose(word: 3, enter: 1, leave: 0, time: time, beat: nil) == WordPose())
        }
    }

    @Test func strengthScalesMovementOnly() {
        let poses = MotionStrength.allCases.map { motion(.rock, $0).pose(word: 0, enter: 1, leave: 1, time: 0, beat: nil) }
        #expect(poses.map(\.opacity) == [0, 0, 0])
        #expect(zip(poses, [0.175, 0.35, 0.525]).allSatisfy { abs($0.y - $1) < 0.001 })
    }

    @Test func wordsDoNotBounceTogetherWithoutABeat() {
        let times = stride(from: 0.0, to: 5, by: 0.1)
        let heights = times.map { time in
            (0..<4).map { motion(.dance).pose(word: $0, enter: 1, leave: 0, time: time, beat: nil).y }
        }
        #expect(heights.joined().allSatisfy { abs($0) <= 0.05 })
        #expect(heights.contains { abs($0[0] - $0[3]) > 0.02 })
    }

    @Test func danceBouncesOnTheBeat() {
        let poses = (0..<2).map { motion(.dance).pose(word: $0, enter: 1, leave: 0, time: 3, beat: 1) }
        #expect(Set(poses.map(\.y)) == [-0.2, -0.08])
        #expect(poses.allSatisfy { abs($0.scale - 1.05) < 0.001 })
        #expect(motion(.dance).pose(word: 0, enter: 1, leave: 0, time: 3, beat: 0) == WordPose())
    }

    @Test(arguments: MotionStyle.allCases) func reducedMotionOnlyFades(style: MotionStyle) {
        let motion = motion(style, .strong, reduced: true)
        for (enter, leave) in [(0.0, 0.0), (0.5, 0), (1, 0), (1, 0.5)] {
            var pose = motion.pose(word: 1, enter: enter, leave: leave, time: 9, beat: 1)
            #expect(abs(pose.opacity - enter * (1 - leave)) < 0.001)
            pose.opacity = 1
            #expect(pose == WordPose())
        }
        #expect(motion.lineRotation(at: 0.7) == 0)
    }

    @Test(arguments: MotionStyle.allCases) func pixelGridNeverScalesOrTurns(style: MotionStyle) {
        let motion = motion(style, grid: true)
        for step in 0...10 {
            for (enter, leave) in [(Double(step) / 10, 0.0), (1, Double(step) / 10)] {
                let pose = motion.pose(word: step, enter: enter, leave: leave, time: 9, beat: 1)
                #expect(pose.scale == 1 && pose.rotation == 0 && pose.x == 0)
            }
        }
        #expect(motion.lineRotation(at: 0.7) == 0)
    }

    @Test(arguments: MotionStyle.allCases) func sameMomentLooksTheSame(style: MotionStyle) {
        let poses = (0..<2).map { _ in motion(style).pose(word: 5, enter: 0.4, leave: 0.2, time: 12.3, beat: nil) }
        #expect(poses[0] == poses[1])
    }

    /// A word must not jump when it has just finished appearing.
    @Test(arguments: MotionStyle.allCases) func appearingEndsWhereRestingBegins(style: MotionStyle) {
        let almost = motion(style).pose(word: 4, enter: 0.9999, leave: 0, time: 20, beat: nil)
        let done = motion(style).pose(word: 4, enter: 1, leave: 0, time: 20, beat: nil)
        #expect(abs(almost.y - done.y) < 0.005 && abs(almost.x - done.x) < 0.005)
        #expect(abs(almost.scale - done.scale) < 0.005 && abs(almost.rotation - done.rotation) < 0.05)
    }

    @Test func onlyRockSwaysAsALine() {
        #expect(motion(.jazz).lineRotation(at: 0.75) == 0)
        let sway = stride(from: 0.0, to: 3, by: 0.05).map { motion(.rock).lineRotation(at: $0) }
        #expect(abs(sway.max()! - 0.7) < 0.01 && abs(sway.min()! + 0.7) < 0.01)
    }
}
