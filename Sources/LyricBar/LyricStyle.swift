import AppKit
import CoreText

enum LineRole {
    case current, next, expandedCurrent, expandedNext

    var isCurrent: Bool { self == .current || self == .expandedCurrent }

    var lineHeight: CGFloat {
        switch self {
        case .current: 25
        case .next: 19
        case .expandedCurrent: 32
        case .expandedNext: 22
        }
    }
}

enum LyricStyle: String, CaseIterable {
    case standard, pixel, script

    var title: String {
        switch self {
        case .standard: "默认"
        case .pixel: "像素"
        case .script: "花体"
        }
    }

    /// Scaling a pixel font by a fraction would blur its grid.
    var canShrink: Bool { self != .pixel }

    func font(_ role: LineRole, for text: String, scale: CGFloat = 1) -> NSFont {
        font(size: size(role) * scale, isBold: role.isCurrent, for: text)
    }

    func font(size: CGFloat, isBold: Bool, for text: String) -> NSFont {
        switch self {
        case .standard:
            return .systemFont(ofSize: size, weight: isBold ? .semibold : .regular)
        case .pixel:
            return PixelFonts.font(for: text, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
        case .script:
            let latin = isBold ? "SnellRoundhand-Bold" : "SnellRoundhand"
            let han = isBold ? ["STXingkaiSC-Bold", "STKaitiSC-Bold"] : ["STXingkaiSC-Light", "STKaitiSC-Regular"]
            return NSFont.cascading([latin] + han, size: size) ?? .systemFont(ofSize: size)
        }
    }

    /// The pixel font draws curly apostrophes as wide as a Chinese character, which splits words like "s’éveille".
    func displayed(_ text: String) -> String {
        self == .pixel ? text.replacing(/[‘’]/, with: "'") : text
    }

    func width(of text: String, role: LineRole) -> CGFloat {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: displayed(text), attributes: [.font: font(role, for: text)]))
        return ceil(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    /// Pixel sizes are multiples of 6 so that each font pixel covers whole screen pixels at 2x.
    private func size(_ role: LineRole) -> CGFloat {
        switch (self, role) {
        case (.standard, .current): 15
        case (.standard, .next): 12
        case (.standard, .expandedCurrent): 19
        case (.standard, .expandedNext): 13
        case (.pixel, .current): 18
        case (.pixel, .next), (.pixel, .expandedNext): 12
        case (.pixel, .expandedCurrent): 24
        case (.script, .current): 20
        case (.script, .next): 15
        case (.script, .expandedCurrent): 26
        case (.script, .expandedNext): 17
        }
    }
}

extension NSFont {
    /// The first installed font of `names`, falling back to the others for glyphs it lacks.
    static func cascading(_ names: [String], size: CGFloat) -> NSFont? {
        let descriptors = names.compactMap { NSFont(name: $0, size: size)?.fontDescriptor }
        guard let first = descriptors.first else { return nil }
        return NSFont(descriptor: first.addingAttributes([.cascadeList: Array(descriptors.dropFirst())]), size: size)
    }
}

/// Fusion Pixel draws some characters differently per language, so each language has its own file.
private enum PixelFonts {
    private static let names: [String: String] = {
        let folder = Bundle.main.resourceURL?.appending(path: "Fonts")
        let files = folder.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
        var names: [String: String] = [:]
        for file in files where file.pathExtension == "otf" {
            CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
            let descriptors = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor]
            guard let name = descriptors?.first.flatMap({ CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String }),
                  let language = ["zh_hans", "zh_hant", "ja"].first(where: { file.lastPathComponent.contains($0) }) else { continue }
            names[language] = name
        }
        return names
    }()

    static func font(for text: String, size: CGFloat) -> NSFont? {
        let isJapanese = text.unicodeScalars.contains { (0x3041...0x30FF).contains($0.value) }
        let order = isJapanese ? ["ja", "zh_hans", "zh_hant"] : ["zh_hans", "zh_hant", "ja"]
        return .cascading(order.compactMap { names[$0] }, size: size)
    }
}
