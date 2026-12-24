/// Cuts a line into the pieces that appear one after another. Joined together they give the line back.
public enum WordSplitter {
    private enum Kind {
        case ideograph, word, space, opening, punctuation
    }

    /// Latin and Korean stay in words, Chinese and Japanese go character by character.
    /// Spaces and punctuation belong to the piece before them.
    public static func split(_ text: String) -> [String] {
        var pieces: [String] = []
        /// What the last piece is made of, or nil while it only holds spaces and punctuation.
        var body: Kind?
        var endsWithSpace = false

        for character in text {
            var kind = kind(of: character)
            // A quote mark after a space opens the next word, elsewhere it is an apostrophe or closes one.
            if kind == .punctuation, endsWithSpace, "'\"‘’“”".contains(character) { kind = .opening }

            let joins = switch kind {
            case .space, .punctuation: true
            case .ideograph: body == nil
            case .word: body == nil || (body == .word && !endsWithSpace)
            case .opening: body == nil || (body == .word && !endsWithSpace)
            }
            if joins, !pieces.isEmpty {
                pieces[pieces.count - 1].append(character)
            } else {
                pieces.append(String(character))
                body = nil
            }
            if kind == .ideograph || kind == .word { body = kind }
            endsWithSpace = kind == .space && body != nil
        }
        return pieces
    }

    private static func kind(of character: Character) -> Kind {
        let scalar = character.unicodeScalars.first!
        if character.isWhitespace { return .space }
        if "([{<（［｛「『《〈【“‘¿¡".contains(character) { return .opening }
        if scalar.properties.isIdeographic || scalar.value == 0x3005
            || (0x3041...0x30FF).contains(scalar.value) || (0xFF66...0xFF9D).contains(scalar.value) { return .ideograph }
        if scalar.properties.isEmojiPresentation { return .word }
        return character.isPunctuation || character.isSymbol ? .punctuation : .word
    }
}
