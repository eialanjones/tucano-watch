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
                    AvatarView(definition: model.tuca?.avatar, color: model.tuca?.tint ?? .tucanoOrange, state: .idle, size: 24)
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
                            AvatarView(definition: agent.avatar, color: agent.tint, state: .idle, size: 24)
                        }
                    }
                }
            }
        }
        .navigationTitle("Vai para")
        .navigationBarTitleDisplayMode(.inline)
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
