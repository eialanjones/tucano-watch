import SwiftUI

/// A text-only button, the one way actions look across the new screens.
/// `fill` makes it the main action of the screen (solid color); otherwise it is glass.
struct ActionButton: View {
    let title: String
    var fill: Color?
    var busy = false
    var height: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.click()
            action()
        } label: {
            Group {
                if busy {
                    ProgressView().tint(fill == nil ? Color.primary : Color.white)
                } else {
                    Text(title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(fill == nil ? Color.primary : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .background { if let fill { Capsule().fill(fill) } }
            .contentShape(Capsule())
            .modifier(GlassIfPlain(plain: fill == nil))
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

private struct GlassIfPlain: ViewModifier {
    let plain: Bool

    func body(content: Content) -> some View {
        if plain { content.tucanoGlass() } else { content }
    }
}

/// A round glass button with an SF Symbol, for controls that have no words (player, gear).
struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 40
    var busy = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.click()
            action()
        } label: {
            Group {
                if busy {
                    ProgressView()
                } else {
                    Image(systemName: symbol).font(.system(size: size * 0.4, weight: .bold))
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .tucanoGlass(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
