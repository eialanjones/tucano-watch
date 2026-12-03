import SwiftUI

/// At the end of a reply: the next new one to read ("PRÓXIMA NOVA · FALTAM 3"), or a calm note when all new
/// ones were read in this pass.
struct NextReplyCard: View {
    let replyId: String
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var store: RepliesStore { model.replies }

    var body: some View {
        if let next = store.nextUnread(after: replyId) {
            card(next)
        } else if !store.openedUnread.isEmpty {
            Text("Você leu todas as novas")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(NightInk.text(dim, Color.tucanoGreen))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 16).fill(dim ? NightInk.black : Color.tucanoGreen.opacity(0.14)))
                .padding(.top, 8)
        }
    }

    private func card(_ next: WatchReplyItem) -> some View {
        let agent = model.agent(next.agentId)
        let left = store.remaining(after: replyId)
        return VStack(alignment: .leading, spacing: 6) {
            Text("PRÓXIMA NOVA · FALTAM \(left)")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                AvatarView(definition: agent?.avatar, color: agent?.tint ?? .tucanoOrange, state: .done, mood: .happy, size: 26)
                Text("\(agent?.name ?? "Agente") · \(next.timeText)")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .lineLimit(1)
            }
            Text(next.lead)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .nightPrivate()
            ActionButton(title: "Próxima", fill: .tucanoOrange, height: 36) { model.openReply(next) }
        }
        .padding(10)
        .tucanoGlass(RoundedRectangle(cornerRadius: 20))
        .padding(.top, 8)
    }
}
