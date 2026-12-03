import SwiftUI

/// Keys and accounts are never approved from the watch: only "Recusar" is offered.
struct BlockedApprovalView: View {
    let approval: PendingApproval
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(approval.agentId) }

    var body: some View {
        let isKey = approval.kind == .paste
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 6) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 50)
                    Text(isKey ? "Precisa de uma chave" : "Pede uma conta")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(dim ? Color.clear : tint.opacity(0.25)))
                        .overlay { if dim { Capsule().strokeBorder(NightInk.moon.opacity(0.17), lineWidth: 1) } }
                    Text(approval.title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    Text(isKey ? "Esta chave só pode ser colocada no iPhone ou no computador." : "Esta conta só pode ser ligada no iPhone ou no computador.")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button {
                        Haptics.click()
                        Task { await model.decide(approval, approved: false) }
                    } label: {
                        Group {
                            if model.busy {
                                ProgressView()
                            } else {
                                Text("Recusar")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(model.busy)
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
            }
        }
    }
}
