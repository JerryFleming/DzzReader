import Foundation
import SwiftData
import Testing
import DzzCore
@testable import DzzReader

/// A voice that says nothing and finishes when told to.
@MainActor private final class FakeSpeech: SpeechOutput {
    var isAvailable = true
    var onCommand: ((SpeechCommand) -> Void)?
    private(set) var spoken: [String] = []
    private(set) var rates: [Double] = []
    private(set) var pauses: [Double] = []
    private(set) var ended = 0
    private var onFinish: (() -> Void)?

    var isSpeaking: Bool { onFinish != nil }

    func speak(_ text: String, rate: Double, pause: Double, title: String, subtitle: String, onFinish: @escaping () -> Void) {
        spoken.append(text)
        rates.append(rate)
        pauses.append(pause)
        self.onFinish = onFinish
    }
    func pause() { onFinish = nil }
    func end() { onFinish = nil; ended += 1 }

    func finish() {
        let done = onFinish
        onFinish = nil
        done?()
    }
}

@Suite @MainActor struct ReadAloudTests {
    private struct Setup {
        let vm: ReaderViewModel
        let speech: FakeSpeech
        let container: ModelContainer   // must outlive the test or SwiftData destroys the models

        @MainActor func text(_ range: NSRange?) -> String? {
            range.map { (vm.attributed.string as NSString).substring(with: $0) }
        }
        /// Auto-scroll is on and paused, as when the panel with the 朗读 button shows.
        @MainActor func openPanel() {
            vm.autoScrolling = true
            vm.showChrome = true
        }
    }

    private func setUp(wholeBook: Bool = true) async throws -> Setup {
        let container = try ModelContainer.inMemory()
        let fixture = TestFixtures.root.appending(path: "marked-3juan.txt")
        let size = try FileManager.default.attributesOfItem(atPath: fixture.path)[.size] as! Int
        let book = Book(id: "T0001", title: "长阿含经", source: .bundled, relativePath: "x", section: nil, juanCount: 22,
                        author: nil, catalogOrder: 0, byteSize: size, encodingName: "utf-8")
        container.mainContext.insert(book)
        let speech = FakeSpeech()
        let settings = ReaderSettings(defaults: UserDefaults(suiteName: "ReadAloudTests-\(UUID().uuidString)")!)
        let vm = ReaderViewModel(book: book, context: container.mainContext, settings: settings,
                                 wholeBookLimit: wholeBook ? .max : 0, speech: speech)
        await vm.load(fileURL: fixture, scheme: .light)
        return Setup(vm: vm, speech: speech, container: container)
    }

