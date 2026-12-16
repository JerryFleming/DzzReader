import AVFoundation
import MediaPlayer

/// From the lock screen or headphones, or because something else needs the audio.
enum SpeechCommand: Sendable { case play, pause, toggle }

/// What `ReadAloud` needs from a voice; tests use a silent one.
@MainActor
protocol SpeechOutput: AnyObject {
    var isAvailable: Bool { get }
    var onCommand: ((SpeechCommand) -> Void)? { get set }
    /// Speaks `text` after `pause` seconds, replacing anything still being spoken. `onFinish` runs only when it was
    /// spoken to the end.
    func speak(_ text: String, rate: Double, pause: Double, title: String, subtitle: String, onFinish: @escaping () -> Void)
    /// Stops speaking but keeps the lock-screen controls, so play can be pressed there.
    func pause()
    /// Stops speaking and lets other apps have the audio back.
    func end()
}

/// The system's Mandarin voice, playing on with the phone locked (`UIBackgroundModes: audio`).
@MainActor
final class SystemSpeech: NSObject, SpeechOutput, AVSpeechSynthesizerDelegate {
    var onCommand: ((SpeechCommand) -> Void)?

    // Created on first use: most reading is silent.
    private lazy var synthesizer: AVSpeechSynthesizer = {
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
        return synthesizer
    }()
    private lazy var voice = Self.bestVoice()
    private var current: AVSpeechUtterance?
    private var onFinish: (() -> Void)?
    private var sessionActive = false
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var observers: [NSObjectProtocol] = []
    /// Paused by a call or alarm rather than by the listener, so it may resume by itself.
    private var interrupted = false

    var isAvailable: Bool { voice != nil }

    /// An enhanced or premium Mandarin voice if one was downloaded in Settings, else the standard one.
    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        let better = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language == "zh-CN" && $0.quality != .default && $0.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice])
        }
        return better.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "zh-CN")
    }

    func speak(_ text: String, rate: Double, pause: Double, title: String, subtitle: String, onFinish: @escaping () -> Void) {
        silence()
        guard activate() else {
            // The audio is taken, e.g. by a call. Not at once: the caller is still in the middle of resuming.
            Task { self.onCommand?(.pause) }
            return
        }
        interrupted = false
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = Float(rate)
        utterance.preUtteranceDelay = pause
        current = utterance
        self.onFinish = onFinish
        synthesizer.speak(utterance)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: subtitle,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
        ]
    }

    func pause() {
        silence()
        MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] = 0.0
    }

    func end() {
        silence()
        for (command, target) in commandTargets { command.removeTarget(target) }
        commandTargets = []
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        interrupted = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        let session = AVAudioSession.sharedInstance()
        if sessionActive { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
        sessionActive = false
        // What the 分享 sounds rely on; they set it only once (see QuoteSounds).
        try? session.setCategory(.playback, options: .mixWithOthers)
    }

    private func silence() {
        current = nil
        onFinish = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    // MARK: Audio session

    private func activate() -> Bool {
        if !sessionActive {
            let session = AVAudioSession.sharedInstance()
            do {
                // Not mixing with others: only then does the lock screen show this app's controls.
                try session.setCategory(.playback, mode: .spokenAudio)
                try session.setActive(true)
            } catch {
                return false
            }
            sessionActive = true
        }
        if commandTargets.isEmpty { listen() }
        return true
    }

    private func listen() {
        // These handlers may run on any thread, so they must not inherit this class's main-actor isolation.
        let center = MPRemoteCommandCenter.shared()
        for (command, action) in [(center.playCommand, SpeechCommand.play), (center.pauseCommand, .pause),
                                  (center.togglePlayPauseCommand, .toggle)] {
            let target = command.addTarget { @Sendable [weak self] _ in
                Task { @MainActor in self?.onCommand?(action) }
                return .success
            }
            commandTargets.append((command, target))
        }

        let notifications = NotificationCenter.default
        observers.append(notifications.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { @Sendable [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            Task { @MainActor in self?.interruption(type, shouldResume: options.contains(.shouldResume)) }
        })
        observers.append(notifications.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { @Sendable [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            guard reason == .oldDeviceUnavailable else { return }   // headphones came off: don't read to the room
            Task { @MainActor in self?.onCommand?(.pause) }
        })
    }

    private func interruption(_ type: AVAudioSession.InterruptionType?, shouldResume: Bool) {
        switch type {
        case .began:
            let wasSpeaking = current != nil
            sessionActive = false
            onCommand?(.pause)
            interrupted = wasSpeaking
        case .ended:
            if interrupted, shouldResume { onCommand?(.play) }
            interrupted = false
        default:
            break
        }
    }

    // MARK: AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let finished = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let current, ObjectIdentifier(current) == finished else { return }   // stopped or replaced meanwhile
            let done = onFinish
            self.current = nil
            onFinish = nil
            done?()
        }
    }
}
