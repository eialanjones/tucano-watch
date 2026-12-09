import SwiftUI

/// Ajustes: voice reading, text size and the account. Opens as a sheet from the gear on Home.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechPlayer.self) private var speech
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isLuminanceReduced) private var dim
    @State private var testMessage: String?
    @State private var confirmingUnpair = false

    private var serverVoice: Bool { model.canSpeak }
    private var agents: [WatchAgent] { model.state?.agents ?? [] }
    private var ownVoiceAgents: [WatchAgent] { agents.filter(\.voice) }

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        NoticesView()
                    } label: {
                        Text("Avisos")
                    }
                }
                Section {
                    NavigationLink {
                        VoiceTargetView()
                    } label: {
                        HStack {
                            Text("Vai para")
                            Spacer(minLength: 4)
                            targetValue
                        }
                    }
                } header: {
                    Text("Sua voz")
                } footer: {
                    Text("Dizer um nome no começo (“Nina, …”) manda para esse agente.")
                }
                Section {
                    earToggle("Falar sozinho com fone", "A resposta chega falando, se os fones estiverem no relógio.", $settings.voiceOn)
                        .disabled(!serverVoice)
                    earToggle("Começar pelo resumo", "Primeiro o que você pediu e a ideia principal.", $settings.briefFirst)
                    earToggle("Esperar minha resposta", "Depois da voz, uns segundos para você responder.", $settings.followUp)
                    earToggle("Avisar se demorar", "Um toque no pulso se passar de 2 minutos.", $settings.slowNotice)
                } header: {
                    Text("Resposta no ouvido")
                }
                Section("Voz") {
                    status
                    Picker("Velocidade", selection: $settings.speed) {
                        ForEach(AppSettings.speeds, id: \.self) { Text(Self.speedLabel($0)).tag($0) }
                    }
                    if !ownVoiceAgents.isEmpty { ownVoicesRow($settings.ownVoices) }
                    if serverVoice { testRow }
                }
                Section("Leitura") {
                    Picker("Tamanho do texto", selection: $settings.bigText) {
                        Text("Normal").tag(false)
                        Text("Grande").tag(true)
                    }
                }
                Section("Conta") {
                    Text(model.state?.me.name ?? "Este relógio")
                    Button("Desconectar este relógio", role: .destructive) { confirmingUnpair = true }
                }
            }
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
        }
        .confirmationDialog("Desconectar este relógio?", isPresented: $confirmingUnpair, titleVisibility: .visible) {
            Button("Desconectar", role: .destructive) {
                dismiss()
                model.unpair()
            }
        } message: {
            Text("Você precisará conectar de novo para ver o que seus agentes pedem.")
        }
        .onAppear { speech.refreshRoute() }
        .onDisappear { speech.stop() }
    }

    // MARK: Pieces

    /// The current "Vai para" choice in words.
    @ViewBuilder private var targetValue: some View {
        let target = settings.voiceTarget
        if target == "auto" {
            Text("Automático").foregroundStyle(.secondary)
        } else if let id = settings.fixedAgentId {
            if let agent = agents.first(where: { $0.id == id }) {
                Text(agent.name).foregroundStyle(NightInk.text(dim, agent.tint))
            } else if model.state != nil {
                // Only once the state has loaded, so the message never flashes while the list is still arriving.
                Text("Agente não encontrado").foregroundStyle(.secondary)
            } else {
                Text("")
            }
        } else {
            Text("O Tuca").foregroundStyle(.secondary)
        }
    }

    /// What is ready and what is missing, in plain words.
    @ViewBuilder private var status: some View {
        statusRow(speech.hasHeadphones ? (speech.routeName ?? "Fones conectados") : "Nenhum fone conectado", ok: speech.hasHeadphones)
        statusRow(serverVoice ? "Voz pronta" : "Voz ainda não ligada", ok: serverVoice)
        if !serverVoice {
            note("Peça a quem cuida do Tucano para ligar a voz. Depois, este botão acende sozinho.")
        }
        if !speech.hasHeadphones {
            note("Com a voz ligada e sem fones, nada toca. Conecte os fones para ouvir.")
        }
    }

    private func statusRow(_ text: String, ok: Bool) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(dim ? NightInk.moon.opacity(0.8) : (ok ? Color.tucanoGreen : Color.tucanoOrange))
            .lineLimit(2)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, design: .rounded))
            .foregroundStyle(.secondary)
    }

    /// A switch with one plain line under it saying what it does.
    private func earToggle(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(dim ? NightInk.moon.opacity(0.6) : nil)
    }

    private func ownVoicesRow(_ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Voz de cada agente")
                    .fixedSize(horizontal: false, vertical: true) // wraps instead of "Voz de cada ag…"
                Text(Self.ownVoiceLine(ownVoiceAgents.map(\.name)))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .tint(dim ? NightInk.moon.opacity(0.6) : nil)
    }

    private var testRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                Task { await test() }
            } label: {
                if speech.testing {
                    HStack(spacing: 6) {
                        ProgressView()
                        Text("Falando…")
                    }
                } else {
                    Text("Testar a voz")
                }
            }
            .disabled(speech.testing)
            if let testMessage { note(testMessage) }
        }
    }

    // MARK: Actions

    /// The sample uses an agent that has its own voice when "voz de cada agente" is on, otherwise one that does not.
    private var sampleAgent: WatchAgent? {
        let preferred = settings.ownVoices ? agents.first(where: \.voice) : agents.first { !$0.voice }
        return preferred ?? model.tuca ?? agents.first
    }

    private func test() async {
        testMessage = nil
        guard let api = model.api, let agent = sampleAgent else { return }
        if let failure = await speech.playSample(api: api, agentId: agent.id) {
            testMessage = failure.message
        }
    }

    // MARK: Text

    private static func speedLabel(_ speed: Double) -> String {
        switch speed {
        case 1: "1×"
        case 1.25: "1,25×"
        default: "1,5×"
        }
    }

    /// "Clara e Teo têm voz própria. Os outros usam a voz padrão."
    private static func ownVoiceLine(_ names: [String]) -> String {
        let list: String
        switch names.count {
        case 0: return "Todos usam a voz padrão."
        case 1: list = names[0]
        default: list = names.dropLast().joined(separator: ", ") + " e " + names[names.count - 1]
        }
        return "\(list) \(names.count == 1 ? "tem" : "têm") voz própria. Os outros usam a voz padrão."
    }
}
