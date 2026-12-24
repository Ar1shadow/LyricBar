import Foundation
import Observation

/// What the user chose for each album. Everything else follows the genre of the song.
@MainActor @Observable public final class AlbumLookStore {
    private struct Choices: Codable {
        var motion: MotionStyle?
        var strength: MotionStrength?
        var font: StageFont?
    }

    private static let defaultsKey = "albumLooks"

    @ObservationIgnored private let defaults: UserDefaults
    private var albums: [String: Choices]
    /// Songs without an album have nothing to be remembered by, so their choices last until the app quits.
    private var songs: [String: Choices] = [:]

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        albums = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([String: Choices].self, from: $0) } ?? [:]
    }

    public func look(for track: Track?) -> StageLook {
        let choices = track.flatMap { Self.albumKey($0).map { albums[$0] } ?? songs[$0.key] }
        return StageLook(motion: choices?.motion ?? MotionStyle(genre: track?.genre ?? ""),
                         strength: choices?.strength ?? .medium, font: choices?.font ?? .followStyle)
    }

    public func setMotion(_ motion: MotionStyle, for track: Track) {
        change(track) { $0.motion = motion }
    }

    public func setStrength(_ strength: MotionStrength, for track: Track) {
        change(track) { $0.strength = strength }
    }

    public func setFont(_ font: StageFont, for track: Track) {
        change(track) { $0.font = font }
    }

    private func change(_ track: Track, _ edit: (inout Choices) -> Void) {
        guard let key = Self.albumKey(track) else {
            edit(&songs[track.key, default: Choices()])
            return
        }
        edit(&albums[key, default: Choices()])
        if let data = try? JSONEncoder().encode(albums) { defaults.set(data, forKey: Self.defaultsKey) }
    }

    private static func albumKey(_ track: Track) -> String? {
        guard !track.album.isEmpty else { return nil }
        let artist = track.albumArtist.isEmpty ? track.artist : track.albumArtist
        return [artist, track.album].map(LyricsMatcher.normalize).joined(separator: "|")
    }
}
