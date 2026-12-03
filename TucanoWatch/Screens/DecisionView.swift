import SwiftUI

struct DecisionView: View {
    let approval: PendingApproval
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(approval.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 5) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 44)
                    Text("\(agent?.name ?? "Um agente") está esperando você")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, tint))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                    Text(approval.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    if let why = approval.why, !why.isEmpty {
                        Text(why)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .nightPrivate()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.bottom, 64) // room above the pinned buttons
            }
            Button {
                Haptics.click()
                Task { await model.decide(approval, approved: false) }
            } label: {
                VStack(spacing: 2) {
                    Group {
                        if model.busy {
                            ProgressView()
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                        }
                    }
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
                    .tucanoGlass(Circle())
                    Text("Recusar")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
            .accessibilityLabel("Recusar")
            // Top-left corner, level with the clock: same distances as the back button.
            .padding(.leading, ScreenEdges.side)
            .padding(.top, ScreenEdges.top)
            .ignoresSafeArea(edges: .top)
        }
        .bottomDock {
            HStack(spacing: 6) {
                MicPill(title: "“pode” ou “não”") {
                    model.startListening(.decide(approvalId: approval.id))
                }
                .disabled(model.busy)
                Button {
                    Haptics.click()
                    Task { await model.decide(approval, approved: true) }
                } label: {
                    Group {
                        if model.busy {
                            ProgressView().tint(NightInk.text(dim, .white))
                        } else {
                            Image(systemName: "checkmark")
                                .font(.system(size: 18, weight: .heavy))
                                .foregroundStyle(dim ? NightInk.ember : .white)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(dim ? NightInk.black : Color.tucanoGreen))
                    .overlay { if dim { Circle().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Aprovar")
            }
        }
    }
}
