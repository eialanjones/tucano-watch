import SwiftUI

/// An agent handed something in for the person to accept or send back.
/// Accept by tap goes straight through; by voice it passes the 3 s cancel window like every spoken decision.
struct DeliveryView: View {
    let need: WatchNeed
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(need.agentId) }
    private var offline: Bool { model.connection == .offline }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
            // `gone` and `live` share one tree: the content is always there, only its opacity changes.
            let gone = model.need(need.id) == nil
            ScrollView {
                VStack(spacing: 5) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 44)
                    Text("\(agent?.name ?? "Um agente") entregou")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, tint))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                    Text(need.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    if let detail = need.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.system(size: 12, design: .rounded))
                            .multilineTextAlignment(.center)
                            .nightPrivate()
                    }
                    if let why = need.why, !why.isEmpty {
                        Text(why)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .nightPrivate()
                    }
                    if offline {
                        Text("Sem conexão com o Tucano")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.bottom, 64) // room above the pinned buttons
                .opacity(gone ? 0 : 1)
            }
            Button {
                model.startListening(.delivery(needId: need.id))
            } label: {
                Text("Devolver")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .contentShape(Capsule())
                    .tucanoGlass(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.busy || offline || gone)
            .accessibilityLabel("Devolver com um recado")
            // Top-left corner, level with the clock: same distances as the back button.
            .padding(.leading, ScreenEdges.side)
            .padding(.top, ScreenEdges.top)
            .ignoresSafeArea(edges: .top)
            goneCard(visible: gone)
        }
        .bottomDock {
            HStack(spacing: 6) {
                MicPill(title: "“aceito” ou “devolve”") {
                    model.startListening(.delivery(needId: need.id))
                }
                .handGestureShortcut(.primaryAction)
                .disabled(model.busy || offline)
                Button {
                    Haptics.click()
                    Task { await model.decideDelivery(need, accepted: true, note: nil) }
                } label: {
                    Text("Aceitar")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(dim ? NightInk.ember : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(Capsule().fill(dim ? NightInk.black : Color.tucanoGreen))
                        .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
                        .overlay { if model.busy { ProgressView().tint(NightInk.text(dim, .white)) } }
                }
                .buttonStyle(.plain)
                .disabled(model.busy || offline)
            }
        }
    }

    /// Someone else already decided this: said in plain words, with one way out.
    private func goneCard(visible: Bool) -> some View {
        VStack(spacing: 8) {
            Text("Já resolvido")
                .font(.system(size: 17, weight: .bold, design: .rounded))
            Button {
                model.advanceAttention()
            } label: {
                Text("Voltar")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .tucanoGlass()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
    }
}
