import SwiftUI

struct ComposeView: View {
    @Environment(AppModel.self) private var model
    @State private var text: String
    @State private var agentId: String?

    init(draft: String, agentId: String?) {
        _text = State(initialValue: draft)
        _agentId = State(initialValue: agentId)
    }

    private var selected: WatchAgent? { model.agent(agentId) ?? model.tuca }
    private var tint: Color { selected?.tint ?? .tucanoOrange }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint, tint2: .aurora2(selected))
            ScrollView {
                VStack(spacing: 8) {
                    TextField("Escreva ou dite…", text: $text, axis: .vertical)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .lineLimit(1...4)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(model.state?.agents ?? []) { agent in
                                Button {
                                    Haptics.click()
                                    agentId = agent.id
                                } label: {
                                    AvatarView(definition: agent.avatar, color: agent.tint, state: .idle, size: 34)
                                        .padding(4)
                                        .overlay(Circle().stroke(.white, lineWidth: agent.id == selected?.id ? 2 : 0))
                                }
                                .buttonStyle(.plain)
                                .disabled(model.busy)
                                .accessibilityLabel(agent.name)
                            }
                        }
                    }
                    .frame(height: 46)
                    Text("Para \(selected?.name ?? "Tuca")")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button {
                        send()
                    } label: {
                        Group {
                            if model.busy {
                                ProgressView()
                            } else {
                                Text("Enviar")
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(.black)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Capsule().fill(Color.tucanoOrange))
                    }
                    .buttonStyle(.plain)
                    .disabled(trimmed.isEmpty || model.busy)
                    .opacity(trimmed.isEmpty ? 0.4 : 1)
                }
                .padding(.horizontal, 6)
                .padding(.top, 32)
            }
            BackButton { model.screen = .home }
        }
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func send() {
        Haptics.click()
        let target = selected?.handle == "tuca" ? nil : selected?.id
        Task { await model.say(trimmed, agentId: target) }
    }
}
