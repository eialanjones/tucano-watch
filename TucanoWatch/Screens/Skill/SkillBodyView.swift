import SwiftUI

/// The whole new text of a proposed skill, in blocks, so the person can read it before deciding.
struct SkillBodyView: View {
    let skillId: String
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @State private var blocks: [WatchBlock]?
    @State private var failure: ReadFailure?
    @State private var metrics = ScrollMetrics()

    private var skill: PendingSkill? { model.skill(skillId) }
    private var agent: WatchAgent? { model.agent(skill?.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint, reading: true)
            if let blocks {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(skill?.title ?? "Skill nova")
                            .font(.system(size: settings.bigText ? 19 : 16, weight: .bold, design: .rounded))
                            .nightPrivate()
                        BlockList(blocks: blocks, size: settings.bigText ? 16 : 13)
                            .nightPrivate()
                        Color.clear.frame(height: 20)
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 34)
                }
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: ScrollMetrics.self) { ScrollMetrics($0) } action: { _, new in metrics = new }
                .overlay(alignment: .trailing) { ReadingProgress(value: metrics.progress) }
            } else if let failure {
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Text(failure == .gone ? "Essa skill não está mais esperando." : failure.message)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.center)
                    if failure != .gone {
                        ActionButton(title: "Tentar de novo", fill: .tucanoOrange) { Task { await load() } }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
            } else {
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    ProgressView()
                    Text("Abrindo a skill")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
            }
            BackButton { model.screen = .skill(skillId) }
        }
        .task { await load() }
    }

    private func load() async {
        guard let api = model.api else { failure = .other; return }
        failure = nil
        do {
            blocks = try await api.skill(id: skillId).blocks
        } catch is CancellationError {
            return
        } catch {
            failure = ReadFailure(error)
        }
    }
}

/// After approving: "<Agente> aprendeu", with a way to take it back.
struct SkillDoneView: View {
    let payload: SkillDonePayload
    @Environment(AppModel.self) private var model

    private var agent: WatchAgent? { model.agent(payload.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoGreen
        ZStack {
            TintedBackground(tint: tint, reading: true)
            VStack(spacing: 5) {
                Spacer(minLength: 0)
                AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 64)
                Text("\(agent?.name ?? "O agente") aprendeu")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                Text("“\(payload.title)” já vale a partir da próxima tarefa.")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true) // wraps instead of "já vale a pa…"
                HStack(spacing: 6) {
                    if payload.undo != nil {
                        ActionButton(title: "Desfazer", busy: model.busy) { Task { await model.undoSkill(payload) } }
                    }
                    ActionButton(title: "Ok", fill: .tucanoOrange) { model.advance() }
                        .handGestureShortcut(.primaryAction)
                }
                .padding(.top, 6)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
        }
    }
}
