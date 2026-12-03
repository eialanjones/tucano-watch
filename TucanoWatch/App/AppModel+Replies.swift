import Foundation
import Observation

/// The replies inbox as the watch holds it: the loaded rows, the filter, and what was opened in this pass.
/// The server is the source of truth; reading a reply flips it here at once and tells the server in the background.
@Observable @MainActor
final class RepliesStore {
    private(set) var items: [WatchReplyItem] = []
    /// A first load is running and there is nothing to show yet.
    private(set) var loading = false
    /// The first load failed and there is nothing to show.
    private(set) var failed = false
    private(set) var more = false
    private(set) var loadingMore = false
    private(set) var loaded = false
    /// Agent ids that have replies, and how many are unread, from the last load without a filter.
    private(set) var agentIds: [String] = []
    private(set) var unreadByAgent: [String: Int] = [:]
    /// Replies opened since the inbox was last loaded: "the next one" never offers these again.
    private(set) var opened: Set<String> = []
    /// Replies that were unread when opened in this pass (so the end of the last one can say "all caught up").
    private(set) var openedUnread: Set<String> = []
    /// Agent id the list is narrowed to; nil shows everyone.
    private(set) var filter: String?

    @ObservationIgnored private var token = 0
    /// Replies flipped to read here in the last 30 s: a reload that races the server keeps them read.
    @ObservationIgnored private var recentlyRead: [String: Date] = [:]

    // MARK: Derived

    /// Unread replies, oldest first: the order a briefing or a catch-up reads them in.
    var unreadOldestFirst: [WatchReplyItem] { items.filter(\.unread).sorted { $0.at < $1.at } }

    var unreadCount: Int { items.lazy.filter(\.unread).count }

    /// The next unread reply after `id`, oldest to newest, skipping the ones already opened in this pass.
    func nextUnread(after id: String) -> WatchReplyItem? {
        unreadOldestFirst.first { $0.id != id && !opened.contains($0.id) }
    }

    /// How many unread replies are still to go after `id`, including the next one.
    func remaining(after id: String) -> Int {
        unreadOldestFirst.filter { $0.id != id && !opened.contains($0.id) }.count
    }

    func unread(of agentId: String) -> Int { unreadByAgent[agentId] ?? 0 }

    // MARK: Loading

    /// Loads the first page again (every unread one, then the last 7 days). A load that fails keeps what is on screen.
    func loadFirst(api: API?) async {
        guard let api else { failed = items.isEmpty; return }
        token += 1
        let mine = token
        opened = []
        openedUnread = []
        if items.isEmpty { loading = true }
        failed = false
        do {
            let page = try await api.replies(before: nil, agentId: filter)
            guard mine == token else { return }
            let now = Date()
            recentlyRead = recentlyRead.filter { now.timeIntervalSince($0.value) < 30 }
            items = page.items.map { recentlyRead[$0.id] == nil ? $0 : $0.markedRead() }
            more = page.more
            loaded = true
            if filter == nil { rebuildAgents() }
        } catch is CancellationError {
            // A cancelled load (the page was left) leaves the list as it was.
        } catch {
            guard mine == token else { return }
            failed = items.isEmpty
        }
        if mine == token { loading = false }
    }

    /// Older read replies, after the last one on screen.
    func loadMore(api: API?) async {
        guard more, !loadingMore, let api else { return }
        let before = items.last(where: { !$0.unread })?.at ?? items.last?.at
        guard let before else { return }
        let mine = token
        loadingMore = true
        defer { loadingMore = false }
        do {
            let page = try await api.replies(before: before, agentId: filter)
            guard mine == token else { return }
            let known = Set(items.map(\.id))
            items += page.items.filter { !known.contains($0.id) }
            more = page.more
        } catch {
            // The "Ver mais antigas" button stays, so the person can try again.
        }
    }

    /// Narrows the list to one agent (nil: everyone) and loads it from the server.
    func setFilter(_ agentId: String?, api: API?) async {
        guard agentId != filter else { return }
        filter = agentId
        items = []
        more = false
        await loadFirst(api: api)
    }

    // MARK: Reading

    func noteOpened(_ id: String) {
        opened.insert(id)
    }

    /// Flips one reply to read, at once, and tells the server. Returns true when it was unread here.
    /// If the server refuses twice, the flag goes back to unread without a message and `onRevert` runs.
    @discardableResult
    func markRead(_ id: String, api: API?, onRevert: @escaping @MainActor @Sendable () -> Void = {}) -> Bool {
        opened.insert(id)
        recentlyRead[id] = Date()
        var flipped = false
        if let index = items.firstIndex(where: { $0.id == id }), items[index].unread {
            items[index] = items[index].markedRead()
            flipped = true
            openedUnread.insert(id)
            if let agent = items[index].agentId, let count = unreadByAgent[agent] {
                unreadByAgent[agent] = max(0, count - 1)
            }
        }
        if let api {
            let wasFlipped = flipped
            Task {
                if await sendRead(id, api: api) { return }
                revertRead(id, flipped: wasFlipped)
                onRevert()
            }
        }
        return flipped
    }

    /// Sends one read flag, retrying once after 2 s. False when both attempts failed.
    private func sendRead(_ id: String, api: API) async -> Bool {
        do {
            try await api.markReplyRead(id: id)
            return true
        } catch is CancellationError {
            return true
        } catch {}
        do {
            try await Task.sleep(for: .seconds(2))
            try await api.markReplyRead(id: id)
            return true
        } catch is CancellationError {
            return true
        } catch {
            return false
        }
    }

