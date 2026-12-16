import Foundation
import Testing
@testable import DzzCore

@Suite struct TextDecoderTests {
    static let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))

    @Test func decodesUTF8WithBOM() {
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append("佛".data(using: .utf8)!)
        #expect(TextDecoder.decode(data) == DecodedText(text: "佛", encodingName: "utf-8"))
    }

    @Test func decodesGB18030() {
        let text = "阿含经。如是我闻，一时佛在舍卫国。"
        let data = text.data(using: Self.gb18030)!
        #expect(TextDecoder.decode(data) == DecodedText(text: text, encodingName: "gb18030"))
    }

    @Test func decodesBig5() {
        let text = "佛說四十二章經。如是我聞，一時佛在舍衛國。"
        let data = text.data(using: TextDecoder.big5)!
        #expect(TextDecoder.decode(data) == DecodedText(text: text, encodingName: "big5"))
    }

    @Test func decodeNormalisesCRLF() {
        let data = "a\r\nb\rc".data(using: .utf8)!
        #expect(TextDecoder.decode(data)?.text == "a\nb\nc")
    }

    @Test func rejectsUndecodableBytes() {
        #expect(TextDecoder.decode(Data([0x80, 0x80, 0xFF, 0xFF])) == nil)
    }

    // MARK: Slightly damaged files

    static let simplified = String(repeating: "如是我闻，一时佛在舍卫国祇树给孤独园。\n", count: 100)
    static let traditional = String(repeating: "佛說四十二章經。如是我聞，一時佛在舍衛國。\n", count: 100)

    /// `text` in `encoding`, with a byte no encoding accepts between its two copies.
    private func damaged(_ text: String, _ encoding: String.Encoding) -> Data {
        let half = text.data(using: encoding)!
        return half + Data([0xFF]) + half
    }

    @Test(arguments: [
        (simplified, gb18030, "gb18030"), (traditional, gb18030, "gb18030"),
        (traditional, TextDecoder.big5, "big5"), (simplified, .utf8, "utf-8"),
    ])
    func marksOneBadByte(text: String, encoding: String.Encoding, name: String) {
        let expected = DecodedText(text: text + "\u{FFFD}" + text, encodingName: name)
        #expect(TextDecoder.decode(damaged(text, encoding)) == expected)
    }

    @Test(arguments: [
        (simplified, gb18030, "gb18030"), (traditional, TextDecoder.big5, "big5"), (simplified, .utf8, "utf-8"),
    ])
    func keepsFileCutOffMidCharacter(text: String, encoding: String.Encoding, name: String) {
        let data = text.data(using: encoding)! + "佛".data(using: encoding)!.dropLast()
        #expect(TextDecoder.decode(data) == DecodedText(text: text + "\u{FFFD}", encodingName: name))
    }

    @Test func marksBadByteWithoutLineBreaks() {
        let text = Self.simplified.replacingOccurrences(of: "\n", with: "")
        let expected = DecodedText(text: text + "\u{FFFD}" + text, encodingName: "gb18030")
        #expect(TextDecoder.decode(damaged(text, Self.gb18030)) == expected)
    }

    @Test func rejectsHeavilyDamagedText() {
        let line = "如是我闻，一时佛在舍卫国。".data(using: Self.gb18030)! + Data([0xFF, 0x0A])
        #expect(TextDecoder.decode(Data((0..<200).flatMap { _ in line })) == nil)
    }

    @Test func rejectsBinaryData() {
        var state: UInt64 = 42
        let bytes = (0..<100_000).map { _ -> UInt8 in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return UInt8(truncatingIfNeeded: state >> 56)
        }
        #expect(TextDecoder.decode(Data(bytes)) == nil)
    }

    // MARK: Detection from a sample

    @Test func findsChineseAfterLongASCIIOpening() {
        let text = String(repeating: "http://example.com/\n", count: 10_000) + "a第一章 如是我闻，一时佛在舍卫国。"
        #expect(TextDecoder.decode(text.data(using: Self.gb18030)!) == DecodedText(text: text, encodingName: "gb18030"))
    }

    @Test(arguments: [(simplified, gb18030, "gb18030"), (traditional, TextDecoder.big5, "big5")])
    func decodesBigFileQuickly(text: String, encoding: String.Encoding, name: String) {
        let big = String(repeating: text, count: 1000)   // about 4 MB
        let data = big.data(using: encoding)!
        var result: DecodedText?
        let elapsed = ContinuousClock().measure { result = TextDecoder.decode(data) }
        #expect(result == DecodedText(text: big, encodingName: name))
        #expect(elapsed < .seconds(2))
    }
}

@Suite struct ProgressMapperTests {
    let chapters = [
        ChapterRange(title: "一", startOffset: 0, endOffset: 100, sections: []),
        ChapterRange(title: "二", startOffset: 100, endOffset: 300, sections: []),
        ChapterRange(title: "三", startOffset: 300, endOffset: 400, sections: []),
    ]

    @Test func fractionRoundTrips() {
        #expect(ProgressMapper.fraction(chapterIndex: 1, offsetInChapter: 50, chapters: chapters) == 0.375)
        let located = ProgressMapper.locate(fraction: 0.375, chapters: chapters)
        #expect(located.chapterIndex == 1 && located.offsetInChapter == 50)
    }

    @Test func fractionOneLandsInLastChapter() {
        let located = ProgressMapper.locate(fraction: 1.0, chapters: chapters)
        #expect(located.chapterIndex == 2 && located.offsetInChapter == 100)
    }

    @Test func locateClampsOutOfRange() {
        let high = ProgressMapper.locate(fraction: 1.7, chapters: chapters)
        #expect(high.chapterIndex == 2 && high.offsetInChapter == 100)
        let low = ProgressMapper.locate(fraction: -1, chapters: chapters)
        #expect(low.chapterIndex == 0 && low.offsetInChapter == 0)
    }

    @Test func emptyBookIsComplete() {
        let empty = [ChapterRange(title: "空", startOffset: 0, endOffset: 0, sections: [])]
        #expect(ProgressMapper.fraction(chapterIndex: 0, offsetInChapter: 0, chapters: empty) == 1)
    }
}
