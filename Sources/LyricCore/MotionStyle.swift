import Foundation


/// How full-screen lyrics move, chosen by the kind of music.
public enum MotionStyle: String, CaseIterable, Codable, Sendable {
    case dance, jazz, rock, folk
}

/// How far words move. It does not change how fast.
public enum MotionStrength: String, CaseIterable, Codable, Sendable {
    case light, medium, strong

    public var factor: Double {
        switch self {
        case .light: 0.5
        case .medium: 1
        case .strong: 1.5
        }
    }
}

extension MotionStyle {
    /// Parts of genre names in English, Chinese and French, without accents. The first style that matches wins.
    private static let genres: [(MotionStyle, [String])] = [
        (.rock, ["rock", "alternati", "metal", "punk", "摇滚", "另类", "金属", "朋克"]),
        (.jazz, ["jazz", "blues", "r&b", "soul", "爵士", "蓝调", "布鲁斯", "灵魂"]),
        (.dance, ["dance", "danse", "electroni", "hip-hop", "hip hop", "rap", "disco", "k-pop",
                  "舞曲", "电子", "嘻哈", "说唱", "迪斯科", "韩国流行"]),
    ]

    /// Chooses the calmest style for anything unknown, because that is wrong least often.
    public init(genre: String) {
        let folded = genre.folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive], locale: nil)
        let name = folded.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? folded
        self = Self.genres.first { $0.1.contains(where: name.contains) }?.0 ?? .folk
    }
}
