import SwiftUI

// INTERFACE STUB — replaced by the visual front (C). `level` is the live microphone level, 0…1.
struct Orb: View {
    let level: Double
    let listening: Bool

    init(level: Double, listening: Bool) {
        self.level = level
        self.listening = listening
    }

    var body: some View {
        Circle().fill(Color.tucanoOrange).scaleEffect(1 + level * 0.2)
    }
}
