import Foundation
import Testing
@testable import DzzCore

@Suite struct SpeechTextTests {
    /// Every sentence of `text`, in order.
    private func sentences(_ text: String, end: Int? = nil) -> [String] {
        let ns = text as NSString
        var result: [String] = []
        var position = 0
        while let range = SpeechText.sentence(in: ns, from: position, end: end ?? ns.length) {
            result.append(ns.substring(with: range))
            position = NSMaxRange(range)
        }
        return result
    }

    @Test func splitsAtSentenceEndsAndLineBreaks() {
        #expect(sentences("佛说心经\n　　如是我闻。一时佛在舍卫国！善哉？是也；然")
            == ["佛说心经", "如是我闻。", "一时佛在舍卫国！", "善哉？", "是也；", "然"])
    }

    @Test func keepsClosingQuotesWithTheirSentence() {
        #expect(sentences("佛言：「善哉！」阿难曰：“唯然……”退坐。") == ["佛言：「善哉！」", "阿难曰：“唯然……”", "退坐。"])
    }

    @Test func skipsWhatCannotBeSpoken() {
        #expect(sentences("＊＊＊\n——\n\n　　。\n正文。") == ["正文。"])
        #expect(sentences("……\n　") == [])
    }

    @Test func stopsAtEnd() {
        #expect(sentences("正文。全书完", end: 3) == ["正文。"])
    }

    @Test func breaksLongRunsAtACommaWithoutLosingText() {
        let text = String(repeating: "一二三四五六七八九，", count: 60)
        let parts = sentences(text)
        #expect(parts.joined() == text)
        #expect(parts.allSatisfy { $0.utf16.count <= SpeechText.maxLength && $0.hasSuffix("，") })
    }

    @Test func breaksUnpunctuatedRunsBetweenWholeCharacters() {
        let text = "一" + String(repeating: "𤙖", count: 400)
        let parts = sentences(text)
        #expect(parts.joined() == text)
        #expect(parts.allSatisfy { $0.utf16.count <= SpeechText.maxLength })
    }

    @Test func firstSentenceSkipsAPartlyShownOne() {
        let ns = "如是我闻。一时佛在舍卫国。\n次段。" as NSString
        func first(_ offset: Int) -> String? {
            SpeechText.firstSentence(in: ns, atOrAfter: offset, end: ns.length).map { ns.substring(with: $0) }
        }
        #expect(first(0) == "如是我闻。")
        #expect(first(2) == "一时佛在舍卫国。")
        #expect(first(5) == "一时佛在舍卫国。")
        #expect(first(7) == "次段。")
        #expect(first(ns.length) == nil)
    }

    @Test func respellsBuddhistTermsInEitherScript() {
        #expect(SpeechText.spoken("南無般若波羅蜜") == SpeechText.spoken("南无般若波罗蜜"))
        #expect(SpeechText.spoken("摩诃般若") == "摩诃波惹")
        #expect(SpeechText.spoken("一般若干") == "一般若干")
    }
}
