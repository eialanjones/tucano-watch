import SwiftUI

// INTERFACE STUB — replaced by the visual front (C). Keep this exact public surface.
enum AvatarState: Sendable { case idle, working, waiting, blocked, done }
enum AvatarMood: Sendable { case neutral, happy }

struct AvatarView: View {
    let definition: AvatarDefinition?
    let color: Color
    let state: AvatarState
    let mood: AvatarMood
    let size: CGFloat

    init(definition: AvatarDefinition?, color: Color, state: AvatarState, mood: AvatarMood = .neutral, size: CGFloat) {
        self.definition = definition
        self.color = color
        self.state = state
        self.mood = mood
        self.size = size
    }

    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
    }
}
