import SwiftUI

/// Avisos › Por agente: how loud each agent may be. Priority lifts what they finish, quiet keeps them in the list.
struct NoticeAgentsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var store: NoticePrefsStore { model.noticePrefs }
    private var agents: [WatchAgent] { model.state?.agents ?? [] }

    private static let levels: [(AgentLevel, String)] = [
        (.priority, "Prioritário"), (.normal, "Normal"), (.quiet, "Quieto"),
    ]

    var body: some View {
        List {
            NoticeStatusRow(store: store)
            if agents.isEmpty {
                Text("Nenhum agente ainda").foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(agents) { agent in row(agent) }
                } footer: {
                    Text("Aprovações e perguntas chamam você de qualquer jeito.")
                }
            }
        }
        .navigationTitle("Por agente")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ agent: WatchAgent) -> some View {
        Picker(selection: Binding(
            get: { store.current.agents[agent.id] ?? .normal },
            set: { level in store.update(api: model.api) { $0.agents[agent.id] = level } }
        )) {
            ForEach(Self.levels, id: \.0) { Text($0.1).tag($0.0) }
        } label: {
            HStack(spacing: 8) {
                AvatarView(definition: agent.avatar, color: agent.tint, state: .idle, size: 24)
                Text(agent.name).foregroundStyle(NightInk.text(dim, agent.tint))
            }
        }
        .disabled(store.prefs == nil)
    }
}
