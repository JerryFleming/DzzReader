import Foundation

public struct DecodedText: Equatable, Sendable {
    public let text: String
    public let encodingName: String   // "utf-8", "utf-16", "gb18030", "big5"

    public init(text: String, encodingName: String) {
        self.text = text
        self.encodingName = encodingName
    }
}

public enum TextDecoder {
    public static let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
    public static let big5 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.big5.rawValue)))

    /// UTF-8 (BOM stripped) → UTF-16 with BOM → Foundation detection suggesting GB18030 then Big5.
    /// A few invalid bytes become "\u{FFFD}" instead of failing the file (see `isSlight`).
    /// The encoding is judged from the first part of the file only; the whole file is then converted once.
    /// Line endings are normalised to "\n". Returns nil when nothing plausible decodes.
    public static func decode(_ data: Data) -> DecodedText? {
        let sample = sample(of: data)
        guard let (text, name) = decodeUTF8(data, sample: sample) ?? decodeUTF16(data) ?? detect(data, sample: sample)
        else { return nil }
        return DecodedText(text: normaliseLineEndings(text), encodingName: name)
    }

    private static func decodeUTF8(_ data: Data, sample: Data) -> (String, String)? {
        guard isSlight(damageIn: String(decoding: sample, as: UTF8.self)) else { return nil }
        let bytes = data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data
        if let s = String(data: bytes, encoding: .utf8) { return (s, "utf-8") }
        let s = String(decoding: bytes, as: UTF8.self)
        return isSlight(damageIn: s) ? (s, "utf-8") : nil
    }

    private static func decodeUTF16(_ data: Data) -> (String, String)? {
        let hasBOM = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        guard hasBOM, let s = String(data: data, encoding: .utf16) else { return nil }
        return (s, "utf-16")
    }

    /// Runs Foundation's detection on the sample, because it takes seconds on a whole novel.
    private static func detect(_ data: Data, sample: Data) -> (String, String)? {
        let encoding = detectEncoding(sample)
        switch encoding {
        case gb18030, big5:
            let name = encoding == gb18030 ? "gb18030" : "big5"
            if let s = String(data: data, encoding: encoding) { return (s, name) }
            return decodeDamaged(data, as: encoding).map { ($0, name) }
        default:
            // Something else matched (e.g. Latin-1 for garbage); accept only if it is plausibly CJK text.
            guard let s = String(data: data, encoding: encoding),
                  s.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) else { return nil }
            return (s, String(describing: encoding))
        }
    }

    /// Up to 64 KB holding the first non-ASCII text. It starts on a character boundary: the first
    /// non-ASCII byte always begins a character in GB18030 and Big5.
    private static func sample(of data: Data) -> Data {
        let size = 65_536
        guard data.count > size, let firstHigh = data.firstIndex(where: { $0 >= 0x80 }) else { return data }
        let start = firstHigh - data.startIndex < size / 2 ? data.startIndex : firstHigh
        let part = data[start...].prefix(size)
        // End at a line break when there is one, so the sample doesn't stop mid-character.
        guard let lineEnd = part.lastIndex(of: 0x0A), lineEnd > firstHigh else { return part }
        return part[...lineEnd]
    }

    private static func detectEncoding(_ sample: Data) -> String.Encoding {
        let suggested = [gb18030.rawValue, big5.rawValue]
        let strict = NSString.stringEncoding(for: sample, encodingOptions: [
            .suggestedEncodingsKey: suggested, .allowLossyKey: false,
        ], convertedString: nil, usedLossyConversion: nil)
        if strict != 0 { return String.Encoding(rawValue: strict) }
        // The sample has a bad byte, or ends mid-character: take whichever of the two fits best.
        return String.Encoding(rawValue: NSString.stringEncoding(for: sample, encodingOptions: [
            .suggestedEncodingsKey: suggested, .useOnlySuggestedEncodingsKey: true, .allowLossyKey: true,
        ], convertedString: nil, usedLossyConversion: nil))
    }

    /// Converts line by line, going character by character only through lines that don't convert whole.
    /// Line breaks are safe places to split: their bytes never occur inside a GB18030 or Big5 character.
    private static func decodeDamaged(_ data: Data, as encoding: String.Encoding) -> String? {
        let bytes = [UInt8](data)
        var text = ""
        var badCount = 0
        var start = 0
        while start < bytes.count {
            let end = bytes[start...].firstIndex { $0 == 0x0A || $0 == 0x0D }.map { $0 + 1 } ?? bytes.count
            if let line = String(bytes: bytes[start..<end], encoding: encoding) {
                text += line
            } else {
                var i = start
                while i < end {
                    let length = characterLength(bytes[i..<end], in: encoding)
                    if let length, let character = String(bytes: bytes[i..<i + length], encoding: encoding) {
                        text += character
                    } else {
                        text += "\u{FFFD}"
                        badCount += 1
                        if badCount > bytes.count / 1000 + 1 { return nil }   // hopeless; stop early
                    }
                    i += length ?? 1
                }
            }
            start = end
        }
        return isSlight(damageIn: text) ? text : nil
    }

    /// Byte length of the GB18030 or Big5 character that `bytes` starts with, nil if it isn't a valid form.
    private static func characterLength(_ bytes: ArraySlice<UInt8>, in encoding: String.Encoding) -> Int? {
        let b = Array(bytes.prefix(4))
        if b[0] <= 0x80 { return 1 }
        guard b[0] != 0xFF, b.count >= 2 else { return nil }
        if encoding == gb18030, (0x30...0x39).contains(b[1]) {
            return b.count == 4 && (0x81...0xFE).contains(b[2]) && (0x30...0x39).contains(b[3]) ? 4 : nil
        }
        return (0x40...0xFE).contains(b[1]) && b[1] != 0x7F ? 2 : nil
    }

    /// Whether at most 0.1% of the non-ASCII characters are bad. ASCII is left out because it reads the same in
    /// every encoding, so it says nothing about the choice. One bad character is fine even in a short text.
    private static func isSlight(damageIn text: String) -> Bool {
        var bad = 0, good = 0
        for scalar in text.unicodeScalars where !scalar.isASCII {
            if scalar == "\u{FFFD}" { bad += 1 } else { good += 1 }
        }
        return bad * 1000 <= good || (bad == 1 && good >= 20)
    }

    private static func normaliseLineEndings(_ s: String) -> String {
        guard s.contains("\r") else { return s }
        return s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}
