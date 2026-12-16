import Foundation

/// Cuts book text into sentences for 朗读, and respells words the Mandarin voice misreads.
/// All offsets are UTF-16 offsets into the text passed in.
public enum SpeechText {
    /// A sentence longer than this is cut, at a comma if it has one.
    public static let maxLength = 150

    private static let enders = Set("。！？；!?;…".utf16)
    private static let semicolons = Set("；;".utf16)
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

    // MARK: Pacing

    /// Seconds of silence added between sentences at the voice's normal speed; the voice itself leaves about 0.2 s.
    /// Short after a sentence, because the canon's 。 often stands where modern text has a comma.
    public static let sentencePause = 0.15
    public static let versePause = 0.25
    public static let paragraphPause = 0.6

    /// How long to wait between two consecutive sentences.
    public static func pause(in text: NSString, after previous: NSRange, before next: NSRange) -> Double {
        let last = text.character(at: NSMaxRange(previous) - 1)
        let closed = enders.contains(last) || closers.contains(last)
        let gap = NSRange(location: NSMaxRange(previous), length: max(next.location - NSMaxRange(previous), 0))
        switch text.substring(with: gap).filter(\.isNewline).count {
        case 0: return closed && !semicolons.contains(last) ? sentencePause : 0
        case 1 where !closed: return versePause   // verse lines end without a full stop
        default: return paragraphPause
        }
    }

    // MARK: Pronunciation

    /// 相 is xiàng (mark) unless it means "each other" (xiāng), which shows in the word before or after it.
    private static let mutualBefore = "不互更递迭各"
    private static let mutualAfter = "应续违似见即对离望生同待随合成传入从依承顺摄叉拄柱捻系缚去杂触连资符当称属通妨滥交转因继近知"
        + "配熏娱钩背接助隔杀害击逢遇争诤参看亲敬问识委扶劝报示信与着著次比投映照伴送救让视语告谓将返反乖类融涉替值付"
        + "邻逼恼逐牵关"

    /// Words (simplified) and a homophone spelling the voice reads properly. Found by comparing the audio iOS's
    /// voice makes for a term and for its homophones; most Buddhist terms (三藐, 揭谛, 娑婆, 兜率…) are already right.
    /// Disputed readings follow the pinyin of the 念诵集 (伽 qié, 供养 gòng, 大乘 chéng).
    static let homophones: [(pattern: String, spelling: String)] = [
        ("(?<!一)般若(?!干)", "波惹"),   // bō rě, but not 一般若…, 般若干
        ("南无", "拿摩"),                // ná mó
        ("般涅槃", "波涅槃"),            // bō
        ("般舟", "波舟"),
        ("优婆塞", "优婆色"),            // sè
        ("给孤独", "己孤独"),            // jǐ
        ("阇", "蛇"),                    // shé: 阿阇梨, 耆阇崛山, 阇维
        ("摩睺罗", "摩侯罗"),
        ("(?<!瑜)伽", "茄"),             // qié: 僧伽, 楞伽, 薄伽梵, 补特伽罗, but 瑜伽 is jiā
        ("犍陀", "钱陀"),                // qián
        ("迦叶", "加射"),                // jiā shè
        ("(?<![\(mutualBefore)])相(?![\(mutualAfter)])", "象"),   // xiàng: 实相, 诸相, 三十二相
        ("兰若", "兰惹"),                // rě
        ("调(?=[伏御])", "条"),          // tiáo
        ("乐说(?=无|辩)", "要说"),       // yào
        ("刹(?!那)", "岔"),              // chà
        ("(?<=[无贪染爱取])[著着]", "浊"),   // zhuó
        ("供(?=养)|(?<=应)供", "共"),    // gòng
        ("俱舍", "具社"),                // jù shè
        ("舍(?=利(?![养益])|卫)|(?<=精)舍", "社"),   // shè, but 舍利养 (give up gain) is shě
        ("(?<=僧)祇|祇(?=[树园洹陀])", "其"),        // qí
        ("为说(?=法|偈)", "未说"),       // wèi
        // The voice runs the two halves of a verse line together unless something stands in the gap.
        ("(?<=\\p{L})(?:\u{3000}+| {2,})(?=\\p{L})", "，"),
    ]

    /// `sentence` as it should be handed to the voice.
    public static func spoken(_ sentence: String) -> String {
        homophones.reduce(ChineseScript.simplified.convert(sentence)) { text, entry in
            text.replacingOccurrences(of: entry.pattern, with: entry.spelling, options: .regularExpression)
        }
    }
}
