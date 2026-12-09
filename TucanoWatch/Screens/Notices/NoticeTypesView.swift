import SwiftUI

/// Avisos › Ajustar um por um: every kind of notice with its own choice (Chamar, Quieto, Desligado).
struct NoticeTypesView: View {
    @Environment(AppModel.self) private var model

    private var store: NoticePrefsStore { model.noticePrefs }

    private static let groups: [(String, [NoticeType])] = [
        ("Precisa de você", [.approvalRisk, .approval, .question, .reviewForMe, .deliveryForMe, .taskSuggested, .raisedHand]),
        ("Deu errado", [.failed, .accountLimit, .goalAlert]),
        ("Terminou", [.doneMine, .doneAuto, .routineResult]),
        ("Conversa", [.mention, .directMessage]),
        ("Resumo", [.digest]),
    ]

    var body: some View {
        List {
            NoticeStatusRow(store: store)
            ForEach(Self.groups, id: \.0) { title, types in
                Section(title) {
                    ForEach(types, id: \.self) { row($0) }
                }
            }
        }
        .navigationTitle("Um por um")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Risk approvals and questions can be quiet but never off: they would be lost.
    private func choices(for type: NoticeType) -> [NoticeLevel] {
        switch type {
        case .approvalRisk, .question: [.call, .quiet]
        default: [.call, .quiet, .off]
        }
    }

    private func row(_ type: NoticeType) -> some View {
        Picker(selection: Binding(
            get: { store.level(of: type) },
            set: { level in store.update(api: model.api) { $0.types[type.rawValue] = level } }
        )) {
            ForEach(choices(for: type), id: \.self) { Text($0.label).tag($0) }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(type.label).fixedSize(horizontal: false, vertical: true)
                if let count = store.weekCount(of: type) {
                    Text("esta semana: \(count)")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .disabled(store.prefs == nil)
    }
}
