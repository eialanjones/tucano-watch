import SwiftUI

/// An agent suggests a task. Two plain choices; double tap is the safe "Agora não".
struct TaskSuggestionView: View {
    let need: WatchNeed
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(need.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack(alignment: .topLeading) {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 5) {
                    AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 44)
                    Text("Sugestão de \(agent?.name ?? "um agente")")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, tint))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                    Text(need.title)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .nightPrivate()
                    if let why = need.why, !why.isEmpty {
                        Text(why)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .nightPrivate()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.bottom, 64) // room above the pinned buttons
            }
        }
        .bottomDock {
            HStack(spacing: 6) {
                Button {
                    Haptics.click()
                    Task { await model.decideSuggestedTask(need, accept: false) }
                } label: {
                    Text("Agora não")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .tucanoGlass()
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
                .handGestureShortcut(.primaryAction)
                Button {
                    Haptics.click()
                    Task { await model.decideSuggestedTask(need, accept: true) }
                } label: {
                    Group {
                        if model.busy {
                            ProgressView().tint(NightInk.text(dim, .white))
                        } else {
                            Text("Aceitar")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(dim ? NightInk.ember : .white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(dim ? NightInk.black : Color.tucanoGreen))
                    .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
            }
        }
    }
}
