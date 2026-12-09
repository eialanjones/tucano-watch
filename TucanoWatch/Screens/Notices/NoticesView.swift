import SwiftUI

/// Settings › Avisos: how much the watch (and the phone) should call the person. Opens from the top of Ajustes.
struct NoticesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.isLuminanceReduced) private var dim

    private var store: NoticePrefsStore { model.noticePrefs }

    private static let presets: [(NoticePreset, String, String)] = [
        (.needsMe, "Só o que precisa de mim", "Aprovações, perguntas e o que deu errado."),
        (.everything, "Tudo", "Cada resposta chama."),
        (.focus, "Foco", "Só risco, perguntas e quem chamar você."),
    ]

    private static let batchChoices: [(Int, String)] = [
        (0, "Cada um"), (30, "30 min"), (60, "1 h"), (120, "2 h"), (240, "4 h"),
    ]

    private static let feelGroups: [(HapticGroup, String)] = [
        (.needsYou, "Precisa de você"), (.wentWrong, "Deu errado"), (.finished, "Terminou"), (.summary, "Resumo"),
    ]

    var body: some View {
        @Bindable var settings = settings
        List {
            statusRow
            if store.prefs != nil {
                presetSection
                Section {
                    NavigationLink("Ajustar um por um") { NoticeTypesView() }
                    NavigationLink("Por agente") { NoticeAgentsView() }
                    NavigationLink {
                        QuietHoursView()
                    } label: {
                        HStack {
                            Text("Horário de silêncio")
                            Spacer(minLength: 4)
                            Text(store.current.quiet == nil ? "Desligado" : "Ligado").foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Picker("Juntar avisos calmos", selection: batchBinding) {
                        ForEach(batchOptions, id: \.0) { Text($0.1).tag($0.0) }
                    }
                } footer: {
                    Text("Avisos quietos chegam de uma vez, não um por um.")
                }
                watchSection
            }
            feelSection($settings.hapticSignatures)
        }
        .navigationTitle("Avisos")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.load(api: model.api) }
    }

    // MARK: States

    @ViewBuilder private var statusRow: some View {
        switch store.state {
        case .loading where store.prefs == nil:
            HStack { Spacer(); ProgressView(); Spacer() }
        case .offline:
            VStack(alignment: .leading, spacing: 6) {
                Text(store.prefs == nil ? "Sem conexão." : "Sem conexão. Mostrando o último salvo.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(NightInk.text(dim, Color.tucanoOrange))
                    .fixedSize(horizontal: false, vertical: true)
                if store.prefs == nil {
                    Button("Tentar de novo") { Task { await store.load(api: model.api) } }
                }
            }
        case .failed(let message):
            Button {
                store.retry()
            } label: {
                Text(message)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(NightInk.text(dim, Color.tucanoOrange))
                    .fixedSize(horizontal: false, vertical: true)
            }
        default:
            EmptyView()
        }
    }

    // MARK: Presets

    private var presetSection: some View {
        Section {
            ForEach(Self.presets, id: \.0) { preset, title, line in
                presetRow(preset, title: title, line: line)
            }
        } header: {
            Text("Quando chamar")
        }
    }

    private func presetRow(_ preset: NoticePreset, title: String, line: String) -> some View {
        let chosen = store.current.preset == preset
        return Button {
            guard !chosen else { return }
            Haptics.click()
            store.update(api: model.api) {
                $0.preset = preset
                // A preset starts clean: the one-by-one choices no longer override it.
                $0.types = [:]
            }
        } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(line)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .foregroundStyle(NightInk.text(dim, Color.tucanoOrange))
                    .opacity(chosen ? 1 : 0)
            }
        }
        .listRowBackground(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.secondary.opacity(0.15))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(NightInk.ember, lineWidth: 2)
                        .opacity(chosen ? 1 : 0)
                )
        )
    }

    // MARK: Batch

    private var batchOptions: [(Int, String)] {
        let current = store.current.batchMinutes
        if Self.batchChoices.contains(where: { $0.0 == current }) { return Self.batchChoices }
        return Self.batchChoices + [(current, "\(current) min")]
    }

    private var batchBinding: Binding<Int> {
        Binding(
            get: { store.current.batchMinutes },
            set: { value in store.update(api: model.api) { $0.batchMinutes = value } }
        )
    }

    // MARK: This watch

    private var watchSection: some View {
        Section {
            Toggle("Receber avisos aqui", isOn: Binding(
                get: { store.prefs?.device?.watch ?? true },
                set: { value in store.setDevice(api: model.api) { $0.watch = value } }
            ))
            .tint(dim ? NightInk.moon.opacity(0.6) : nil)
            VStack(alignment: .leading, spacing: 2) {
                Toggle("No máximo quieto", isOn: Binding(
                    get: { store.prefs?.device?.max == .quiet },
                    set: { value in store.setDevice(api: model.api) { $0.max = value ? .quiet : nil } }
                ))
                .tint(dim ? NightInk.moon.opacity(0.6) : nil)
                Text("Neste relógio nada vibra.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Neste relógio")
        }
    }

    // MARK: Feel each notice

    private func feelSection(_ signatures: Binding<Bool>) -> some View {
        Section {
            Toggle("Vibrações diferentes", isOn: signatures)
                .tint(dim ? NightInk.moon.opacity(0.6) : nil)
            ForEach(Self.feelGroups, id: \.0) { group, title in
                Button(title) { Task { await Haptics.signature(group) } }
                    .disabled(!signatures.wrappedValue)
            }
        } header: {
            Text("Sentir cada aviso")
        } footer: {
            Text("Só com o app aberto. Fechado, o relógio usa a vibração padrão.")
        }
    }
}
