import AVFoundation
import MediaPlayer
import Observation

/// One spoken line in a playlist.
struct SpeechSegment: Identifiable, Hashable {
    let id = UUID()
    var text: String
    var voice: String
    var pause: Double = 0.3
    var label: String = ""
}

/// Plays a playlist of lines with iPhone voices.
/// Keeps playing with the screen locked, and shows lock-screen / car controls.
@Observable
final class SpeechPlayer {
    static let shared = SpeechPlayer()

    enum State { case idle, playing, paused, finished }

    private(set) var segments: [SpeechSegment] = []
    private(set) var index = 0
    private(set) var state: State = .idle
    private(set) var title = ""
    /// 0.75 ... 1.25
    var rate: Double = 1.0
    /// Test mode: no pausing or skipping.
    var controlsLocked = false

    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private let proxy = SynthDelegate()
    @ObservationIgnored private var map: [ObjectIdentifier: Int] = [:]
    @ObservationIgnored private var queued: [AVSpeechUtterance] = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var playingSince: Date?
    @ObservationIgnored private var playedSeconds: Double = 0
    @ObservationIgnored private var resumeAfterInterruption = false
    /// A phone call or another app cut the speech off, so the line has to be spoken again.
    @ObservationIgnored private var needsRestart = false
    @ObservationIgnored private var silencedAt = Date.distantPast
    /// Silent loop that keeps the app's audio alive during long pauses (screen locked, between questions).
    @ObservationIgnored private var keepAlive: AVAudioPlayer?

    private init() {
        proxy.owner = self
        synth.delegate = proxy
        setupRemoteCommands()
        observeSession()
    }

    var isPlaying: Bool { state == .playing }
    var current: SpeechSegment? { segments.indices.contains(index) ? segments[index] : nil }
    var progress: Double { segments.isEmpty ? 0 : Double(index + (state == .finished ? 1 : 0)) / Double(segments.count) }

    // MARK: Control

    func load(_ newSegments: [SpeechSegment], title: String, locked: Bool = false) {
        stop()
        onFinish = nil
        segments = newSegments
        self.title = title
        controlsLocked = locked
        index = 0
        state = .idle
    }

