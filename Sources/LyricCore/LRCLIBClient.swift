import Foundation

public protocol HTTPFetching: Sendable {
    func get(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionHTTP: HTTPFetching {
    private let session: URLSession

    public init() {
        session = URLSession(configuration: .ephemeral)
    }

    public func get(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, response)
    }
}

public struct LRCLIBClient: Sendable {
    static let maximumWait: TimeInterval = 60

    private let http: any HTTPFetching
    private let sleep: @Sendable (TimeInterval) async throws -> Void

    public init(
        http: any HTTPFetching,
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) {
        self.http = http
        self.sleep = sleep
    }

    /// Exact lookup. Returns nil when the library does not know the track.
    public func get(_ track: Track) async throws -> LRCLIBRecord? {
        let data = try await fetch("get", [
            "track_name": track.title,
            "artist_name": track.artist,
            "album_name": track.album,
            "duration": String(Int(track.duration.rounded())),
        ])
        return try data.map { try JSONDecoder().decode(LRCLIBRecord.self, from: $0) }
    }

    public func search(title: String, artist: String) async throws -> [LRCLIBRecord] {
        let data = try await fetch("search", ["track_name": title, "artist_name": artist])
        return try data.map { try JSONDecoder().decode([LRCLIBRecord].self, from: $0) } ?? []
    }

    private func fetch(_ path: String, _ query: [String: String]) async throws -> Data? {
        var components = URLComponents(string: "https://lrclib.net/api/\(path)")!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" alone, and servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: components.url!, timeoutInterval: 10)
        request.setValue("LyricBar/1.0", forHTTPHeaderField: "User-Agent")

        var (data, response) = try await http.get(request)
        if response.statusCode == 429 {
            let wait = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 5
            try await sleep(min(max(wait, 0), Self.maximumWait))
            (data, response) = try await http.get(request)
        }
        switch response.statusCode {
        case 200: return data
        // 400 rejects the track itself, for example one longer than an hour, so asking again cannot help.
        case 400, 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }
}
