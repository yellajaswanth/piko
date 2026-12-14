import AVFoundation
import Speech
import UIKit

/// Live speech-to-text from the microphone, using iOS 26's on-device SpeechAnalyzer
/// (see `SpeechSession`). Audio never leaves the iPhone; only the finished text is sent on.
///
/// Keeps going when you switch to another app (the app has the background-audio mode).
/// The audio is also saved to a temporary file: if live transcription breaks off, the
/// whole recording is transcribed again when you stop. The file is then deleted.
@Observable
final class Transcriber {
    /// Text heard so far in this listening session.
    private(set) var heard = ""
    private(set) var isListening = false
    /// Finishing the last words after you tap stop (or re-reading the recording).
    private(set) var isCatchingUp = false
    /// Shown while getting ready, e.g. the one-time speech model download.
    private(set) var status: String?
    var problem: String?
    /// Gets the finished text whenever listening ends.
    var onFinish: (String) -> Void = { _ in }
    /// Words to expect while listening (from the vault).
    var vocabulary: () -> [String] = { [] }

    private let engine = AVAudioEngine()
    private let sink = AudioSink()
    private var session: SpeechSession?
    private var locale: Locale?
    private let recording = URL.temporaryDirectory.appending(path: "piko-dump.m4a")
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated { if raw == AVAudioSession.InterruptionType.ended.rawValue { self?.resumeIfNeeded() } }
        })
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resumeIfNeeded() }
        })
    }

    // MARK: - Start / stop

    func start() async {
        guard !isListening, !isCatchingUp, status == nil else { return }
        problem = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = "Piko needs the microphone. Turn it on in Settings › Piko."; return
        }
        _ = await Self.speechAllowed()
        status = "Getting ready…"
        defer { status = nil }
        guard let locale = await SpeechSession.locale() else {
            problem = "On-device dictation isn't available for your language. You can type instead."; return
        }
        self.locale = locale
        do {
            status = "Getting Apple's speech model (one time)…"
            try await SpeechSession.ensureModel(locale)
            status = "Getting ready…"
            let session = try await SpeechSession.start(locale: locale) { [weak self] done, live in
                Task { @MainActor in self?.heard = SpeechSession.join(done, live) }
            }
            self.session = session
            let words = vocabulary()
            Task { await session.expect(words) }

            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .default)
            try audio.setActive(true)
            let format = engine.inputNode.outputFormat(forBus: 0)
            try? FileManager.default.removeItem(at: recording)
            sink.file = try AVAudioFile(forWriting: recording,
                                        settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                                                   AVSampleRateKey: format.sampleRate,
                                                   AVNumberOfChannelsKey: format.channelCount],
                                        commonFormat: format.commonFormat, interleaved: format.isInterleaved)
            sink.session = session
            Self.tap(engine.inputNode, format: format, into: sink)
            engine.prepare()
            try engine.start()
            heard = ""
            isListening = true
        } catch {
            problem = "Couldn't start dictation: \(error.localizedDescription)"
            teardown()
            Task { _ = await session?.finish() }
            session = nil
        }
    }

    /// Stops listening, lets the last words finish, and hands the text to `onFinish`.
    func stop() {
        guard isListening, let session else { return }
        isListening = false
        teardown()
        self.session = nil
        isCatchingUp = true
        Task {
            var text = await session.finish()
            if session.failed, let locale,
               let full = try? await SpeechSession.transcribe(file: recording, locale: locale),
               full.count >= text.count {
                text = full
            }
            isCatchingUp = false
            finish(text)
        }
    }

    private func finish(_ text: String) {
        heard = ""
        try? FileManager.default.removeItem(at: recording)
        if text.isEmpty, problem == nil { problem = "Didn't catch anything. Try again or type." }
        onFinish(text)
    }

    private func teardown() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        sink.session = nil
        sink.file = nil  // closes the file
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// After a call or Siri takes the mic, pick back up; the transcript just continues.
    private func resumeIfNeeded() {
        guard isListening, !engine.isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
        } catch {
            problem = "The mic was taken by something else, so Piko stopped listening."
            stop()
        }
    }

    // MARK: - Off-main-thread pieces

    private nonisolated static func tap(_ node: AVAudioInputNode, format: AVAudioFormat, into sink: AudioSink) {
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in sink.feed(buffer) }
    }

    private nonisolated static func speechAllowed() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }
}

/// Receives mic buffers on the audio thread: feeds live transcription and saves the audio.
private nonisolated final class AudioSink: @unchecked Sendable {
    private let lock = NSLock()
    private var _session: SpeechSession?
    private var _file: AVAudioFile?

    var session: SpeechSession? {
        get { lock.withLock { _session } }
        set { lock.withLock { _session = newValue } }
    }
    var file: AVAudioFile? {
        get { lock.withLock { _file } }
        set { lock.withLock { _file = newValue } }
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        let (session, file) = lock.withLock { (_session, _file) }
        session?.feed(buffer)
        try? file?.write(from: buffer)
    }
}
