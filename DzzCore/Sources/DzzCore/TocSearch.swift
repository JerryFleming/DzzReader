import Foundation

/// Finds titles containing a query, ignoring case and the difference between 繁 and 简.
public struct TitleSearch: Sendable {
    /// The titles in simplified characters, index for index.
    private let folded: [String]

    public init(_ titles: [String]) {
        // One conversion for the whole list: converting thousands of short titles one by one is slow.
        let lines = titles.map { $0.replacingOccurrences(of: "\n", with: " ") }
        let converted = Self.fold(lines.joined(separator: "\n")).components(separatedBy: "\n")
        folded = converted.count == titles.count ? converted : lines.map(Self.fold)
    }

    /// Indices of the matching titles, or nil when the query is blank (nothing is being searched for).
    public func matches(_ query: String) -> Set<Int>? {
        let wanted = Self.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !wanted.isEmpty else { return nil }
        return Set(folded.indices.filter { folded[$0].localizedStandardContains(wanted) })
    }

    private static func fold(_ text: String) -> String { ChineseScript.simplified.convert(text) }
}

/// Searches a 目录 of chapters with sections under them.
public struct TocSearch: Sendable {
    /// A chapter to list, with the sections to list under it.
    public struct Entry: Equatable, Sendable {
        public let chapter: Int
        public let sections: [Int]

        public init(chapter: Int, sections: [Int]) {
            self.chapter = chapter
            self.sections = sections
        }
    }

    /// Every title in 目录 order: each chapter followed by its sections.
    private let titles: TitleSearch
    private let sectionCounts: [Int]

    public init(titles: [(chapter: String, sections: [String])]) {
        self.titles = TitleSearch(titles.flatMap { [$0.chapter] + $0.sections })
        sectionCounts = titles.map(\.sections.count)
    }

    /// Chapters that match or have a matching section, with only the matching sections; nil when the query is blank.
    /// A chapter listed only for its section shows where that section is.
    public func matches(_ query: String) -> [Entry]? {
        guard let found = titles.matches(query) else { return nil }
        var entries: [Entry] = []
        var position = 0
        for (chapter, count) in sectionCounts.enumerated() {
            let first = position + 1
            let sections = (0..<count).filter { found.contains(first + $0) }
            if found.contains(position) || !sections.isEmpty {
                entries.append(Entry(chapter: chapter, sections: sections))
            }
            position = first + count
        }
        return entries
    }
}
