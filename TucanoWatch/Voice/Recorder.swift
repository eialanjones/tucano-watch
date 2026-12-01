import AVFAudio
import Foundation
import Observation

/// Records the wrist microphone to a 16 kHz mono 16-bit WAV and meters it live.
/// Stops by itself after 1.2 s of silence once speech was heard, or at 30 s.
@Observable @MainActor
final class Recorder {
    private(set) var level: Double = 0
    private(set) var permissionDenied = false
    private(set) var discarded = false
    /// True when the recording ended without any speech in it.
    private(set) var heardNothing = false
    private var stopRequested = false

    private static let silenceLimit: TimeInterval = 1.2
    private static let hardLimit: TimeInterval = 30
    private static let noSpeechLimit: TimeInterval = 8
    private static let speechThresholdDB = -38.0

    func stop(discard: Bool = false) {
        stopRequested = true
        if discard { discarded = true }
    }

    /// Records until stopped, silent or timed out. Returns nil on permission/hardware failure or discard.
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

        let started = Date.now
        var heardSpeech = false
        var lastLoud = started
        while !stopRequested && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            recorder.updateMeters()
            let db = Double(recorder.averagePower(forChannel: 0))
            let target = min(max((db + 50) / 50, 0), 1)
            level = max(target, level * 0.85)
            let now = Date.now
            if db > Self.speechThresholdDB {
                heardSpeech = true
                lastLoud = now
            }
            if heardSpeech, now.timeIntervalSince(lastLoud) > Self.silenceLimit { break }
            if !heardSpeech, now.timeIntervalSince(started) > Self.noSpeechLimit { break }
            if now.timeIntervalSince(started) >= Self.hardLimit { break }
        }
        recorder.stop()
        try? session.setActive(false)
        level = 0
        defer { try? FileManager.default.removeItem(at: url) }
        if discarded || Task.isCancelled { return nil }
        guard heardSpeech else {
            heardNothing = true
            return nil
        }
        return try? Data(contentsOf: url)
    }
}
