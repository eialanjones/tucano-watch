import SwiftUI

/// "Vai para": where the person's voice goes when no agent is named.
struct VoiceTargetView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isLuminanceReduced) private var dim

    private var agents: [WatchAgent] {
        let tucaId = model.tuca?.id
        return (model.state?.agents ?? []).filter { $0.id != tucaId }
    }

    var body: some View {
        List {
            Section {
                row(value: "tuca", title: "O Tuca", subtitle: "Ele decide ou pergunta") {
                    badge(model.tuca?.name ?? "Tuca", tint: model.tuca?.tint ?? .tucanoOrange)
                }
                row(value: "auto", title: "Automático", subtitle: "Lê o pedido e escolhe quem responde") {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.secondary.opacity(0.2)))
                }
            }
            Section("Sempre um agente") {
                if agents.isEmpty {
                    Text("Nenhum agente ainda").foregroundStyle(.secondary)
                } else {
                    ForEach(agents) { agent in
                        row(value: "agent:" + agent.id, title: agent.name, subtitle: nil, tint: NightInk.text(dim, agent.tint)) {
                            badge(agent.name, tint: agent.tint)
                        }
                    }
                }
            }
        }
        .navigationTitle("Vai para")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A still initial in the agent's color. The live AvatarView animates every frame, and inside a
    /// List row that re-sizes the cell each frame until the stack overflows (the app closed on open).
    private func badge(_ name: String, tint: Color) -> some View {
        Text(name.prefix(1).uppercased())
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(NightInk.text(dim, tint))
            .frame(width: 24, height: 24)
            .background(Circle().fill(tint.opacity(dim ? 0.12 : 0.25)))
    }

    private func row(value: String, title: String, subtitle: String?, tint: Color? = nil, @ViewBuilder leading: () -> some View) -> some View {
        Button {
            settings.voiceTarget = value
            Haptics.click()
            dismiss()
        } label: {
            HStack(spacing: 8) {
                leading()
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(tint ?? .primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if settings.voiceTarget == value {
                    Image(systemName: "checkmark").foregroundStyle(NightInk.text(dim, Color.tucanoOrange))
                }
            }
        }
    }
}
