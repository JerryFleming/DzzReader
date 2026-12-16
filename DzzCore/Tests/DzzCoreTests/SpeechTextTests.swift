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

    @Test(arguments: [
        ("实相无相", "实象无象"), ("若见诸相非相", "若见诸象非象"), ("三十二相。", "三十二象。"),   // xiàng
        ("楞伽", "楞茄"), ("補特伽羅", "补特茄罗"), ("僧伽", "僧茄"), ("摩睺罗伽", "摩侯罗茄"),        // qié
        ("阿兰若", "阿兰惹"), ("调伏其心", "条伏其心"), ("调御丈夫", "条御丈夫"), ("乐说辩才", "要说辩才"),
        ("十方佛刹", "十方佛岔"), ("无著", "无浊"), ("貪著", "贪浊"), ("供養", "共养"), ("应供", "应共"),
        ("舍利弗", "社利弗"), ("舍卫国", "社卫国"), ("精舍", "精社"), ("俱舍", "具社"),
        ("阿僧祇", "阿僧其"), ("祇树", "其树"), ("而为说法", "而未说法"),
    ]) func respellsMisreadTerms(term: String, spelling: String) {
        #expect(SpeechText.spoken(term) == spelling)
    }

    @Test(arguments: ["相应", "相续", "互相", "不相离", "更相", "瑜伽", "刹那", "舍利养", "取舍", "著述", "兰花"])
    func leavesOtherReadingsAlone(word: String) {
        #expect(SpeechText.spoken(word) == word)
    }

    @Test func gapBetweenHalfVersesIsSpokenAsAComma() {
        #expect(SpeechText.spoken("了达诸威仪　　如修短无实") == "了达诸威仪，如修短无实")
        #expect(SpeechText.spoken("佛言。　善哉") == "佛言。　善哉")
    }

    /// The pauses between the sentences of `text`.
    private func pauses(_ text: String) -> [Double] {
        let ns = text as NSString
        var result: [Double] = []
        var previous: NSRange?
        while let range = SpeechText.sentence(in: ns, from: previous.map(NSMaxRange) ?? 0, end: ns.length) {
            if let previous { result.append(SpeechText.pause(in: ns, after: previous, before: range)) }
            previous = range
        }
        return result
    }

    @Test func pausesLongerAfterAParagraphThanASentence() {
        #expect(pauses("如是我闻。一时佛在。\n　　尔时") == [SpeechText.sentencePause, SpeechText.paragraphPause])
    }

    @Test func pausesBrieflyBetweenVerseLinesAndLongerAfterTheStanza() {
        #expect(pauses("比丘常寂定　　除欲离生死\n住最后边身，\r\n能破于魔军\n\n佛说")
            == [SpeechText.versePause, SpeechText.versePause, SpeechText.paragraphPause])
    }

    @Test func doesNotPauseWithinASentence() {
        #expect(pauses("善哉；是也") == [0])
        #expect(pauses(String(repeating: "一二三四五六七八九，", count: 20)) == [0])
    }
}
