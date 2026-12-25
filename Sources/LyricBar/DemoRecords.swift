import Foundation
import LyricCore

/// Invented albums in the format of the iTunes Search API, with lyrics. Used by `--demo` and never touches the network.
struct DemoRecords: HTTPFetching, LyricsProviding {
    private struct Record {
        let id: Int, title: String, artist: String, year: Int, genre: String, cover: StageSamples.Cover
        /// Seconds of each song.
        let songs: [(title: String, length: Int)]
    }

    private static let all = [
        Record(id: 1, title: "Marmalade Afternoon", artist: "The Paper Lanterns", year: 1968, genre: "Rock", cover: .rock,
               songs: [("Marmalade Afternoon", 24), ("Window Seat", 20), ("Kites for Sale", 26), ("Postcard Home", 18)]),
        Record(id: 2, title: "河岸的风", artist: "示例歌手", year: 2003, genre: "Mandopop", cover: .folk,
               songs: [("河岸的风", 24), ("没有歌词的歌", 18), ("夏天的海", 22)]),
        Record(id: 3, title: "Midnight, Slowly", artist: "Example Trio", year: 1959, genre: "Jazz", cover: .jazz,
               songs: [("Midnight, Slowly", 30), ("Blue Umbrella", 24)]),
        // The albums of the songs in `DemoPlayer`. One is missing, to show what happens then.
        Record(id: 4, title: "示例", artist: "示例歌手", year: 2020, genre: "Pop", cover: .folk, songs: [("河岸的风", 42), ("没有歌词的歌", 8), ("灯火", 180)]),
        Record(id: 5, title: "Example", artist: "Example Singer", year: 1994, genre: "Rock", cover: .rock, songs: [("Little Longer", 18), ("Paper Boats", 205)]),
    ]

    @MainActor static func defaults() -> UserDefaults {
        let name = "local.lyricbar.demo"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)!
    }

    func get(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await Task.sleep(for: .milliseconds(300))
        let url = request.url!
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String { items.first { $0.name == name }?.value ?? "" }
        let data: Data
        switch url.lastPathComponent {
        case "search":
            let words = value("term").lowercased().split(separator: " ")
            let found = Self.all.filter { record in words.allSatisfy { "\(record.title) \(record.artist)".lowercased().contains($0) } }
            data = try answer(found.map(description))
        case "lookup":
            let record = Self.all.first { String($0.id) == value("id") }
            data = try answer((record?.songs ?? []).enumerated().map { index, song in
                ["wrapperType": "track", "kind": "song", "trackName": song.title, "artistName": record!.artist,
                 "discNumber": 1, "trackNumber": index + 1, "trackTimeMillis": song.length * 1000]
            })
        default:
            let record = Self.all.first { url.pathComponents.contains(String($0.id)) }
            data = await MainActor.run { record.map { StageSamples.cover($0.cover) } } ?? Data()
        }
        return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    func lyrics(for track: Track, now: Date) async -> LyricsResult {
        try? await Task.sleep(for: .milliseconds(200))
        guard track.title != "没有歌词的歌" else { return .notFound }
        let lines = track.album == "河岸的风"
            ? ["夜里的风 慢慢吹过河岸", "我把没说完的话 放进口袋", "等灯一盏一盏 都亮起来", "谁还记得 那年夏天的海"]
            : ["Hold the light a little longer", "And hum along until the morning", "Paper boats along the river", "Every window has a song"]
        return .found(lines.enumerated().map { LyricLine(time: 3 + Double($0.offset) * 4, text: $0.element) })
    }

    private func description(_ record: Record) -> [String: Any] {
        ["wrapperType": "collection", "collectionId": record.id, "collectionName": record.title, "artistName": record.artist,
         "trackCount": record.songs.count, "releaseDate": "\(record.year)-01-01T00:00:00Z", "primaryGenreName": record.genre,
         "artworkUrl100": "https://example.test/\(record.id)/100x100bb.jpg"]
    }

    private func answer(_ results: [[String: Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["resultCount": results.count, "results": results])
    }
}
