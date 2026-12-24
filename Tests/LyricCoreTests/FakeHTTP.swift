import Foundation
@testable import LyricCore

/// Answers requests from a queue and remembers what was asked.
actor FakeHTTP: HTTPFetching {
    enum Reply {
        case json(String, status: Int = 200, headers: [String: String] = [:])
        case offline
    }

    private(set) var requests: [URLRequest] = []
    private var replies: [Reply]

    init(_ replies: [Reply]) { self.replies = replies }

    func get(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        guard !replies.isEmpty, case let .json(body, status, headers) = replies.removeFirst() else {
            throw URLError(.notConnectedToInternet)
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        return (Data(body.utf8), response)
    }

    func queries() -> [[String: String]] {
        requests.map { request in
            let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        }
    }
}

enum Fixture {
    static let notFound = FakeHTTP.Reply.json(#"{"message":"Failed","name":"TrackNotFound","statusCode":404}"#, status: 404)
    static let empty = FakeHTTP.Reply.json("[]")

    static func record(title: String = "Song", synced: String? = "[00:01.00]词") -> String {
        let lyrics = synced.map { "\"\($0)\"" } ?? "null"
        return #"{"id":1,"trackName":"\#(title)","artistName":"A","albumName":"B","duration":200.0,"#
            + #""instrumental":false,"plainLyrics":"词","syncedLyrics":\#(lyrics)}"#
    }
}

func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "LyricBarTests-\(UUID().uuidString)")
}