    func play(from start: Int? = nil) {
        guard !segments.isEmpty else { return }
        if start == nil {
            if state == .playing { return }
            // Test mode plays once.
            if state == .finished && controlsLocked { return }
        }
        resumeAfterInterruption = false
        ClipPlayer.active?.stop()
        activatePlaybackSession()
        if state == .paused, start == nil, !needsRestart {
            synth.continueSpeaking()
            startKeepAlive()
            state = .playing
            playingSince = Date()
            updateNowPlaying()
            return
        }
        let begin = start ?? ((state == .finished) ? 0 : index)
        guard segments.indices.contains(begin) else { return }

        needsRestart = false
        silence()
        generation += 1
        let gen = generation
        index = begin
        state = .playing
        startKeepAlive()
        accumulate()
        playingSince = Date()
        updateNowPlaying()

        let enqueue = { [weak self] in
            guard let self, gen == self.generation else { return }
            guard self.state == .playing else { self.needsRestart = true; return }
            self.map.removeAll()
            self.queued.removeAll()
            for k in begin..<self.segments.count {
                let u = self.utterance(for: self.segments[k])
                self.map[ObjectIdentifier(u)] = k
                self.queued.append(u)
                self.synth.speak(u)
            }
        }
        // Speaking straight after stopSpeaking can be dropped by the synthesizer; give it a moment.
        let wait = min(0.15, 0.15 - Date().timeIntervalSince(silencedAt))
        if wait > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: enqueue)
        } else {
            enqueue()
        }
    }

    func pause() {
        guard state == .playing else { return }
        synth.pauseSpeaking(at: .immediate)
        keepAlive?.pause()
        accumulate()
        state = .paused
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func next() {
        guard !controlsLocked, index + 1 < segments.count else { return }
        play(from: index + 1)
    }

    func previous() {
        guard !controlsLocked else { return }
        play(from: max(0, index - 1))
    }

    func stop() {
        generation += 1
        resumeAfterInterruption = false
        needsRestart = false
        silence()
        keepAlive?.stop()
        accumulate()
        if state != .idle { state = .idle }
        map.removeAll()
        queued.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Seconds of audio played since the last call (for "time practised").
    func takePlayedSeconds() -> Int {
        accumulate()
        let s = Int(playedSeconds)
        playedSeconds -= Double(s)
        if state == .playing { playingSince = Date() }
        return s
    }

    /// Speaks one short line right away (questions, word pronunciation), at normal speed. Replaces the playlist.
    func speakNow(_ text: String, voice: String = "gb-f") {
        rate = 1.0
        load([SpeechSegment(text: text, voice: voice, pause: 0, label: text)], title: "BandUp")
        play()
    }

    // MARK: Internals

    private func silence() {
        guard synth.isSpeaking || synth.isPaused else { return }
        synth.stopSpeaking(at: .immediate)
        silencedAt = Date()
    }

    private func accumulate() {
        if let since = playingSince {
            playedSeconds += Date().timeIntervalSince(since)
            playingSince = nil
        }
    }

    private func utterance(for seg: SpeechSegment) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: seg.text)
        let choice = VoiceLibrary.shared.voice(for: seg.voice)
        u.voice = choice.voice
        u.pitchMultiplier = choice.pitch
        let base = 0.5 + (Float(rate) - 1.0) * 0.3
        u.rate = min(max(base, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        u.postUtteranceDelay = seg.pause
        return u
    }

    fileprivate func didStart(_ u: AVSpeechUtterance) {
        guard let k = map[ObjectIdentifier(u)] else { return }
        index = k
        updateNowPlaying()
    }

    fileprivate func didFinish(_ u: AVSpeechUtterance) {
        guard let k = map[ObjectIdentifier(u)], k == segments.count - 1 else { return }
        accumulate()
        state = .finished
        updateNowPlaying()
        onFinish?()
        // The next round may be playing by now. A gap in the audio would let iOS suspend the app behind the lock screen.
        if state == .finished { keepAlive?.stop() }
    }

    private func startKeepAlive() {
        if keepAlive == nil {
            keepAlive = try? AVAudioPlayer(data: Self.silentWAV())
            keepAlive?.numberOfLoops = -1
            keepAlive?.volume = 0.01
        }
        keepAlive?.play()
    }

    /// One second of 8 kHz, 16-bit mono silence.
    private static func silentWAV() -> Data {
        let sampleRate: UInt32 = 8000
        let samples = Int(sampleRate)
        let dataSize = UInt32(samples * 2)
        var d = Data()
        func append<T>(_ v: T) { var v = v; withUnsafeBytes(of: &v) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + dataSize).littleEndian)
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16).littleEndian)
        append(UInt16(1).littleEndian); append(UInt16(1).littleEndian)
        append(sampleRate.littleEndian); append(UInt32(sampleRate * 2).littleEndian)
        append(UInt16(2).littleEndian); append(UInt16(16).littleEndian)
        d.append(contentsOf: Array("data".utf8)); append(dataSize.littleEndian)
        d.append(Data(count: Int(dataSize)))
        return d
    }

    private func activatePlaybackSession() {
        // Changing the category would cut off a running recording. Its session can play too.
        guard !Recorder.isCapturing else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .spokenAudio, options: [])
        try? s.setActive(true)
    }

    private func updateNowPlaying() {
        guard let seg = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: seg.label.isEmpty ? title : seg.label,
            MPMediaItemPropertyArtist: "BandUp",
            MPMediaItemPropertyAlbumTitle: title,
            MPNowPlayingInfoPropertyPlaybackRate: state == .playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: index,
            MPNowPlayingInfoPropertyPlaybackQueueCount: segments.count
        ]
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            guard let self, self.state != .idle else { return .noActionableNowPlayingItem }
            self.play()
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            guard let self, !self.controlsLocked else { return .commandFailed }
            self.pause()
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self, self.state != .idle else { return .noActionableNowPlayingItem }
            if self.isPlaying && self.controlsLocked { return .commandFailed }
            self.toggle()
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            guard let self, !self.controlsLocked, self.state != .idle else { return .commandFailed }
            self.next()
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            guard let self, !self.controlsLocked, self.state != .idle else { return .commandFailed }
            self.previous()
            return .success
        }
        c.skipForwardCommand.isEnabled = false
        c.skipBackwardCommand.isEnabled = false
        c.changePlaybackPositionCommand.isEnabled = false
    }

    private func observeSession() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let info = note.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                if self.state == .playing {
                    self.pause()
                    self.resumeAfterInterruption = true
                }
                if self.state == .paused { self.needsRestart = true }
            } else {
                let optRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let resume = self.resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume)
                self.resumeAfterInterruption = false
                if resume { self.play() }
            }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            // Headphones or car disconnected: pause instead of playing out loud.
            self.pause()
        }
    }
}

