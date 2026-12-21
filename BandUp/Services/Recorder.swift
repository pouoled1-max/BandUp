import AVFoundation
import Observation
import Speech

/// Records Speaking answers to m4a files in Documents/Recordings (visible in the Files app).
@Observable
final class Recorder {
    private(set) var isRecording = false
    private(set) var elapsed: TimeInterval = 0
    private(set) var lastURL: URL?
    private(set) var limit: TimeInterval = 0

    @ObservationIgnored var onAutoStop: ((URL) -> Void)?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        // A phone call ends the recording, but what was said so far is kept.
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, self.isRecording, let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            if let url = self.stop() { self.onAutoStop?(url) }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func requestPermissions(_ done: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { mic in
            SFSpeechRecognizer.requestAuthorization { _ in
                DispatchQueue.main.async { done(mic) }
            }
        }
    }

    static var micDenied: Bool { AVAudioApplication.shared.recordPermission == .denied }

    func start(name: String, limit: TimeInterval) throws {
        stop()
        SpeechPlayer.shared.stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])   // AirPods microphone
        try session.setActive(true)

        let stamp = Int(Date().timeIntervalSince1970)
        let safe = name.replacingOccurrences(of: " ", with: "-")
        let url = Self.folder.appendingPathComponent("\(safe)-\(stamp).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let r = try AVAudioRecorder(url: url, settings: settings)
        guard r.record() else { throw NSError(domain: "BandUp", code: 10, userInfo: [NSLocalizedDescriptionKey: "Recording could not start."]) }
        recorder = r
        lastURL = url
        self.limit = limit
        elapsed = 0
        startedAt = Date()
        isRecording = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, let startedAt = self.startedAt else { return }
            self.elapsed = Date().timeIntervalSince(startedAt)
            if self.limit > 0, self.elapsed >= self.limit {
                let url = self.stop()
                if let url { self.onAutoStop?(url) }
            }
        }
    }

    @discardableResult
    func stop() -> URL? {
        timer?.invalidate()
        timer = nil
        guard let r = recorder else { return nil }
        r.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return r.url
    }
}

/// One recorded answer. Writes out its own transcript in the background, also after you move to the next question.
@Observable
final class Take: Identifiable {
    let id = UUID()
    let url: URL
    let seconds: Int
    private(set) var transcript: String?
    private(set) var error: String?
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var transcriber: Transcriber?

    init(url: URL, seconds: Int) {
        self.url = url
        self.seconds = seconds
        let t = Transcriber()
        transcriber = t
        t.transcribe(url) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let text): self.transcript = text
            case .failure(let e): self.error = "No transcript: \(e.localizedDescription)"
            }
            self.transcriber = nil
            self.onChange?()
        }
    }

    var wordsPerMinute: Int? { transcript.flatMap { SpeechMetrics.wordsPerMinute(transcript: $0, seconds: seconds) } }
}

/// Plays back a recording.
@Observable
final class ClipPlayer {
    private(set) var playingURL: URL?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?

    func toggle(_ url: URL) {
        if playingURL == url { stop(); return }
        stop()
        SpeechPlayer.shared.stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.play()
        player = p
        playingURL = url
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            guard let self, let p = self.player else { return }
            if !p.isPlaying { self.stop() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        playingURL = nil
    }
}

/// Turns a recording into text, on the iPhone when supported.
final class Transcriber {
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?

    func transcribe(_ url: URL, completion: @escaping (Result<String, Error>) -> Void) {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            completion(.failure(NSError(domain: "BandUp", code: 20, userInfo: [NSLocalizedDescriptionKey: "Speech recognition is off. Turn it on in Settings › BandUp."])))
            return
        }
        let rec = SFSpeechRecognizer(locale: Locale(identifier: "en-GB")) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let rec, rec.isAvailable else {
            completion(.failure(NSError(domain: "BandUp", code: 21, userInfo: [NSLocalizedDescriptionKey: "Speech recognition isn't available right now."])))
            return
        }
        recognizer = rec
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        if rec.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        var finished = false
        task = rec.recognitionTask(with: request) { result, error in
            guard !finished else { return }
            if let result, result.isFinal {
                finished = true
                let text = result.bestTranscription.formattedString
                DispatchQueue.main.async { completion(.success(text)) }
            } else if let error {
                finished = true
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