    /// Puts a reply back to unread after the server refused it.
    private func revertRead(_ id: String, flipped: Bool) {
        recentlyRead[id] = nil
        guard flipped, let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index] = items[index].markedUnread()
        openedUnread.remove(id)
        if let agent = items[index].agentId { unreadByAgent[agent, default: 0] += 1 }
    }

    /// Marks the replies up to the newest unread one as read. On failure the list comes back as it really was.
    func markAllRead(api: API?) async -> Bool {
        // Nothing unread on the watch: nothing to send.
        guard let upTo = items.filter(\.unread).map(\.at).max() else { return true }
        let before = items
        items = items.map { $0.markedRead() }
        unreadByAgent = unreadByAgent.mapValues { _ in 0 }
        guard let api else { items = before; rebuildAgents(); return false }
        do {
            _ = try await api.markAllRepliesRead(upTo: Int64(upTo))
            return true
        } catch {
            items = before
            rebuildAgents()
            return false
        }
    }

    func reset() {
        token += 1
        items = []
        loading = false
        failed = false
        more = false
        loaded = false
        agentIds = []
        unreadByAgent = [:]
        opened = []
        openedUnread = []
        recentlyRead = [:]
        filter = nil
    }

    private func rebuildAgents() {
        var seen = Set<String>()
        agentIds = items.compactMap { item in
            guard let id = item.agentId, seen.insert(id).inserted else { return nil }
            return id
        }
        var counts: [String: Int] = [:]
        for item in items where item.unread {
            if let id = item.agentId { counts[id, default: 0] += 1 }
        }
        unreadByAgent = counts
    }
}

extension AppModel {
    /// Opens a reply from the inbox and counts it as opened in this pass.
    func openReply(_ item: WatchReplyItem) {
        replies.noteOpened(item.id)
        openReply(ReplyPayload(id: item.id, agentId: item.agentId, preview: item.lead))
    }

    /// Marks a reply read here and on the server, and lowers the unread count at once.
    /// Works also for a reply the inbox has not loaded (toast, deep link, push): then the summary decides the count.
    func markReplyRead(_ id: String) {
        let local = replies.items.first { $0.id == id }
        let inItems = local != nil
        // Counted once: an unread reply loaded here, or, when not loaded, the one the summary calls latest.
        let counted = local?.unread ?? (state?.replies.latest?.id == id)
        let onRevert: @MainActor @Sendable () -> Void = { [weak self] in
            if counted { self?.restoreReplyCount() }
        }
        _ = replies.markRead(id, api: api, onRevert: onRevert)
        let next = replies.items.first { $0.unread }
        updateReplySummary { summary in
            let wasLatest = summary.latest?.id == id
            guard counted || wasLatest else { return summary }
            return WatchRepliesSummary(
                unread: counted ? max(0, summary.unread - 1) : summary.unread,
                // Not loaded here: the old latest stays, unless it is this reply (the next poll brings the real one).
                latest: wasLatest ? (inItems ? next : nil) : summary.latest
            )
        }
    }

    /// The server refused a read: the unread count goes back up by one.
    func restoreReplyCount() {
        updateReplySummary { WatchRepliesSummary(unread: $0.unread + 1, latest: $0.latest) }
    }

    func markAllRepliesRead() async {
        let done = await replies.markAllRead(api: api)
        if done {
            Haptics.success()
            updateReplySummary { _ in .empty }
        } else {
            Haptics.failure()
            showNotice("Não deu para marcar. Tente de novo.")
        }
    }

    /// Agents with unread replies, newest first, for the Home pill (at most what the loaded rows and the summary know).
    var unreadReplyAgents: [WatchAgent] {
        var ids: [String] = []
        if let id = state?.replies.latest?.agentId { ids.append(id) }
        for item in replies.items where item.unread {
            if let id = item.agentId, !ids.contains(id) { ids.append(id) }
        }
        return ids.compactMap { agent($0) }
    }

    func startBriefing() {
        Haptics.click()
        screen = .briefing
    }

    // MARK: Toast

    /// Shows the toast when a newer unread reply appeared during this session. Never on the first refresh, never over
    /// a screen where the person is talking or listening, and never moves the person anywhere by itself.
    func noticeNewReply(_ summary: WatchRepliesSummary) {
        let previous = lastLatestReply
        if let latest = summary.latest {
            lastLatestReply = (latest.id, max(latest.at, previous?.at ?? 0))
        } else if previous == nil {
            lastLatestReply = (nil, 0)
        }
        guard let previous, let latest = summary.latest, latest.id != previous.id, latest.at > previous.at else { return }
        switch screen {
        case .listen, .confirm, .readAloud, .briefing, .compose, .connect, .offline: return
        case .reply(let payload) where payload.id == latest.id: return
        default: break
        }
        replyToast = latest
        Haptics.click()
        replyToastTask?.cancel()
        replyToastTask = Task {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { replyToast = nil }
        }
    }

    /// The "Ler" button of the toast.
    func openReplyFromToast() {
        guard let item = replyToast else { return }
        replyToastTask?.cancel()
        replyToast = nil
        openReply(item)
    }

    // MARK: Widget link

    /// `tucano://replies` (the watch-face widget) opens the inbox.
    func open(url: URL) {
        guard url.scheme == "tucano", url.host() == "replies", deviceKey != nil else { return }
        homePage = .replies
        screen = .home
    }
}
