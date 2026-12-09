import SwiftUI

/// An agent called the person. The reason is the star of the screen; answering goes through the normal
/// listen → route → send flow aimed at that agent.
struct RaisedHandView: View {
    let need: WatchNeed
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(need.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 6) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 44)
                    Text("\(agent?.name ?? "Um agente") chamou você")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, tint))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                    // The reason is the message: the line above already says who called.
                    Text(extraLine ?? need.title)
                        .font(.system(size: settings.bigText ? 21 : 18, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.bottom, 64) // room above the pinned buttons
            }
        }
        .bottomDock {
            HStack(spacing: 6) {
                MicPill(title: "Responder") {
                    model.startListening(.command(agentId: need.agentId))
                }
                .handGestureShortcut(.primaryAction)
                .disabled(model.busy)
                Button {
                    model.markSeen(need.id)
                } label: {
                    Text("Ok, visto")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .tucanoGlass()
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// The first extra line the server sent, if any.
    private var extraLine: String? {
        for line in [need.detail, need.why] {
            if let line, !line.isEmpty { return line }
        }
        return nil
    }
}
