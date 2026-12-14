import AVFoundation
import Speech

/// One continuous on-device transcription using iOS 26's SpeechAnalyzer, built for long
/// dictation. Feed it mic buffers in any format; it converts them and keeps the text.
///
/// The analyzer reports "volatile" text (its current guess, which changes as you speak) and
/// then "final" text for each stretch of speech. Final text is only ever appended, so earlier
/// sentences can't be replaced by later ones.
nonisolated final class SpeechSession: @unchecked Sendable {
    private let lock = NSLock()
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var converter: AVAudioConverter?
    private var reader: Task<Void, Never>?
    private var finalText = ""
    private var volatileText = ""
    private var _failed = false

    /// True if the analyzer stopped with an error part way; the saved audio should be re-read.
    var failed: Bool { lock.withLock { _failed } }
    var text: String { lock.withLock { Self.join(finalText, volatileText) } }

    private init(analyzer: SpeechAnalyzer, format: AVAudioFormat) {
        self.analyzer = analyzer
        self.format = format
    }

    /// The language to transcribe in: the phone's, or the closest one Apple supports.
    static func locale() async -> Locale? {
        if let chosen = UserDefaults.standard.string(forKey: accentKey),
           let match = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: chosen)) { return match }
        if let here = await SpeechTranscriber.supportedLocale(equivalentTo: .current) { return here }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
    }

    /// UserDefaults key for the accent picked in Settings (e.g. "en_IN"); unset means the phone's.
    static let accentKey = "speechAccent"

    /// The English (and other) variants Apple's on-device model supports.
    static func accents() async -> [Locale] {
        await SpeechTranscriber.supportedLocales.sorted { $0.identifier < $1.identifier }
    }

    /// Words to expect (note names, project names, jargon), so they're heard correctly.
    func expect(_ words: [String]) async {
        guard !words.isEmpty else { return }
        let context = AnalysisContext()
        context.contextualStrings[.general] = Array(words.prefix(200))
        try? await analyzer.setContext(context)
    }

    static func transcriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
    }

    /// Downloads Apple's on-device speech model for this language if it isn't on the phone yet
    /// (a one-time download; audio is never sent anywhere).
    static func ensureModel(_ locale: Locale) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber(locale)]) {
            try await request.downloadAndInstall()
        }
    }

    /// Starts a session. `onText` gets (finished text, text still being worked out) whenever it changes.
    static func start(locale: Locale, onText: @escaping @Sendable (String, String) -> Void) async throws -> SpeechSession {
        let transcriber = transcriber(locale)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw SpeechSessionError.noFormat
        }
        try await analyzer.prepareToAnalyze(in: format)
        let session = SpeechSession(analyzer: analyzer, format: format)
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        session.input = continuation

        let results = transcriber.results
        session.reader = Task {
            do {
                for try await result in results {
                    let piece = String(result.text.characters)
                    let (done, live) = session.lock.withLock {
                        if result.isFinal {
                            session.finalText = join(session.finalText, piece)
                            session.volatileText = ""
                        } else {
                            session.volatileText = piece
                        }
                        return (session.finalText, session.volatileText)
                    }
                    onText(done, live)
                }
            } catch {
                session.lock.withLock { session._failed = true }
            }
        }
        try await analyzer.start(inputSequence: stream)
        return session
    }

    /// Called on the audio thread with each mic buffer.
    func feed(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard let input, let converted = convert(buffer) else { return }
            input.yield(AnalyzerInput(buffer: converted))
        }
    }

    /// Stops taking audio, lets the analyzer finish what it heard, and returns all the text.
    func finish() async -> String {
        lock.withLock { input?.finish(); input = nil }
        do { try await analyzer.finalizeAndFinishThroughEndOfInput() }
        catch { lock.withLock { _failed = true } }
        await reader?.value
        return lock.withLock {
            // Anything still volatile at the very end is the best guess there is; keep it.
            finalText = Self.join(finalText, volatileText)
            volatileText = ""
            return finalText
        }
    }

    /// Transcribes a whole saved recording (used when live transcription broke off).
    static func transcribe(file url: URL, locale: Locale) async throws -> String {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
        let reading = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal {
                text = join(text, String(result.text.characters))
            }
            return text
        }
        let audio = try AVAudioFile(forReading: url)
        _ = try await SpeechAnalyzer(inputAudioFile: audio, modules: [transcriber], finishAfterFile: true)
        return try await reading.value
    }

    // MARK: - Audio format conversion (must hold `lock`)

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        guard let converter else { return nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        let given = Flag()
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if given.isSet { status.pointee = .noDataNow; return nil }
            given.isSet = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    static func join(_ a: String, _ b: String) -> String {
        let a = a.trimmingCharacters(in: .whitespacesAndNewlines), b = b.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + " " + b
    }
}

private nonisolated final class Flag: @unchecked Sendable { var isSet = false }

enum SpeechSessionError: LocalizedError {
    case noFormat
    var errorDescription: String? { "Dictation couldn't start on this phone." }
}
