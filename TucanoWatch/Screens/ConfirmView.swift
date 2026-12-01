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
        }
    }

    private var isRefusal: Bool {
        if case .refuse = confirm.action { return true }
        return false
    }

    var body: some View {
        let tint: Color = isRefusal ? .tucanoRisk : (agent?.tint ?? .tucanoOrange)
        ZStack {
            TintedBackground(tint: tint, tint2: .aurora2(agent))
            VStack(spacing: 8) {
                Text("Entendi")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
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
                Text("Toque pra cancelar")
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

    var body: some View {
        ZStack {
            TintedBackground(tint: .tucanoGreen, tint2: Color(red: 0.05, green: 0.25, blue: 0.15))
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(Color.tucanoGreen)
                    .symbolEffect(.bounce)
                Text(text)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.advance() }
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { model.advance() }
        }
    }
}