private final class SynthDelegate: NSObject, AVSpeechSynthesizerDelegate {
    weak var owner: SpeechPlayer?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.owner?.didStart(utterance) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.owner?.didFinish(utterance) }
    }
}

// MARK: - Voices

/// Picks the best installed iPhone voice for each accent and gender.
/// Enhanced / Premium voices (Settings › Accessibility › Spoken Content › Voices) are used automatically when installed.
final class VoiceLibrary {
    static let shared = VoiceLibrary()

    struct Accent: Identifiable {
        let id: String       // gb, au, us, ie
        let language: String // en-GB
        let name: String
    }

    static let accents: [Accent] = [
        Accent(id: "gb", language: "en-GB", name: "British"),
        Accent(id: "au", language: "en-AU", name: "Australian"),
        Accent(id: "us", language: "en-US", name: "American"),
        Accent(id: "ie", language: "en-IE", name: "Irish"),
        Accent(id: "za", language: "en-ZA", name: "South African"),
        Accent(id: "in", language: "en-IN", name: "Indian")
    ]

    private var cache: [String: (voice: AVSpeechSynthesisVoice?, pitch: Float)] = [:]

    func reset() { cache.removeAll() }

    /// Loads the installed voices in the background so the first playback starts quickly.
    static func warmUp() {
        DispatchQueue.global(qos: .utility).async { _ = AVSpeechSynthesisVoice.speechVoices() }
    }

    func voices(language: String) -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == language }
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
    }

    func bestQuality(language: String) -> AVSpeechSynthesisVoiceQuality? {
        voices(language: language).first?.quality
    }

    func voice(for key: String) -> (voice: AVSpeechSynthesisVoice?, pitch: Float) {
        if let hit = cache[key] { return hit }
        let resolved = key == "narrator" ? "gb-m2" : key
        let parts = resolved.split(separator: "-").map(String.init)
        let region = parts.first ?? "gb"
        var genderCode = parts.count > 1 ? parts[1] : "f"
        let wantsSecond = genderCode.hasSuffix("2")
        if wantsSecond { genderCode.removeLast() }
        let wanted: AVSpeechSynthesisVoiceGender = genderCode == "m" ? .male : .female
        let language = Self.accents.first { $0.id == region }?.language ?? "en-GB"

        var pool = voices(language: language)
        if pool.isEmpty { pool = voices(language: "en-GB") }
        if pool.isEmpty { pool = voices(language: "en-US") }

        let sameGender = pool.filter { $0.gender == wanted }
        var pitch: Float = 1.0
        var chosen: AVSpeechSynthesisVoice?
        if !sameGender.isEmpty {
            chosen = wantsSecond && sameGender.count > 1 ? sameGender[1] : sameGender[0]
            if wantsSecond && sameGender.count == 1 { pitch = wanted == .male ? 0.9 : 1.1 }
        } else {
            chosen = pool.first
            // Only the other gender is installed: shift the pitch so speakers still sound different.
            if let g = chosen?.gender, g != .unspecified { pitch = wanted == .male ? 0.82 : 1.18 }
            if wantsSecond { pitch *= 0.95 }
        }
        let result = (voice: chosen ?? AVSpeechSynthesisVoice(language: language), pitch: pitch)
        cache[key] = result
        return result
    }
}
