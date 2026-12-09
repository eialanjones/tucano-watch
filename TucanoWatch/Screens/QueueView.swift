import SwiftUI

struct QueueView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForestBackground(scene: ForestScene())
            ScrollView {
                VStack(spacing: 6) {
                    if model.waitingCount > 0 {
                        Text("Precisa de você · \(model.waitingCount)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .padding(.top, 4)
                    }
                    if model.waitingCount == 0 {
                        Text("Nada esperando você.")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(Color.secondary)
                            .padding(.top, 16)
                    } else if model.state?.needs != nil {
                        ForEach(model.needs) { need in
                            needRow(need)
                        }
                    } else {
                        ForEach(model.pending) { item in
                            row(item)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 30)
            }
            BackButton { model.screen = .home }
        }
    }

    @ViewBuilder private func needRow(_ need: WatchNeed) -> some View {
        if model.canOpen(need) {
            Button {
                Haptics.click()
                model.screen = model.screen(for: need)
            } label: {
                needCard(need)
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: 2) {
                needCard(need)
                Text("Abra no computador")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    private func needCard(_ need: WatchNeed) -> some View {
        let agent = model.agent(need.agentId)
        let risk = need.isRiskNeed
        let tint = risk ? Color.tucanoRisk : (agent?.tint ?? .tucanoOrange)
        return HStack(spacing: 8) {
            AvatarView(definition: agent?.avatar, color: tint, state: risk ? .blocked : .waiting, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(need.kindLabel)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(risk ? (dim ? NightInk.ember : Color.tucanoRisk) : NightInk.text(dim, tint))
                Text(need.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .nightPrivate()
                if let why = need.why, !why.isEmpty {
                    Text(why)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(Color.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .nightPrivate()
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .tucanoGlass(RoundedRectangle(cornerRadius: 18))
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
