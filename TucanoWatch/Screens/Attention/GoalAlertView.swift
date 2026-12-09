import SwiftUI

/// A goal's signal turned bad. Says which goal and why, then one button to acknowledge.
struct GoalAlertView: View {
    let need: WatchNeed
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: .tucanoOrange)
            ScrollView {
                VStack(spacing: 6) {
                    Text("Meta com sinal ruim")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, .tucanoOrange))
                        .lineLimit(1)
                        .padding(.top, 4)
                    Text(need.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    if let alert = alertLine {
                        Text(alert)
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .nightPrivate()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.bottom, 64) // room above the pinned button
            }
        }
        .bottomDock {
            Button {
                model.markSeen(need.id)
            } label: {
                Text("Ok, visto")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(dim ? NightInk.ember : .black)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(dim ? Color.clear : Color.tucanoOrange))
                    .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
            }
            .buttonStyle(.plain)
            .handGestureShortcut(.primaryAction)
        }
    }

    /// The alert line: the detail when the server sent one, else the why.
    private var alertLine: String? {
        for line in [need.detail, need.why] {
            if let line, !line.isEmpty { return line }
        }
        return nil
    }
}
