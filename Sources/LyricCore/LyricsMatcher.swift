import Foundation

public struct LRCLIBRecord: Codable, Equatable, Sendable {
    public let trackName: String
    public let artistName: String
    public let albumName: String?
    public let duration: Double
    public let instrumental: Bool
    public let syncedLyrics: String?
}

/// Picks lyrics that belong to the same recording. Showing nothing beats showing the wrong song.
public enum LyricsMatcher {
    static let durationTolerance: TimeInterval = 2

    public static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive], locale: nil)
        let simplified = folded.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? folded
        let letters = simplified.filter { $0.isLetter || $0.isNumber }
        return letters.isEmpty ? simplified.filter { !$0.isWhitespace } : letters
    }

    /// Drops "feat.", "Remastered" and "2019 Mix" suffixes only. Live, Acoustic, Remix and the like name another recording.
    public static func strippedTitle(_ title: String) -> String {
        let remaster = #"(?:\d{4}\s+)?(?:digital(?:ly)?\s+)?remaster(?:ed)?(?:\s+version)?(?:\s+\d{4})?"#
        // A new mix of the old tapes, as opposed to a "Club Mix".
        let edition = "(?:" + remaster + #"|\d{4}\s+(?:stereo\s+)?mix)"#
        let patterns = [
            #"\s*[(\[](?:feat|ft)\b[^)\]]*[)\]]"#,
            #"\s+(?:feat|ft)\b\.?\s.*$"#,
            #"\s*[(\[]"# + edition + #"[)\]]"#,
            #"\s+-\s+"# + edition + "$",
        ]
        return patterns.reduce(title) {
            $0.replacingOccurrences(of: $1, with: "", options: [.regularExpression, .caseInsensitive])
        }.trimmingCharacters(in: .whitespaces)
    }

    public static func best(in records: [LRCLIBRecord], for track: Track) -> LRCLIBRecord? {
        let album = normalize(track.album)
        func rank(_ record: LRCLIBRecord) -> (Int, Double) {
            (normalize(record.albumName ?? "") == album ? 0 : 1, abs(record.duration - track.duration))
        }
        return records
            .filter {
                !($0.syncedLyrics ?? "").isEmpty
                    && abs($0.duration - track.duration) <= durationTolerance
                    && sameTitle($0.trackName, track.title)
                    && sameArtist($0.artistName, track.artist)
            }
            .min { rank($0) < rank($1) }
    }

    private static func sameTitle(_ a: String, _ b: String) -> Bool {
        normalize(strippedTitle(a)) == normalize(strippedTitle(b))
    }

    private static func sameArtist(_ a: String, _ b: String) -> Bool {
        let left = artistNames(a), right = artistNames(b)
        return left.contains { l in
            right.contains { r in
                l == r || (min(l.count, r.count) >= 2 && (l.contains(r) || r.contains(l)))
            }
        }
    }

    private static func artistNames(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"[&,/、，]|\b(?:feat|ft)\b"#, with: "\n",
                                  options: [.regularExpression, .caseInsensitive])
            .split(separator: "\n")
            .map { normalize(String($0)) }
            .filter { !$0.isEmpty }
    }
}
