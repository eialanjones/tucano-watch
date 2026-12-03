import SwiftUI

/// One account on the Ritmo page: small ring, name and when it resets. Tap opens the account detail.
struct AccountCell: View {
    let login: WatchUsageLogin
    let length: Double
    let drawn: Double
    let isSpare: Bool
    let action: () -> Void
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        let window = login.window(minutes: length)
        Button(action: action) {
            VStack(spacing: 1) {
                MiniRing(window: window, size: 32, drawn: drawn)
                Text(login.name)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(window.map { UsageFormat.resetWords($0.resetsAt) } ?? "sem leitura")
                    .font(.system(size: 8.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(dim ? Color.clear : Color.tucanoGreen.opacity(isSpare ? 0.2 : 0))
            )
            .overlay {
                if dim && isSpare {
                    RoundedRectangle(cornerRadius: 12).stroke(NightInk.moon.opacity(0.17), lineWidth: 0.8)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(login.name)
    }
}
