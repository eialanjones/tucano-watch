import SwiftUI

/// An agent wants to create or change a skill (a way of working). Shows what changes in plain words;
/// approving and refusing go through the 3 s cancel window.
struct SkillView: View {
    let skill: PendingSkill
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings

    private static let shown = 5
    private var agent: WatchAgent? { model.agent(skill.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint, tint2: .aurora2(agent))
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    header(tint: tint)
                    if let reason = skill.reason, !reason.isEmpty { reasonBox(reason) }
                    changes
                    ActionButton(title: "Ler a skill inteira") { model.screen = .skillBody(skill.id) }
                    later
                    Color.clear.frame(height: 64) // room above the pinned buttons
                }
                .padding(.horizontal, 6)
            }
        }
        .overlay(alignment: .bottom) { dock }
    }

    // MARK: Pieces

    private func header(tint: Color) -> some View {
        VStack(spacing: 3) {
            AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 50)
            Text("\(agent?.name ?? "Um agente") \(skill.change == .new ? "quer criar uma skill" : "quer mudar a skill")")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .multilineTextAlignment(.center)
            Text(skill.title)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func reasonBox(_ reason: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Por quê")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
            Text(reason)
                .font(.system(size: settings.bigText ? 15 : 12, design: .rounded))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tucanoGlass(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder private var changes: some View {
        let steps = skill.steps
        if steps.added.isEmpty && steps.removed.isEmpty {
            Text("Nenhum passo mudou. Veja a skill inteira para conferir.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.secondary)
        } else {
            counts(steps)
            stepList(steps.added, mark: "+", color: .tucanoGreen)
            stepList(steps.removed, mark: "−", color: .tucanoRisk)
            if skill.change == .change, !steps.same.isEmpty {
                Text(sameLine(steps.same))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func counts(_ steps: SkillSteps) -> some View {
        HStack(spacing: 10) {
            if skill.change == .new {
                count("\(steps.added.count) \(steps.added.count == 1 ? "passo" : "passos")", .tucanoGreen)
            } else {
                if !steps.added.isEmpty { count("\(steps.added.count) \(steps.added.count == 1 ? "entra" : "entram")", .tucanoGreen) }
                if !steps.removed.isEmpty { count("\(steps.removed.count) \(steps.removed.count == 1 ? "sai" : "saem")", .tucanoRisk) }
                if !steps.same.isEmpty { count("\(steps.same.count) \(steps.same.count == 1 ? "fica" : "ficam")", .secondary) }
            }
        }
    }

    private func count(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(color)
    }

    private func stepList(_ titles: [String], mark: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(titles.prefix(Self.shown).enumerated()), id: \.offset) { _, title in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(mark)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(color)
                        .frame(width: 12)
                    Text(title)
                        .font(.system(size: settings.bigText ? 15 : 12, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if titles.count > Self.shown {
                Text("e mais \(titles.count - Self.shown)")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 18)
            }
        }
    }

    private func sameLine(_ titles: [String]) -> String {
        if titles.count <= 2 { return "Ficam iguais: " + titles.joined(separator: " e ") }
        return "\(titles.count) passos ficam iguais"
    }

    // MARK: Dock

    /// Only the decision stays pinned; the quieter ways out sit at the end of the text.
    private var dock: some View {
        HStack(spacing: 6) {
            ActionButton(title: "Recusar") {
                model.screen = .confirm(VoiceConfirm(word: "Recusar", action: .refuseSkill(skill.id)))
            }
            ActionButton(title: "Aprovar", fill: .tucanoGreen) {
                model.screen = .confirm(VoiceConfirm(word: "Aprovar", action: .approveSkill(skill.id)))
            }
            .handGestureShortcut(.primaryAction)
        }
        .padding(.horizontal, 4)
        .padding(.top, 18)
        .padding(.bottom, 2)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .center))
        .ignoresSafeArea(edges: .bottom)
    }

    private var later: some View {
        VStack(spacing: 0) {
            quiet("ou diga “aprova”") { model.startListening(.skill(id: skill.id)) }
            quiet("Deixar para depois") { model.screen = model.pending.count > 1 ? .queue : .home }
        }
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
