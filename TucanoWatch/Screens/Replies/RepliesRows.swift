import SwiftUI

/// One reply in the inbox: avatar, agent and time, the first sentence, and small tags. Unread ones are brighter
/// and carry an orange dot.
struct ReplyRow: View {
    let item: WatchReplyItem
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.isLuminanceReduced) private var dim

    private var agent: WatchAgent? { model.agent(item.agentId) }

    var body: some View {
        let tint = agent?.tint ?? .tucanoOrange
        Button { model.openReply(item) } label: {
            HStack(alignment: .top, spacing: 8) {
                AvatarView(definition: agent?.avatar, color: tint, state: .done, mood: .happy, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if item.unread {
                            Circle()
                                .fill(Color.tucanoOrange)
                                .frame(width: 7, height: 7)
                                .shadow(color: dim ? .clear : Color.tucanoOrange.opacity(0.8), radius: dim ? 0 : 3)
                        }
                        Text(agent?.name ?? "Agente")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(NightInk.text(dim, tint))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(item.timeText)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Text(item.lead)
                        .font(.system(size: settings.bigText ? 14 : 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(NightInk.text(dim, item.unread ? Color.white.opacity(0.9) : Color.white.opacity(0.55)))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .nightPrivate()
                    HStack(spacing: 4) {
                        if item.routine { tag("Rotina", fill: dim ? .clear : Color.purple.opacity(0.28), text: NightInk.text(dim, Color(red: 0.8, green: 0.71, blue: 1))) }
                        tag("\(item.minutes) min", fill: dim ? .clear : Color.white.opacity(0.1), text: NightInk.text(dim, Color.white.opacity(0.65)))
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(item.unread ? "Resposta nova" : "Já lida")
    }

    private func tag(_ text: String, fill: Color, text color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .heavy, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(fill))
    }
}

/// "N novas desde 08:40" with the agents' faces, then listen or read. When nothing is new: a calm green note.
struct CatchUpCard: View {
    let store: RepliesStore
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        let unread = store.unreadOldestFirst
        if let oldest = unread.first {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    HStack(spacing: -6) {
                        ForEach(Array(agents(of: unread).prefix(4))) { agent in
                            AvatarView(definition: agent.avatar, color: agent.tint, state: .done, mood: .happy, size: 20)
                        }
                    }
                    Text(unread.count == 1 ? "1 nova \(oldest.sinceText)" : "\(unread.count) novas \(oldest.sinceText)")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                HStack(spacing: 6) {
                    if model.canSpeak {
                        ActionButton(title: "Ouvir as \(unread.count)", fill: .tucanoOrange, ember: true, height: 36) { model.startBriefing() }
                    }
                    ActionButton(title: "Ler", fill: model.canSpeak ? nil : .tucanoOrange, height: 36) { model.openReply(oldest) }
                }
            }
            .padding(10)
            .tucanoGlass(RoundedRectangle(cornerRadius: 20))
        } else {
            HStack(spacing: 10) {
                AvatarView(definition: model.tuca?.avatar, color: model.tuca?.tint ?? .tucanoGreen, state: .done, mood: .happy, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Tudo em dia")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                    Text(upToDateLine)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 20).fill(dim ? NightInk.black : Color.tucanoGreen.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(NightInk.line(dim, Color.tucanoGreen.opacity(0.3)), lineWidth: 1))
        }
    }

    private var upToDateLine: String {
        guard let newest = store.items.max(by: { $0.at < $1.at }) else { return "Nada novo por aqui." }
        return "Nada novo \(newest.sinceText). As de antes continuam aqui."
    }

    private func agents(of items: [WatchReplyItem]) -> [WatchAgent] {
        var seen = Set<String>()
        return items.compactMap { item in
            guard let id = item.agentId, seen.insert(id).inserted else { return nil }
            return model.agent(id)
        }
    }
}

/// "Todos" and one face per agent, with a small orange count of what is unread. Tapping a face narrows the
/// list to that agent; tapping it again (or "Todos") clears it.
struct AgentFilterStrip: View {
    let store: RepliesStore
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button { choose(nil) } label: {
                    Text("Todos")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 11)
                        .frame(height: 34)
                        .overlay(Capsule().stroke(NightInk.line(dim, Color.tucanoOrange, 0.6), lineWidth: store.filter == nil ? 2 : 0))
                        .opacity(store.filter == nil ? 1 : 0.5)
                        .contentShape(Capsule())
                        .tucanoGlass()
                }
                .buttonStyle(.plain)
                ForEach(store.agentIds.compactMap { model.agent($0) }) { agent in
                    chip(agent)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
        }
    }

    private func chip(_ agent: WatchAgent) -> some View {
        let selected = store.filter == agent.id
        let count = store.unread(of: agent.id)
        return Button { choose(selected ? nil : agent.id) } label: {
            AvatarView(definition: agent.avatar, color: agent.tint, state: .done, mood: .happy, size: 30)
                .frame(width: 34, height: 34)
                .overlay(Circle().stroke(NightInk.line(dim, agent.tint, 0.6), lineWidth: selected ? 2 : 0))
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(dim ? NightInk.black : Color(red: 0.16, green: 0.07, blue: 0.01))
                            .padding(.horizontal, 4)
                            .frame(minWidth: 15, minHeight: 15)
                            .background(Capsule().fill(Color.tucanoOrange))
                            .offset(x: 4, y: -3)
                    }
                }
                .opacity(store.filter == nil || selected ? 1 : 0.45)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(agent.name + (count > 0 ? ", \(count) novas" : ""))
    }

    private func choose(_ id: String?) {
        Haptics.click()
        Task { await store.setFilter(id, api: model.api) }
    }
}
