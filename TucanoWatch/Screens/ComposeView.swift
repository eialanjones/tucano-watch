import SwiftUI

struct ComposeView: View {
    @Environment(AppModel.self) private var model
    @State private var text: String
    @State private var agentId: String?
    /// The reply this text answers, so a send stays in its thread.
    private let replyTo: String?
    @Environment(\.isLuminanceReduced) private var dim

    init(draft: String, agentId: String?, replyTo: String? = nil) {
        _text = State(initialValue: draft)
        _agentId = State(initialValue: agentId)
        self.replyTo = replyTo
    }

    private var selected: WatchAgent? { model.agent(agentId) ?? model.tuca }
    private var tint: Color { selected?.tint ?? .tucanoOrange }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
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
                                        .overlay(Circle().stroke(dim ? NightInk.moon : .white, lineWidth: agent.id == selected?.id ? 2 : 0))
                                }
                                .buttonStyle(.plain)
                                .disabled(model.busy)
                                .accessibilityLabel(agent.name)
                            }
                        }
                    }
                    .frame(height: 46)
                    // Room for the pinned Enviar, so the last line can scroll above it.
                    Color.clear.frame(height: 56)
                }
                .padding(.horizontal, 6)
                .padding(.top, 32)
            }
            BackButton { model.screen = .home }
        }
        .bottomDock { sendButton }
    }

    private var sendButton: some View {
        Button {
            send()
        } label: {
            Group {
                if model.busy {
                    ProgressView()
                } else {
                    // Says who it goes to, so the chosen avatar needs no extra line under the row.
                    Text(sendTitle)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(dim ? NightInk.ember : .black)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Capsule().fill(dim ? Color.clear : Color.tucanoOrange))
            .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
        }
        .buttonStyle(.plain)
        .disabled(trimmed.isEmpty || model.busy)
        .opacity(trimmed.isEmpty ? 0.4 : 1)
    }

    /// Names who it goes to; a long name would be cut on small watches, so then it is just "Enviar".
    private var sendTitle: String {
        let name = selected?.name ?? "Tuca"
        return name.count > 12 ? "Enviar" : "Enviar para \(name)"
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func send() {
        Haptics.click()
        let target = selected?.handle == "tuca" ? nil : selected?.id
        Task { await model.say(trimmed, agentId: target, replyTo: replyTo) }
    }
}
