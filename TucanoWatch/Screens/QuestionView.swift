import SwiftUI

struct QuestionView: View {
    let question: PendingQuestion
    @Environment(AppModel.self) private var model
    @State private var picked = Set<Int>()
    @State private var sending: Int?
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(question.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        ZStack {
            TintedBackground(tint: tint)
            ScrollView {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        AvatarView(definition: agent?.avatar, color: tint, state: .waiting, size: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(agent?.name ?? "Um agente") pergunta")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(NightInk.text(dim, tint))
                            Text(question.question)
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .fixedSize(horizontal: false, vertical: true)
                                .nightPrivate()
                        }
                        Spacer(minLength: 0)
                    }
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                        optionRow(index, option)
                    }
                    if question.multiple {
                        Button {
                            Haptics.click()
                            let labels = picked.sorted().map { question.options[$0].label }
                            Task { await model.answer(question, text: labels.joined(separator: ", ")) }
                        } label: {
                            Group {
                                if model.busy {
                                    ProgressView()
                                } else {
                                    Text("Responder")
                                }
                            }
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(dim ? NightInk.ember : Color.primary)
                            .background(Capsule().fill(dim ? Color.clear : Color.tucanoOrange))
                            .overlay { if dim { Capsule().strokeBorder(NightInk.ember, lineWidth: 1.5) } }
                        }
                        .buttonStyle(.plain)
                        .disabled(picked.isEmpty || model.busy)
                        .opacity(picked.isEmpty ? 0.4 : 1)
                    }
                    Color.clear.frame(height: 64) // room above the pinned mic
                }
                .padding(.horizontal, 4)
            }
        }
        .bottomDock {
            MicPill(title: "Fale a resposta") {
                model.startListening(.answer(questionId: question.id))
            }
            .disabled(model.busy)
        }
    }

    private func optionRow(_ index: Int, _ option: QuestionOption) -> some View {
        let selected = picked.contains(index)
        return Button {
            Haptics.click()
            if question.multiple {
                if selected { picked.remove(index) } else { picked.insert(index) }
            } else {
                sending = index
                Task { await model.answer(question, text: option.label) }
            }
        } label: {
            HStack(spacing: 8) {
                Group {
                    if sending == index, model.busy {
                        ProgressView()
                    } else {
                        let mark = Text(question.multiple && selected ? "✓" : "\(index + 1)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                        if dim && selected { mark.foregroundStyle(NightInk.black) } else { mark }
                    }
                }
                .frame(width: 22, height: 22)
                .background(Circle().fill(selected ? (dim ? NightInk.moon.opacity(0.8) : Color.tucanoGreen) : (dim ? NightInk.moon.opacity(0.13) : Color.white.opacity(0.18))))
                Text(option.label)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .nightPrivate()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 11)
            .tucanoGlass(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .disabled(model.busy)
    }
}
