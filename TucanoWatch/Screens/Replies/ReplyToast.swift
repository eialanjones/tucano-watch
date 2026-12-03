import SwiftUI

/// A small card that drops from the top when a new reply arrives while the app is open. It never moves the
/// person anywhere by itself: "Ler" opens the reply, otherwise it goes away on its own.
struct ReplyToast: View {
    let item: WatchReplyItem
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        let agent = model.agent(item.agentId)
        let tint = agent?.tint ?? .tucanoOrange
        HStack(spacing: 8) {
            AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(agent?.name ?? "Um agente") respondeu")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                Text(item.lead)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .nightPrivate()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                model.openReplyFromToast()
            } label: {
                Text("Ler")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(dim ? NightInk.ember : Color.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(dim ? NightInk.black : Color.tucanoOrange))
                    .overlay { if dim { Capsule().stroke(NightInk.ember, lineWidth: 1) } }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
        .padding(.leading, 7)
        .padding(.trailing, 6)
        .tucanoGlass(RoundedRectangle(cornerRadius: 22), tint: tint.opacity(0.25))
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }
}
