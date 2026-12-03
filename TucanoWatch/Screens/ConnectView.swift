import SwiftUI

struct ConnectView: View {
    @Environment(AppModel.self) private var model
    @State private var attempt = 0
    @State private var editingServer = false

    /// The "where to find the code" hint only helps while a code is on its way, not after a failure.
    private var showsHint: Bool {
        switch model.pairing.state {
        case .failed, .expired, .saveFailed: false
        default: true
        }
    }

    var body: some View {
        @Bindable var bindable = model
        ZStack {
            ForestBackground(scene: ForestScene())
            ScrollView {
                VStack(spacing: 6) {
                    Text("Conectar ao Tucano")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    codeArea
                    if showsHint {
                        Text("No Tucano: Configurações › Pessoas › Conectar um relógio")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    Button {
                        Haptics.click()
                        editingServer = true
                    } label: {
                        Text("Trocar endereço")
                            .font(.system(size: 12, design: .rounded))
                            .underline()
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
            }
        }
        .sheet(isPresented: $editingServer) {
            VStack(spacing: 8) {
                Text("Endereço do Tucano")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                TextField("agents.mentorfy.io", text: $bindable.serverURLString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Pronto") {
                    editingServer = false
                    attempt += 1
                }
            }
            .nightInkRoot()
            .debugWristDown()
        }
        .task(id: attempt) { await model.pair() }
    }

    @ViewBuilder private var codeArea: some View {
        switch model.pairing.state {
        case .idle, .starting:
            ProgressView().padding(.vertical, 16)
        case .code(let code):
            codeText(code)
        case .limited(let code):
            VStack(spacing: 4) {
                Text("Muitas tentativas. Espere alguns minutos.")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                if let code {
                    codeText(code)
                } else {
                    retry("", button: "Tentar de novo")
                }
            }
        case .expired:
            retry("O código venceu", button: "Novo código")
        case .failed:
            retry("Não consegui conectar. Veja se o Wi-Fi está ligado.", button: "Tentar de novo")
        case .saveFailed:
            retry("Não consegui guardar a conexão. Tente de novo.", button: "Tentar de novo")
        }
    }

    private func codeText(_ code: String) -> some View {
        Text(code)
            .font(.system(size: 34, weight: .heavy, design: .monospaced))
            .tracking(2)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(.vertical, 6)
    }

    private func retry(_ message: String, button: String) -> some View {
        VStack(spacing: 6) {
            if !message.isEmpty {
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
            }
            Button {
                Haptics.click()
                attempt += 1
            } label: {
                Text(button)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .tucanoGlass()
            }
            .buttonStyle(.plain)
        }
    }
}
