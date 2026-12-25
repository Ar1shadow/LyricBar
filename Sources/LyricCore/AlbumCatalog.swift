import Foundation

public enum CatalogError: Error, Equatable, Sendable {
    case offline
    /// Too many questions in a short time.
    case busy
    /// Songs are missing, so everything after the gap would be shown at the wrong time.
    case incomplete
}

/// Finds albums with the iTunes Search API, which needs no account.
public struct AlbumCatalog: Sendable {
    /// Asked when the user's own region does not have an album.
    private static let otherRegions = ["TW", "US"]

    private let http: any HTTPFetching
    private let regions: [String]

    /// `region` is a two-letter code such as "FR".
    public init(http: any HTTPFetching, region: String) {
        self.http = http
        let region = region.uppercased()
        regions = [region] + Self.otherRegions.filter { $0 != region }
    }

    /// The results of the first region that has any.
    public func search(_ text: String) async throws(CatalogError) -> [AlbumSummary] {
        for region in regions {
            let found = try await search(text, in: region)
            if !found.isEmpty { return found }
        }
        return []
    }

    /// The results of all regions but the user's own. Searches are fuzzy, so a region may answer with something else.
    public func searchElsewhere(_ text: String) async throws(CatalogError) -> [AlbumSummary] {
        var found: [AlbumSummary] = []
        for region in regions.dropFirst() {
            for album in try await search(text, in: region) where !found.contains(where: { $0.id == album.id }) { found.append(album) }
        }
        return found
    }

    /// The album that a song belongs to. Among several editions, one that has the song.
    public func album(of track: Track) async throws(CatalogError) -> Album? {
        let artist = track.albumArtist.isEmpty ? track.artist : track.albumArtist
        for region in regions {
            let exact = LyricsMatcher.normalize(track.album)
            let editions = try await search("\(artist) \(track.album)", in: region)
                .filter { LyricsMatcher.sameTitle($0.title, track.album) && LyricsMatcher.sameArtist($0.artist, artist) }
            let sorted = editions.filter { LyricsMatcher.normalize($0.title) == exact } + editions.filter { LyricsMatcher.normalize($0.title) != exact }
            var first: Album?
            for edition in sorted.prefix(3) {
                guard let album = try await album(edition, allowsGaps: true) else { continue }
                if album.index(of: track) != nil { return album }
                first = first ?? album
            }
            if let first { return first }
        }
        return nil
    }

    public func album(_ summary: AlbumSummary) async throws(CatalogError) -> Album {
        guard let album = try await album(summary, allowsGaps: false) else { throw .incomplete }
        return album
    }

    /// nil without any songs. Gaps do no harm in a list that is only read; a missing length is 0 there.
    private func album(_ summary: AlbumSummary, allowsGaps: Bool) async throws(CatalogError) -> Album? {
        let items = try await fetch("lookup", ["id": String(summary.id), "country": summary.country, "entity": "song", "limit": "200"])
            .filter { $0.wrapperType == "track" }
            .sorted { ($0.discNumber ?? 1, $0.trackNumber ?? 0) < ($1.discNumber ?? 1, $1.trackNumber ?? 0) }
        // Videos are no songs, but they take a number.
        for disc in Dictionary(grouping: items, by: { $0.discNumber ?? 1 }).values {
            guard allowsGaps || disc.map({ $0.trackNumber ?? 0 }) == Array(1...disc.count) else { throw .incomplete }
        }
        var tracks: [AlbumTrack] = []
        for item in items where item.kind == "song" {
            let length = item.trackTimeMillis ?? 0
            guard let title = item.trackName, allowsGaps || length > 0 else { throw .incomplete }
            tracks.append(AlbumTrack(title: title, artist: item.artistName ?? summary.artist, duration: Double(length) / 1000, disc: item.discNumber ?? 1))
        }
        guard !tracks.isEmpty else { return nil }
        return Album(id: summary.id, title: summary.title, artist: summary.artist, genre: summary.genre, year: summary.year,
                     coverURL: summary.coverURL, tracks: tracks)
    }

    /// `url` is the address of the small cover in a search result.
    public func cover(_ url: URL, side: Int) async -> Data? {
        let address = url.absoluteString.replacingOccurrences(of: "100x100bb", with: "\(side)x\(side)bb")
        guard url.scheme == "https", let url = URL(string: address) else { return nil }
        guard let (data, response) = try? await http.get(request(url)), response.statusCode == 200 else { return nil }
        return data
    }

    // MARK: Requests

    private struct Answer: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let wrapperType: String?, kind: String?
        let collectionId: Int?, collectionName: String?, artistName: String?, releaseDate: String?
        let trackCount: Int?, primaryGenreName: String?, artworkUrl100: String?
        let trackName: String?, discNumber: Int?, trackNumber: Int?, trackTimeMillis: Int?
    }

    private func search(_ text: String, in region: String) async throws(CatalogError) -> [AlbumSummary] {
        try await fetch("search", ["term": text, "country": region, "media": "music", "entity": "album", "limit": "50"]).compactMap { item in
            guard let id = item.collectionId, let title = item.collectionName else { return nil }
            return AlbumSummary(id: id, title: title, artist: item.artistName ?? "", year: item.releaseDate.flatMap { Int($0.prefix(4)) },
                                trackCount: item.trackCount ?? 0, genre: item.primaryGenreName ?? "",
                                coverURL: item.artworkUrl100.flatMap(URL.init), country: region)
        }
    }

    private func fetch(_ path: String, _ query: [String: String]) async throws(CatalogError) -> [Item] {
        var components = URLComponents(string: "https://itunes.apple.com/\(path)")!
        // Names stay as they are, but genres are given in English.
        components.queryItems = query.merging(["lang": "en_us"]) { $1 }.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" alone, and servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")

        guard let (data, response) = try? await http.get(request(components.url!)) else { throw .offline }
        switch response.statusCode {
        case 200:
            guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw .offline }
            return answer.results
        // There is no store in this region.
        case 400, 404: return []
        case 403, 429: throw .busy
        default: throw .offline
        }
    }

    private func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("LyricBar/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }
}
