import Testing
@testable import DzzCore

@Suite struct TocSearchTests {
    @Test func blankQueryIsNotASearch() {
        let search = TitleSearch(["序品", "方便品"])
        #expect(search.matches("") == nil)
        #expect(search.matches("  ") == nil)
    }

    @Test func findsTitlesContainingTheQuery() {
        let search = TitleSearch(["序品第一", "方便品第二", "譬喻品第三"])
        #expect(search.matches("方便") == [1])
        #expect(search.matches(" 品 ") == [0, 1, 2])
        #expect(search.matches("观音") == [])
    }

    @Test func ignoresScriptAndCase() {
        let search = TitleSearch(["觀世音菩薩普門品", "观世音经", "Chapter One"])
        #expect(search.matches("观世音") == [0, 1])
        #expect(search.matches("觀世音") == [0, 1])
        #expect(search.matches("chapter") == [2])
    }

    @Test func aTitleWithALineBreakDoesNotShiftTheOthers() {
        let search = TitleSearch(["序\n品", "方便品"])
        #expect(search.matches("方便") == [1])
    }

    @Test func aMatchingSectionKeepsItsChapter() {
        let toc = TocSearch(titles: [
            (chapter: "卷第一", sections: ["序品", "方便品"]),
            (chapter: "卷第二", sections: ["譬喻品"]),
            (chapter: "附录", sections: []),
        ])
        #expect(toc.matches("方便") == [.init(chapter: 0, sections: [1])])
        // A matching chapter does not drag in sections that don't match.
        #expect(toc.matches("卷第二") == [.init(chapter: 1, sections: [])])
        #expect(toc.matches("品") == [.init(chapter: 0, sections: [0, 1]), .init(chapter: 1, sections: [0])])
        #expect(toc.matches("无此") == [])
        #expect(toc.matches("") == nil)
    }
}
