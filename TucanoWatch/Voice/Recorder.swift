import AVFAudio
import Foundation
import Observation
import WatchKit

/// Records the wrist microphone to a 16 kHz mono 16-bit WAV and meters it live.
/// Stops by itself after 1.2 s of silence once speech was heard, or at 30 s.
/// A phone call, Siri or another app taking the microphone pauses it (the file is kept); when the
/// interruption ends or the app comes back, it continues in the same file.
/// All timing is in *listening* time, so paused time never counts toward silence or limits.
@Observable @MainActor
final class Recorder {
    private(set) var level: Double = 0
    private(set) var permissionDenied = false
    private(set) var discarded = false
    /// True when the recording ended without any speech in it.
    private(set) var heardNothing = false
    /// True when it ended early (could not resume) but speech had been heard, so what exists is sent.
    private(set) var wasCutShort = false
    /// The microphone was taken by something else; the recording is waiting to continue.
    private(set) var paused = false
    /// Listening time so far, without paused time.
    private(set) var elapsed: TimeInterval = 0
    /// When the recording last continued after a pause (the view shows "Voltei a ouvir").
    private(set) var resumedAt: Date?
    private var stopRequested = false
    private var resumeRequested = false
    private var lastResumeAttempt: Date?
    /// True when the recording ended because the pause limit ran out (something else kept the microphone).
    private(set) var micTaken = false
    private var observers: [NSObjectProtocol] = []

    private static let silenceLimit: TimeInterval = 1.2
    private static let hardLimit: TimeInterval = 30
    private static let noSpeechLimit: TimeInterval = 8
    private static let pauseLimit: TimeInterval = 20
    private static let speechThresholdDB = -38.0

    func stop(discard: Bool = false) {
        stopRequested = true
        if discard { discarded = true }
    }

    /// Records until stopped, silent or timed out. Returns nil on permission/hardware failure, discard or no speech.
    /// Never returns nil just because the calling task was cancelled: only an explicit discard drops the audio.
    func record() async -> Data? {
        guard await AVAudioApplication.requestRecordPermission() else {
            permissionDenied = true
            return nil
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .default)
            _ = try await session.activate(options: [])
        } catch { return nil }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        guard let recorder = try? AVAudioRecorder(url: url, settings: settings) else { return nil }
        recorder.isMeteringEnabled = true
        guard recorder.prepareToRecord(), recorder.record() else { return nil }

        startObserving()
        var heardSpeech = false
        var lastLoud: TimeInterval = 0
        var lastTick = Date.now
        var pausedSince: Date?
        while !stopRequested {
            try? await Task.sleep(for: .milliseconds(50))
            let now = Date.now
            let dt = now.timeIntervalSince(lastTick)
            lastTick = now

            if !paused && !recorder.isRecording { paused = true }
            if paused && pausedSince == nil {
                pausedSince = now
                level = 0
            }
            if paused {
                if resumeRequested { tryResume(recorder, session, &pausedSince) }
                if paused, let since = pausedSince, now.timeIntervalSince(since) > Self.pauseLimit {
                    wasCutShort = heardSpeech
                    micTaken = true
                    break
                }
                continue
            }

            elapsed += dt
            recorder.updateMeters()
            let db = Double(recorder.averagePower(forChannel: 0))
            let target = min(max((db + 50) / 50, 0), 1)
            level = max(target, level * 0.85)
            if db > Self.speechThresholdDB {
                heardSpeech = true
                lastLoud = elapsed
            }
            if heardSpeech, elapsed - lastLoud > Self.silenceLimit { break }
            if !heardSpeech, elapsed > Self.noSpeechLimit { break }
            if elapsed >= Self.hardLimit { break }
        }
        stopObserving()
        recorder.stop()
        try? session.setActive(false)
        level = 0
        paused = false
        defer { try? FileManager.default.removeItem(at: url) }
        if discarded { return nil }
        guard heardSpeech else {
            heardNothing = true
            wasCutShort = false
            return nil
        }
        return try? Data(contentsOf: url)
    }

    // MARK: Interruptions

    /// Reactivates the session and continues the same file. While paused, retries once per second
    /// after a resume was requested; the request stays set until an attempt succeeds, and the pause
    /// limit still gives up.
    private func tryResume(_ recorder: AVAudioRecorder, _ session: AVAudioSession, _ pausedSince: inout Date?) {
        let now = Date.now
        if let last = lastResumeAttempt, now.timeIntervalSince(last) < 1 { return }
        lastResumeAttempt = now
        do {
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
        } catch { return }
        guard recorder.record() else { return }
        resumeRequested = false
        lastResumeAttempt = nil
        paused = false
        pausedSince = nil
        resumedAt = .now
        Haptics.click()
    }

    private func startObserving() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            Task { @MainActor in self?.interruptionChanged(type) }
        })
        observers.append(center.addObserver(
            forName: WKApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.becameActive() }
        })
    }

    private func stopObserving() {
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers.removeAll()
    }

    private func interruptionChanged(_ type: AVAudioSession.InterruptionType?) {
        switch type {
        case .began: paused = true
        case .ended: resumeRequested = true
        default: break
        }
    }

    /// Coming back to the app while paused is a chance to take the microphone again.
    private func becameActive() {
        if paused { resumeRequested = true }
    }
}