    @Test func buttonHidesChromeAndReadsSentenceAfterSentence() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        #expect(s.vm.readAloud.isOn && s.vm.readAloud.isPlaying && !s.vm.showChrome)
        let first = try #require(s.vm.readAloud.sentence)
        #expect(s.speech.spoken == [SpeechText.spoken(s.text(first)!)])
        s.speech.finish()
        let second = try #require(s.vm.readAloud.sentence)
        #expect(second.location >= NSMaxRange(first))
        #expect(s.speech.spoken.count == 2)
    }

    @Test func chromePausesAndResumesTheSameSentence() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.speech.finish()
        let sentence = s.vm.readAloud.sentence
        s.vm.showChrome = true
        #expect(!s.speech.isSpeaking && !s.vm.readAloud.isPlaying)
        #expect(s.vm.readAloud.sentence == sentence)
        s.vm.settings.speechRate = 0.6
        s.vm.showChrome = false
        #expect(s.speech.isSpeaking)
        #expect(s.vm.readAloud.sentence == sentence)
        #expect(s.speech.rates.last == 0.6)
    }

    @Test func pausesBetweenSentencesButNotWhenStartingOrResuming() async throws {
        let s = try await setUp()
        s.vm.settings.speechRate = 0.6
        s.openPanel()
        s.vm.readAloud.toggle()
        let first = try #require(s.vm.readAloud.sentence)
        s.speech.finish()
        let second = try #require(s.vm.readAloud.sentence)
        let pause = SpeechText.pause(in: s.vm.bodyText.text, after: first, before: second)
        #expect(pause > 0)
        s.vm.showChrome = true
        s.vm.showChrome = false
        #expect(s.speech.pauses == [0, pause * 0.5 / 0.6, 0])   // shorter when the voice is faster
    }

    @Test func resumesFromTheScreenAfterScrollingWhilePaused() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.vm.showChrome = true
        let top = s.vm.renderedOffset(chapter: 2, sourceOffset: 30)
        s.vm.readAloud.userScrolled()
        s.vm.recordVisibleRenderedOffset(top)
        s.vm.showChrome = false
        #expect(try #require(s.vm.readAloud.sentence).location >= top)
    }

    @Test func jumpWhilePausedMovesTheVoice() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.vm.showChrome = true
        s.vm.go(toChapter: 2)
        s.vm.showChrome = false
        #expect(try #require(s.vm.readAloud.sentence).location >= s.vm.renderedOffset(chapter: 2, sourceOffset: 0))
    }

    @Test func spokenSentenceIsTheReadingPosition() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        for _ in 0..<5 { s.speech.finish() }
        let sentence = try #require(s.vm.readAloud.sentence)
        s.vm.recordVisibleRenderedOffset(0)   // the view's own report must not win while the voice reads
        #expect(s.vm.renderedOffset(chapter: s.vm.chapterIndex, sourceOffset: s.vm.visibleSourceOffset) == sentence.location)
        s.vm.autoScrolling = false
        #expect(s.vm.book.progress?.characterOffset == s.vm.visibleSourceOffset)
    }

    @Test(arguments: [true, false]) func readsThroughEveryChapterThenStops(wholeBook: Bool) async throws {
        let s = try await setUp(wholeBook: wholeBook)
        s.openPanel()
        s.vm.readAloud.toggle()
        var chapters: [Int] = []
        for _ in 0..<100_000 where s.speech.isSpeaking {
            if chapters.last != s.vm.chapterIndex { chapters.append(s.vm.chapterIndex) }
            s.speech.finish()
        }
        #expect(chapters == Array(s.vm.chapters.indices))
        #expect(!s.vm.autoScrolling && !s.vm.readAloud.isOn && s.vm.readAloud.sentence == nil)
        #expect(s.vm.toast == "已读完")
        #expect(!s.speech.spoken.contains { $0.contains("全书完") || $0.contains("下一卷") })
        #expect(s.speech.ended == 1)
    }

    @Test func secondTapReturnsToSilentAutoScroll() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.vm.showChrome = true
        s.vm.readAloud.toggle()
        #expect(!s.vm.readAloud.isOn && s.vm.autoScrolling && !s.vm.showChrome)
        #expect(s.vm.readAloud.sentence == nil && !s.speech.isSpeaking && s.speech.ended == 1)
    }

    @Test func lockScreenCommandsPauseAndResume() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.speech.onCommand?(.pause)
        #expect(!s.speech.isSpeaking && s.vm.showChrome)
        s.speech.onCommand?(.play)
        #expect(s.speech.isSpeaking && !s.vm.showChrome)
        s.speech.onCommand?(.toggle)
        #expect(!s.speech.isSpeaking)
    }

    @Test func leavingTheReaderPausesAndReleasesAudio() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.vm.readAloud.leave()
        #expect(!s.speech.isSpeaking && s.speech.ended == 1 && s.vm.showChrome && s.vm.readAloud.isOn)
    }

    @Test func pagingPastTheEndDoesNotStopTheVoice() async throws {
        let s = try await setUp()
        s.openPanel()
        s.vm.readAloud.toggle()
        s.vm.reachedEnd()
        #expect(s.vm.autoScrolling && s.speech.isSpeaking)
    }

    @Test func saysSoWhenThereIsNoChineseVoice() async throws {
        let s = try await setUp()
        s.speech.isAvailable = false
        s.openPanel()
        s.vm.readAloud.toggle()
        #expect(!s.vm.readAloud.isOn && s.vm.toast == "没有可用的中文语音")
    }
}
