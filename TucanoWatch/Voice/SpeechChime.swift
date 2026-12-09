import Foundation

/// The short chime before an answer is read by itself: two soft sine notes (about 0.35 s), made in code once as a
/// 16-bit mono WAV, so no audio file ships with the app.
enum SpeechChime {
    static let wav: Data = make()

    private static let sampleRate = 22_050

    private static func make() -> Data {
        // (frequency Hz, start s, length s): a rising pair, the second note overlapping the tail of the first.
        let notes: [(Double, Double, Double)] = [(659.25, 0, 0.2), (880, 0.14, 0.21)]
        let total = Int(0.35 * Double(sampleRate))
        var samples = [Int16](repeating: 0, count: total)
        for (frequency, start, length) in notes {
            let from = Int(start * Double(sampleRate))
            let count = Int(length * Double(sampleRate))
            for i in 0..<count where from + i < total {
                let t = Double(i) / Double(sampleRate)
                // A quick attack and a smooth fade, so it never clicks.
                let attack = min(1, t / 0.012)
                let fade = pow(1 - t / length, 1.6)
                let value = sin(2 * Double.pi * frequency * t) * attack * fade * 0.32
                let mixed = Double(samples[from + i]) + value * Double(Int16.max)
                samples[from + i] = Int16(max(-32_000, min(32_000, mixed)))
            }
        }
        return wavData(samples)
    }

    private static func wavData(_ samples: [Int16]) -> Data {
        var data = Data()
        let byteCount = UInt32(samples.count * 2)
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8))
        append32(36 + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append32(16)
        append16(1) // PCM
        append16(1) // mono
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate * 2))
        append16(2)
        append16(16)
        data.append(contentsOf: Array("data".utf8))
        append32(byteCount)
        for sample in samples { append16(UInt16(bitPattern: sample)) }
        return data
    }
}
