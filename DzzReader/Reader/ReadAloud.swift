import Foundation
import DzzCore
import Observation

/// 朗读: speaks the book a sentence at a time from the top of the screen, through the chapters to the end.
///
/// It is a mode of auto-scroll and has no play/pause state of its own: it plays while auto-scroll is on and the
/// chrome is hidden. The view model calls `sync` when either changes, not the view, because SwiftUI does not run
/// `onChange` while the phone is locked.
@Observable @MainActor
final class ReadAloud {
    private(set) var isOn = false
    private(set) var isPlaying = false
    /// Rendered range of the sentence being spoken, or to be repeated after a pause.
    private(set) var sentence: NSRange?

    @ObservationIgnored weak var reader: ReaderViewModel?
    @ObservationIgnored private let speech: SpeechOutput

    init(speech: SpeechOutput) {
        self.speech = speech
        speech.onCommand = { [weak self] in self?.handle($0) }
    }

    /// The 朗读 button: start reading aloud, or go back to silent auto-scroll.
    func toggle() {
        guard let reader else { return }
        if isOn {
            turnOff()
        } else {
            guard speech.isAvailable else {
                reader.toast = "没有可用的中文语音"
                return
            }
            isOn = true
        }
        reader.showChrome = false
    }

    /// Follows auto-scroll and the chrome.
    func sync() {
        guard isOn, let reader else { return }
        guard reader.autoScrolling else { return turnOff() }
        let shouldPlay = !reader.showChrome
        guard shouldPlay != isPlaying else { return }
        isPlaying = shouldPlay
        if shouldPlay {
            speakCurrent()
        } else {
            speech.pause()
            reader.flushProgress()
        }
    }

    /// The reader scrolled by hand. While paused that picks a new place to start from; while playing the voice
    /// carries on and the next sentence brings the text back.
    func userScrolled() {
        if !isPlaying { sentence = nil }
    }

    /// The view model moved to another place (a jump, or the next document).
    func positionChanged() {
        sentence = nil
        if isPlaying { speakCurrent() }
    }

    /// The reader left the screen: pause, and give the audio session back.
    func leave() {
        guard isOn else { return }
        reader?.showChrome = true
        speech.end()
    }

    private func turnOff() {
        isOn = false
        isPlaying = false
        sentence = nil
        speech.end()
    }

    private func handle(_ command: SpeechCommand) {
        guard isOn, let reader else { return }
        switch command {
        case .play: reader.showChrome = false
        case .pause: reader.showChrome = true
        case .toggle: reader.showChrome.toggle()
        }
    }

    private func speakCurrent() {
        guard let reader else { return }
        let (text, end) = reader.bodyText
        speak(sentence ?? SpeechText.firstSentence(in: text, atOrAfter: reader.visibleRenderedOffset, end: end))
    }

    private func speakNext() {
        guard isPlaying, let reader, let sentence else { return }
        let (text, end) = reader.bodyText
        let next = SpeechText.sentence(in: text, from: NSMaxRange(sentence), end: end)
        let pause = next.map { SpeechText.pause(in: text, after: sentence, before: $0) } ?? 0
        // A slow voice gets longer pauses, a fast one shorter.
        speak(next, pause: pause * ReaderSettings.normalSpeechRate / reader.settings.speechRate)
    }

    private func speak(_ range: NSRange?, pause: Double = 0) {
        guard let reader else { return }
        guard let range else {
            reader.finishedReadingDocument()
            return
        }
        sentence = range
        reader.recordPosition(rendered: range.location)
        speech.speak(SpeechText.spoken(reader.bodyText.text.substring(with: range)), rate: reader.settings.speechRate,
                     pause: pause, title: reader.book.title, subtitle: reader.chapterTitle) { [weak self] in self?.speakNext() }
    }
}
