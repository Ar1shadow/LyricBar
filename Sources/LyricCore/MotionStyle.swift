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
