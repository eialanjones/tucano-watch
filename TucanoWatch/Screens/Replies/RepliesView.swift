import SwiftUI

/// The inbox: every reply the agents finished for the person, the new ones first. A page of the Home deck.
struct RepliesView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmAll = false
    @Environment(\.isLuminanceReduced) private var dim

    private var store: RepliesStore { model.replies }

    var body: some View {
        ZStack {
            content
        }
        .containerBackground(.clear, for: .tabView)
        .confirmationDialog("Marcar todas como lidas?", isPresented: $confirmAll, titleVisibility: .visible) {
            Button("Marcar todas") { Task { await model.markAllRepliesRead() } }
            Button("Cancelar", role: .cancel) {}
        }
        // Opening the page always shows the whole inbox; the filter only narrows it while it stays on screen.
        .task { await store.setFilter(nil, api: model.api) }
    }

    /// Full-screen states apply only to the unfiltered inbox. A filtered one keeps the strip on screen.
    @ViewBuilder private var content: some View {
        if store.filter == nil && store.loading && store.items.isEmpty {
            centered {
                ProgressView()
                Text("Abrindo as respostas")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
        } else if store.filter == nil && store.failed && store.items.isEmpty {
            centered {
                AvatarView(definition: model.tuca?.avatar, color: model.tuca?.tint ?? .tucanoOrange, state: .idle, size: 44)
                Text("Não deu para abrir as respostas.")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                ActionButton(title: "Tentar de novo", fill: .tucanoOrange) {
                    Task { await store.loadFirst(api: model.api) }
                }
            }
        } else if store.filter == nil && store.loaded && store.items.isEmpty {
            centered {
                AvatarView(definition: model.tuca?.avatar, color: model.tuca?.tint ?? .tucanoOrange, state: .idle, mood: .happy, size: 52)
                Text("As respostas dos agentes aparecem aqui por 7 dias.")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
            }
        } else {
            list
        }
    }

    /// What the list body shows in place of rows: loading, failure or an empty agent, under the strip.
    @ViewBuilder private var filteredState: some View {
        if store.loading {
            VStack(spacing: 8) {
                ProgressView()
                Text("Abrindo as respostas")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
        } else if store.failed {
            VStack(spacing: 8) {
                Text("Não deu para abrir as respostas.")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                ActionButton(title: "Tentar de novo", fill: .tucanoOrange) {
                    Task { await store.loadFirst(api: model.api) }
                }
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
        } else if store.filter != nil {
            Text("Nenhuma resposta desse agente.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        }
    }

    private func centered<Inner: View>(@ViewBuilder _ content: () -> Inner) -> some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            content()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
    }

    // MARK: List

    private var list: some View {
        List {
            Text("Respostas")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .padding(.top, 10)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 2, trailing: 4))
            if store.filter == nil {
                CatchUpCard(store: store)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 2, leading: 2, bottom: 6, trailing: 2))
            }
            if store.agentIds.count > 1 {
                AgentFilterStrip(store: store)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
            }
            if store.items.isEmpty {
                filteredState
            }
            ForEach(groups, id: \.title) { group in
                Section {
                    ForEach(group.items) { item in row(item) }
                } header: {
                    Text(group.title)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                }
            }
            footer
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder private func row(_ item: WatchReplyItem) -> some View {
        ReplyRow(item: item)
            .padding(.vertical, 4)
            .listRowBackground(
                RoundedRectangle(cornerRadius: 18)
                    .fill(dim ? Color.clear : Color.white.opacity(item.unread ? 0.1 : 0.05))
                    .padding(.vertical, 2)
            )
            .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if item.unread {
                    Button("Lida") {
                        Haptics.click()
                        model.markReplyRead(item.id)
                    }
                    .tint(dim ? NightInk.moon.opacity(0.3) : Color.blue)
                }
            }
    }

    @ViewBuilder private var footer: some View {
        if store.filter == nil, store.unreadCount > 0 {
            ActionButton(title: "Marcar todas como lidas") { confirmAll = true }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 2, bottom: 2, trailing: 2))
        }
        if store.more {
            ActionButton(title: "Ver mais antigas", busy: store.loadingMore) { Task { await store.loadMore(api: model.api) } }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2))
        }
        Text("As respostas ficam aqui por 7 dias.")
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
    }

    // MARK: Groups

    private struct ReplyGroup: Equatable {
        let title: String
        let items: [WatchReplyItem]
    }

    /// "Novas · N", then the read ones by day. Every group is newest first.
    private var groups: [ReplyGroup] {
        let newest = { (a: WatchReplyItem, b: WatchReplyItem) in a.at > b.at }
        let unread = store.items.filter(\.unread).sorted(by: newest)
        let read = store.items.filter { !$0.unread }
        let calendar = Calendar.current
        let today = read.filter { calendar.isDateInToday($0.date) }.sorted(by: newest)
        let yesterday = read.filter { calendar.isDateInYesterday($0.date) }.sorted(by: newest)
        let before = read.filter { !calendar.isDateInToday($0.date) && !calendar.isDateInYesterday($0.date) }.sorted(by: newest)
        return [
            ReplyGroup(title: "Novas · \(unread.count)", items: unread),
            ReplyGroup(title: "Hoje", items: today),
            ReplyGroup(title: "Ontem", items: yesterday),
            ReplyGroup(title: "Antes", items: before),
        ].filter { !$0.items.isEmpty }
    }
}
