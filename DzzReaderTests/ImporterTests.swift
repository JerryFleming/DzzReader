import Foundation
import SwiftData
import Testing
import DzzCore
@testable import DzzReader

@Suite(.serialized) @MainActor struct ImporterTests {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let scratch: URL

    init() throws {
        container = try ModelContainer.inMemory()
        scratch = FileManager.default.temporaryDirectory.appending(path: "ImporterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    private func write(_ data: Data, name: String) throws -> URL {
        let url = scratch.appending(path: name)
        try data.write(to: url)
        return url
    }

    @Test func importsUTF8File() async throws {
        let text = "大正藏 No. 0026 中阿含经\n　　东晋 瞿昙僧伽提婆译\n\n　　60卷\n第0章 甲卷第一\n　　正文。\n"
        let url = try write(Data(text.utf8), name: "anything.txt")
        let book = try await Importer.importFile(at: url, context: context)
        #expect(book.title == "中阿含经")
        #expect(book.source == .imported)
        #expect(book.encodingName == "utf-8")
        #expect(book.chapters.count >= 1)
        #expect(book.relativePath == "Imported/\(book.id).txt")
        #expect(FileManager.default.fileExists(atPath: Importer.importedDirectory.appending(path: "\(book.id).txt").path))
        #expect(book.byteSize == text.utf8.count)
        try Importer.delete(book, context: context)
    }

    @Test func importsSlightlyDamagedGB18030AsUTF8() async throws {
        let text = String(repeating: "如是我闻，一时佛在舍卫国。\n", count: 10)
        let half = text.data(using: TextDecoder.gb18030)!
        let url = try write(half + Data([0xFF]) + half, name: "残卷.txt")
        let book = try await Importer.importFile(at: url, context: context)
        defer { try? Importer.delete(book, context: context) }
        #expect(book.encodingName == "gb18030")
        #expect(try String(contentsOf: book.fileURL, encoding: .utf8) == text + "\u{FFFD}" + text)
    }

    @Test func importsGB18030UsingFilenameTitle() async throws {
        let text = "佛说四十二章经\n如是我闻"
        let url = try write(text.data(using: TextDecoder.gb18030)!, name: "四十二章经.txt")
        let book = try await Importer.importFile(at: url, context: context)
        #expect(book.title == "四十二章经")
        #expect(book.encodingName == "gb18030")
        let stored = try String(contentsOf: book.fileURL, encoding: .utf8)
        #expect(stored == text)
        try Importer.delete(book, context: context)
    }

    @Test func undecodableFileThrows() async throws {
        let url = try write(Data([0x80, 0x80, 0xFF, 0xFF]), name: "garbage.txt")
        let before = (try? FileManager.default.contentsOfDirectory(atPath: Importer.importedDirectory.path).count) ?? 0
        await #expect(throws: ImportError.self) { _ = try await Importer.importFile(at: url, context: context) }
        #expect(try context.fetch(FetchDescriptor<Book>()).isEmpty)
        let after = (try? FileManager.default.contentsOfDirectory(atPath: Importer.importedDirectory.path).count) ?? 0
        #expect(after == before)
    }

    @Test func deleteRemovesFileAndModel() async throws {
        let url = try write(Data("只有一行。".utf8), name: "one.txt")
        let book = try await Importer.importFile(at: url, context: context)
        let stored = book.fileURL
        #expect(FileManager.default.fileExists(atPath: stored.path))
        try Importer.delete(book, context: context)
        #expect(!FileManager.default.fileExists(atPath: stored.path))
        #expect(try context.fetch(FetchDescriptor<Book>()).isEmpty)
    }

    @Test func inboxFileIsRemovedAfterImport() async throws {
        // Files handed over by the share sheet arrive in Documents/Inbox and must not pile up there.
        let inbox = URL.documentsDirectory.appending(path: "Inbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let url = inbox.appending(path: "shared-\(UUID().uuidString).txt")
        try Data("共享来的书。".utf8).write(to: url)
        let book = try await Importer.importFile(at: url, context: context)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(FileManager.default.fileExists(atPath: book.fileURL.path))
        try Importer.delete(book, context: context)
    }

    @Test func sourceOutsideInboxIsLeftAlone() async throws {
        let url = try write(Data("保留原件。".utf8), name: "keep.txt")
        let book = try await Importer.importFile(at: url, context: context)
        #expect(FileManager.default.fileExists(atPath: url.path))
        try Importer.delete(book, context: context)
    }

    @Test func titleFallsBackToFilenameWithoutCanonHeader() async throws {
        let url = try write(Data("第一行不是经名\n正文".utf8), name: "我的笔记.txt")
        let book = try await Importer.importFile(at: url, context: context)
        #expect(book.title == "我的笔记")
        try Importer.delete(book, context: context)
    }

    /// A big novel takes a while to read and index. Were the main thread blocked, a tab tap made meanwhile would
    /// land in the same update as opening the reader and leave that tab without its tab bar.
    @Test func importLeavesTheMainThreadFree() async throws {
        let url = try write(Data("第一行\n正文".utf8), name: "小说.txt")
        var ranMeanwhile = false
        Task { ranMeanwhile = true }
        let book = try await Importer.importFile(at: url, context: context)
        #expect(ranMeanwhile)
        try Importer.delete(book, context: context)
    }
}
