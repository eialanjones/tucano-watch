import SwiftUI

/// Something went wrong (or an account is near its limit). Told in plain words; one calm way out.
/// Covers both `.failed` and `.accountLimit` needs.
struct FailureView: View {
    let need: WatchNeed
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private static let retryText = "Tente de novo, por favor."

    private var agent: WatchAgent? { model.agent(need.agentId) }
    private var isLimit: Bool { need.type == .accountLimit }
    private var canRetry: Bool { !isLimit && need.agentId != nil }

    var body: some View {
        let tint = isLimit ? Color.tucanoOrange : Color.tucanoRisk
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 5) {
                    AvatarView(definition: agent?.avatar, color: agent?.tint ?? tint, state: .waiting, size: 44)
                    Text(isLimit ? "Conta perto do limite" : "Deu errado")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, tint))
                        .lineLimit(1)
                    Text(need.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    ForEach(lines, id: \.self) { line in
                        Text(line)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .nightPrivate()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.bottom, canRetry ? 104 : 64) // room above the pinned buttons
            }
        }
        .bottomDock {
            VStack(spacing: 6) {
                if canRetry {
                    Button {
                        retry()
                    } label: {
                        Group {
                            if model.busy {
                                ProgressView()
                            } else {
                                Text("Pedir pra tentar de novo")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .tucanoGlass()
                    }
                    .buttonStyle(.plain)
                    .disabled(model.busy)
                }
                Button {
                    model.markSeen(need.id)
                } label: {
                    Text("Ok, visto")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(dim ? NightInk.ember : .black)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(dim ? Color.clear : Color.tucanoOrange))
                        .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
                }
                .buttonStyle(.plain)
                .handGestureShortcut(.primaryAction)
            }
        }
    }

    /// What was wrong, in the server's words: detail first, then the why line, without repeating.
    private var lines: [String] {
        var out: [String] = []
        for line in [need.detail, need.why] {
            if let line, !line.isEmpty, !out.contains(line) { out.append(line) }
        }
        return out
    }

    /// Asks that agent to try again, then counts the failure as seen. Only marked seen when the message left.
    private func retry() {
        Task {
            await model.say(Self.retryText, agentId: need.agentId)
            if case .sent = model.screen { model.markSeen(need.id) }
        }
    }
}
