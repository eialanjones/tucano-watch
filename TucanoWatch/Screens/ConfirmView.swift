import SwiftUI

/// The 3 s window after a voice decision: shows what was understood, tap anywhere to cancel.
struct ConfirmView: View {
    let confirm: VoiceConfirm
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    private var agent: WatchAgent? {
        switch confirm.action {
        case .approve(let id), .refuse(let id): model.agent(model.approval(id)?.agentId)
        case .answer(let id, _): model.agent(model.question(id)?.agentId)
        case .approveSkill(let id), .refuseSkill(let id): model.agent(model.skill(id)?.agentId)
        case .acceptDelivery(let id), .sendBack(let id, _), .acceptTask(let id), .dismissTask(let id):
            model.agent(model.need(id)?.agentId)
        }
    }

    private var isRefusal: Bool {
        switch confirm.action {
        case .refuse, .refuseSkill, .dismissTask: true
        default: false
        }
    }

    /// What the top line says: "Entendi", or the skill being decided.
    private var heading: String {
        switch confirm.action {
        case .approveSkill(let id), .refuseSkill(let id): model.skill(id)?.title ?? "Skill nova"
        default: "Entendi"
        }
    }

    var body: some View {
        let tint: Color = isRefusal ? .tucanoRisk : (agent?.tint ?? .tucanoOrange)
        ZStack {
            TintedBackground(tint: tint)
            VStack(spacing: 8) {
                Text(heading)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .nightPrivate()
                    .minimumScaleFactor(0.7)
                ZStack {
                    CountdownRing(tint: tint, lineWidth: 4)
                    Text(confirm.word)
                        .font(.system(size: confirm.word.count > 8 ? 14 : 24, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.6)
                        .padding(14)
                }
                .frame(width: 112, height: 112)
                Text("Toque para cancelar")
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.cancelConfirm(confirm) }
        .onChange(of: phase) { _, new in
            // Leaving the app (wrist down, another app up) cancels the window: nothing is sent unseen.
            if new != .active { model.cancelConfirm(confirm) }
        }
        .task {
            try? await Task.sleep(for: .seconds(cancelWindow))
            if !Task.isCancelled { await model.runConfirm(confirm) }
        }
    }
}

struct SuccessView: View {
    let text: String
    @Environment(AppModel.self) private var model
    /// Set when the screen shows, so the fireflies rise right then.
    @State private var burst: Date?
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ZStack {
            ForestBackground(scene: ForestScene(light: dim ? nil : .tucanoGreen, burst: dim ? nil : burst))
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(dim ? NightInk.moon.opacity(0.9) : Color.tucanoGreen)
                    .symbolEffect(.bounce)
                Text(text)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.advance() }
        .onAppear { burst = Date() }
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { model.advance() }
        }
    }
}
