import SwiftUI

struct ListenView: View {
    let intent: ListenIntent
    @Environment(AppModel.self) private var model
    @State private var recorder = Recorder()
    @State private var writing = false

    private var agent: WatchAgent? {
        switch intent {
        case .command(let id): model.agent(id)
        case .decide(let id): model.agent(model.approval(id)?.agentId)
        case .answer(let id): model.agent(model.question(id)?.agentId)
        case .skill(let id): model.agent(model.skill(id)?.agentId)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: agent?.tint ?? .tucanoOrange, tint2: .aurora2(agent))
            VStack(spacing: 6) {
                Spacer(minLength: 0)
                Orb(level: recorder.level, listening: !writing)
                    .frame(width: 110, height: 110)
                Text(writing ? "Escrevendo…" : "Ouvindo…")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                if !writing {
                    Text("Toque pra enviar")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !writing else { return }
                Haptics.stop()
                recorder.stop()
            }
            BackButton {
                recorder.stop(discard: true)
                model.screen = model.origin(of: intent)
            }
        }
        .task { await run() }
    }

    private func run() async {
        Haptics.start()
        let audio = await recorder.record()
        if Task.isCancelled || recorder.discarded { return }
        writing = true
        Haptics.stop()
        await model.processVoice(audio, intent: intent, micDenied: recorder.permissionDenied, silent: recorder.heardNothing)
    }
}
