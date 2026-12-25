import Foundation

public struct AlbumTrack: Equatable, Codable, Sendable {
    public let title: String
    public let artist: String
    public let duration: TimeInterval
    public let disc: Int

    public init(title: String, artist: String, duration: TimeInterval, disc: Int = 1) {
        self.title = title
        self.artist = artist
        self.duration = duration
        self.disc = disc
    }
}

public struct Album: Equatable, Codable, Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let artist: String
    public let genre: String
    public let year: Int?
    public let coverURL: URL?
    public let tracks: [AlbumTrack]

    public init(id: Int, title: String, artist: String, genre: String, year: Int?, coverURL: URL?, tracks: [AlbumTrack]) {
        self.id = id
        self.title = title
        self.artist = artist
        self.genre = genre
        self.year = year
        self.coverURL = coverURL
        self.tracks = tracks
    }

    public func track(_ index: Int) -> Track {
        let track = tracks[index]
        return Track(title: track.title, artist: track.artist, album: title, duration: track.duration, albumArtist: artist, genre: genre)
    }

    /// Titles can appear twice on an album, so the length decides between them.
    public func index(of track: Track) -> Int? {
        tracks.indices.filter { LyricsMatcher.sameTitle(tracks[$0].title, track.title) }
            .min { abs(tracks[$0].duration - track.duration) < abs(tracks[$1].duration - track.duration) }
    }
}

/// An album in a list of search results, without its songs.
public struct AlbumSummary: Equatable, Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let artist: String
    public let year: Int?
    public let trackCount: Int
    public let genre: String
    public let coverURL: URL?
    /// The store that knows this album.
    public let country: String

    public init(id: Int, title: String, artist: String, year: Int?, trackCount: Int, genre: String, coverURL: URL?, country: String) {
        self.id = id
        self.title = title
        self.artist = artist
        self.year = year
        self.trackCount = trackCount
        self.genre = genre
        self.coverURL = coverURL
        self.country = country
    }
}
