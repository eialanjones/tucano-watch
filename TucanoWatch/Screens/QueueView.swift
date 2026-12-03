import SwiftUI

struct QueueView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForestBackground(scene: ForestScene())
            ScrollView {
                VStack(spacing: 6) {
                    Text("\(model.pending.count) esperando você")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .padding(.top, 4)
                    ForEach(model.pending) { item in
                        row(item)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 30)
            }
            BackButton { model.screen = .home }
        }
    }

    private func row(_ item: PendingItem) -> some View {
        let agent = model.agent(item.agentId)
        let tint = item.isRisk ? Color.tucanoRisk : (agent?.tint ?? .tucanoOrange)
        return Button {
            Haptics.click()
            model.screen = model.screen(for: item)
        } label: {
            HStack(spacing: 8) {
                AvatarView(definition: agent?.avatar, color: tint, state: item.isRisk ? .blocked : .waiting, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    if item.isRisk {
                        Text("Alto risco")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(dim ? NightInk.ember : Color.tucanoRisk)
                    } else if case .skill = item {
                        Text("Skill")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(NightInk.text(dim, tint))
                    }
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .nightPrivate()
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .tucanoGlass(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    }
}
