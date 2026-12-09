import SwiftUI

/// Avisos › Horário de silêncio: a window where calls turn quiet, with a few that may still get through.
struct QuietHoursView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var store: NoticePrefsStore { model.noticePrefs }
    private var quiet: QuietHours? { store.current.quiet }

    private static let allowed: [(NoticeType, String)] = [
        (.approvalRisk, "Aprovação de risco"), (.question, "Pergunta"),
        (.raisedHand, "Agente chamou você"), (.failed, "Deu errado"),
    ]

    /// Every half hour of the day, "00:00" to "23:30".
    private static let slots: [String] = (0..<48).map { String(format: "%02d:%02d", $0 / 2, ($0 % 2) * 30) }

    var body: some View {
        List {
            NoticeStatusRow(store: store)
            Section {
                Toggle("Horário de silêncio", isOn: Binding(
                    get: { quiet != nil },
                    set: { on in
                        store.update(api: model.api) {
                            $0.quiet = on ? QuietHours(from: "22:00", to: "07:00", tz: Self.zone,
                                                       allow: [NoticeType.approvalRisk.rawValue, NoticeType.question.rawValue]) : nil
                        }
                    }
                ))
                .tint(dim ? NightInk.moon.opacity(0.6) : nil)
                .disabled(store.prefs == nil)
            } footer: {
                Text("Nesse horário o relógio não chama. Os avisos esperam quietos na lista.")
            }
            if let quiet {
                Section("Horário") {
                    timePicker("Começa", value: quiet.from) { $0.from = $1 }
                    timePicker("Termina", value: quiet.to) { $0.to = $1 }
                }
                Section {
                    ForEach(Self.allowed, id: \.0) { type, title in
                        Toggle(title, isOn: Binding(
                            get: { quiet.allow.contains(type.rawValue) },
                            set: { on in
                                store.update(api: model.api) {
                                    guard var q = $0.quiet else { return }
                                    q.allow.removeAll { $0 == type.rawValue }
                                    if on { q.allow.append(type.rawValue) }
                                    q.tz = Self.zone
                                    $0.quiet = q
                                }
                            }
                        ))
                        .tint(dim ? NightInk.moon.opacity(0.6) : nil)
                    }
                } header: {
                    Text("Deixar passar")
                }
            }
        }
        .navigationTitle("Silêncio")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The zone is the watch's own, set without asking.
    private static var zone: String { TimeZone.current.identifier }

    private func timePicker(_ title: String, value: String, set: @escaping @MainActor (inout QuietHours, String) -> Void) -> some View {
        Picker(title, selection: Binding(
            get: { value },
            set: { new in
                store.update(api: model.api) {
                    guard var q = $0.quiet else { return }
                    set(&q, new)
                    q.tz = Self.zone
                    $0.quiet = q
                }
            }
        )) {
            ForEach(Self.slots.contains(value) ? Self.slots : Self.slots + [value], id: \.self) { Text($0).tag($0) }
        }
    }
}
