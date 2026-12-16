import Foundation

/// Cuts book text into sentences for 朗读, and respells words the Mandarin voice misreads.
/// All offsets are UTF-16 offsets into the text passed in.
public enum SpeechText {
    /// A sentence longer than this is cut, at a comma if it has one.
    public static let maxLength = 150

    private static let enders = Set("。！？；!?;…".utf16)
    private static let closers = Set("」』”’）》】〉)\"".utf16)
    private static let commas = Set("，、：,:".utf16)
    private static let lineBreaks = Set("\n\r\u{2028}\u{2029}".utf16)

    /// The next sentence starting at or after `start`, within `..<end`. A line break always ends a sentence.
    /// Runs with nothing to say (ornaments, stray punctuation) are skipped. Nil when none is left.
    public static func sentence(in text: NSString, from start: Int, end: Int) -> NSRange? {
        var position = max(start, 0)
        while position < end {
            let next = cut(text, from: position, end: end)
            let range = trimmed(next, in: text)
            if text.rangeOfCharacter(from: .alphanumerics, options: [], range: range).location != NSNotFound { return range }
            position = NSMaxRange(next)
        }
        return nil
    }

    /// The first sentence that starts at or after `offset`, so one whose beginning is already off screen is skipped.
    public static func firstSentence(in text: NSString, atOrAfter offset: Int, end: Int) -> NSRange? {
        guard offset < end else { return nil }
        var position = text.lineRange(for: NSRange(location: max(offset, 0), length: 0)).location
        while let range = sentence(in: text, from: position, end: end) {
            if range.location >= offset { return range }
            position = NSMaxRange(range)
        }
        return nil
    }

    /// The raw stretch from `start` to the next sentence end (included), never empty.
    private static func cut(_ text: NSString, from start: Int, end: Int) -> NSRange {
        var i = start
        var lastComma: Int?
        while i < end {
            let unit = text.character(at: i)
            i += 1
            if lineBreaks.contains(unit) { break }
            if enders.contains(unit) {
                while i < end, enders.contains(text.character(at: i)) || closers.contains(text.character(at: i)) { i += 1 }
                break
            }
            if commas.contains(unit) { lastComma = i }
            if i - start >= maxLength, i < end {
                if let lastComma { return NSRange(location: start, length: lastComma - start) }
                if UTF16.isLeadSurrogate(unit) { i -= 1 }   // keep a surrogate pair together
                break
            }
        }
        return NSRange(location: start, length: i - start)
    }

    private static func trimmed(_ range: NSRange, in text: NSString) -> NSRange {
        func isSpace(_ index: Int) -> Bool {
            Unicode.Scalar(text.character(at: index)).map(CharacterSet.whitespacesAndNewlines.contains) ?? false
        }
        var start = range.location, end = NSMaxRange(range)
        while start < end, isSpace(start) { start += 1 }
        while end > start, isSpace(end - 1) { end -= 1 }
        return NSRange(location: start, length: end - start)
    }

    // MARK: Pronunciation

    /// Words (simplified) and a homophone spelling the voice reads properly. Found by comparing the audio iOS's
    /// voice makes for a term and for its homophones; most Buddhist terms (三藐, 揭谛, 娑婆, 兜率…) are already right.
    static let homophones: [(pattern: String, spelling: String)] = [
        ("(?<!一)般若(?!干)", "波惹"),   // bō rě, but not 一般若…, 般若干
        ("南无", "拿摩"),                // ná mó
        ("般涅槃", "波涅槃"),            // bō
        ("般舟", "波舟"),
        ("优婆塞", "优婆色"),            // sè
        ("给孤独", "己孤独"),            // jǐ
        ("阇", "蛇"),                    // shé: 阿阇梨, 耆阇崛山, 阇维
        ("僧伽", "僧茄"),                // qié
        ("薄伽梵", "薄茄梵"),
        ("摩睺罗伽", "摩侯罗茄"),
        ("犍陀", "钱陀"),                // qián
        ("迦叶", "加射"),                // jiā shè
    ]

    /// `sentence` as it should be handed to the voice.
    public static func spoken(_ sentence: String) -> String {
        homophones.reduce(ChineseScript.simplified.convert(sentence)) { text, entry in
            text.replacingOccurrences(of: entry.pattern, with: entry.spelling, options: .regularExpression)
        }
    }
}
