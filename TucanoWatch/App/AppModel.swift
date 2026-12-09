import Foundation
import Observation
import WidgetKit

/// Where the replies already presented as an arrival are remembered.
let shownRepliesDefaultsKey = "arrival.shownReplies"

/// A message the person just handed over; Home celebrates it for a few seconds.
struct Delivery: Equatable, Sendable {
    let agentId: String?
    let at: Date
}

@Observable @MainActor
final class AppModel {
    static let shared = AppModel()
    static let defaultServer = "https://agents.mentorfy.io"
    private static let serverKey = "serverURL"

    var screen: Screen
    private(set) var state: WatchState?
    private(set) var connection: ConnectionStatus
    private(set) var notice: String?
    var busy = false
    // Consumption pages (swipe up from Home). Loaded only while one of them is visible; see AppModel+Usage.
    var usage: WatchUsage?
    var usageError = false
    var usageLoading = false
    var homePage: HomePage = .start
    var lastDelivery: Delivery?
    /// The voice recording in progress (lives here, not in the "Ouvindo" screen).
    var voice: VoiceCapture?
    /// When the Home forest should rustle: set by Home's delivery celebration.
    var homeRustle: Date?
    let pairing = Pairing()
    // Replies inbox, its toast and what the toast last saw (see AppModel+Replies).
    let replies = RepliesStore()
    /// The notice preferences as the server holds them (see AppModel+Prefs).
    let noticePrefs = NoticePrefsStore()
    var replyToast: WatchReplyItem?
    @ObservationIgnored var replyToastTask: Task<Void, Never>?
    @ObservationIgnored var lastLatestReply: (id: String?, at: Double)?
    /// What the person asked from this watch and where it stands (see AppModel+Asks).
    var asks: [WatchAsk] = []
    /// Keeps the app running after a spoken request (see AppModel+Hold).
    @ObservationIgnored let hold = HoldSession()
    @ObservationIgnored var slowNoticed = Set<String>()
    /// An answer that arrived while the person was busy: opens when they are back on Home (see AppModel+Arrival).
    @ObservationIgnored var deferredArrival: ArrivalPayload?
    @ObservationIgnored var announcedArrivals = Set<String>()
    /// Ids of the replies already presented as an arrival, newest last (kept across launches).
    @ObservationIgnored var shownReplies: [String] = UserDefaults.standard.stringArray(forKey: shownRepliesDefaultsKey) ?? []

    var serverURLString: String {
        didSet { UserDefaults.standard.set(serverURLString, forKey: Self.serverKey) }
    }

    private(set) var deviceKey: String?
    var pushToken: String?
    private var pollTask: Task<Void, Never>?
    private var refreshing = false
    private var noticeTask: Task<Void, Never>?
    /// Items decided or answered on this watch. Kept out of refreshed state until the server stops listing them.
    private var settledIDs = Set<String>()
    /// Ids of raised-hand, failure and goal needs the person marked "Ok, visto" (see AppModel+Attention).
    var seenNeedIDs = Set(UserDefaults.standard.stringArray(forKey: "attention.seenNeeds") ?? [])
    /// Set when the digest should start reading aloud as soon as its screen opens (the "Ouvir o resumo" button).
    var digestAutoListen = false
    private var pushUploadFailed = false
    private var pushRetried = false
    #if DEBUG
    private var debugScreenApplied = false
    #endif

    private init() {
        var key = Keychain.read()
        var server = UserDefaults.standard.string(forKey: Self.serverKey) ?? Self.defaultServer
        #if DEBUG
        // -server <url> -key <key>: a test server for this launch only (didSet doesn't run in init: nothing is saved).
        if let s = DebugLaunch.value("-server"), let k = DebugLaunch.value("-key") { server = s; key = k }
        #endif
        deviceKey = key
        serverURLString = server
        state = SharedStore.load()?.state
        connection = key == nil ? .unpaired : .loading
        screen = key == nil ? .connect : .home
    }

    var serverURL: URL? {
        var text = serverURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text), url.host != nil else { return nil }
        return url
    }

    var api: API? {
        guard let deviceKey, let serverURL else { return nil }
        return API(baseURL: serverURL, key: deviceKey)
    }

    // MARK: Derived

    var pending: [PendingItem] { state?.sortedPending ?? [] }
    func agent(_ id: String?) -> WatchAgent? { state?.agent(id) }
    var tuca: WatchAgent? { state?.tuca }

    func approval(_ id: String) -> PendingApproval? {
        for case .approval(let a) in state?.pending ?? [] where a.id == id { return a }
        return nil
    }

    func question(_ id: String) -> PendingQuestion? {
        for case .question(let q) in state?.pending ?? [] where q.id == id { return q }
        return nil
    }

    func screen(for item: PendingItem) -> Screen {
        switch item {
        case .approval(let a): .approval(a.id)
        case .question(let q): .question(q.id)
        case .skill(let k): .skill(k.id)
        case .unknown: .home
        }
    }

    // MARK: Navigation

    /// After finishing something: the next waiting item, or Home.
    func advance() {
        if state?.needs != nil {
            advanceAttention()
        } else if let first = pending.first {
            screen = screen(for: first)
        } else {
            screen = .home
        }
    }

    func openPending() {
        Haptics.click()
        if waitingCount > 1 {
            screen = .queue
        } else if state?.needs != nil {
            if let first = needs.first { screen = screen(for: first) }
        } else if let first = pending.first {
            screen = screen(for: first)
        }
    }

    func showNotice(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { notice = nil }
        }
    }

    // MARK: Refresh & polling

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() async {
        guard let api, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let fresh = try await api.state()
            connection = .online
            #if DEBUG
            let visible = DebugLaunch.injectingSampleNeeds(into: hidingSettled(in: fresh))
            #else
            let visible = hidingSettled(in: fresh)
            #endif
            if visible != state {
                state = visible
                SharedStore.save(visible)
                writeAttentionSnapshot()
                WidgetCenter.shared.reloadAllTimelines()
            }
            if screen == .offline { screen = .home }
            noticeNewReply(visible.replies)
            syncAsks(visible.asks)
            reconcileScreen()
            refreshAttention()
            #if DEBUG
            if !debugScreenApplied { debugScreenApplied = true; applyDebugScreen() }
            #endif
            if pushUploadFailed, !pushRetried {
                pushRetried = true
                await uploadPushToken()
            }
        } catch is CancellationError {
            return
        } catch APIError.unpaired {
            unpair()
        } catch {
            connection = .offline
            if state == nil { screen = .offline }
        }
    }

    /// Drops settled items from a fresh state. An id leaves the set once the server no longer lists it.
    private func hidingSettled(in fresh: WatchState) -> WatchState {
        settledIDs.formIntersection(Set(fresh.pending.map(\.id)).union((fresh.needs ?? []).map(\.settleKey)))
        let pending = fresh.pending.filter { !settledIDs.contains($0.id) }
        let needs = fresh.needs?.filter { !settledIDs.contains($0.settleKey) }
        return WatchState(me: fresh.me, agents: fresh.agents, pending: pending, replies: fresh.replies, needs: needs, asks: fresh.asks)
    }

    /// Leaves a decision/question screen whose item was resolved somewhere else.
    private func reconcileScreen() {
        switch screen {
        case .approval(let id) where approval(id) == nil: advance()
        case .question(let id) where question(id) == nil: advance()
        case .skill(let id) where skill(id) == nil: advance()
        default: break
        }
    }

    func retryConnection() async {
        connection = .loading
        screen = state == nil ? .offline : .home
        busy = true
        defer { busy = false }
        await refresh()
    }

    // MARK: Pairing

    func pair() async {
        guard let url = serverURL else {
            showNotice("Endereço inválido")
            Haptics.failure()
            return
        }
        guard let key = await pairing.run(api: API(baseURL: url, key: nil)) else { return }
        do {
            try Keychain.write(key)
        } catch {
            pairing.markSaveFailed()
            Haptics.failure()
            return
        }
        deviceKey = key
        connection = .loading
        screen = .home
        Haptics.success()
        await Push.requestAndRegister()
        await uploadPushToken()
        await refresh()
    }

    func unpair() {
        endHold()
        Keychain.delete()
        deviceKey = nil
        state = nil
        usage = nil
        replies.reset()
        replyToast = nil
        replyToastTask?.cancel()
        lastLatestReply = nil
        asks = []
        deferredArrival = nil
        SharedStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
        connection = .unpaired
        screen = .connect
    }

    // MARK: Push token

    func bootstrapPush() async {
        guard deviceKey != nil else { return }
        #if DEBUG
        if DebugLaunch.skipsPushPrompt { return }
        #endif
        await Push.requestAndRegister()
    }

    func receivePushToken(_ token: String) async {
        pushToken = token
        await uploadPushToken()
    }

    func uploadPushToken() async {
        guard let api, let pushToken else { return }
        #if DEBUG
        let env = "sandbox"
        #else
        let env = "production"
        #endif
        do {
            try await api.registerPush(PushRequest(token: pushToken, env: env, tz: TimeZone.current.identifier, locale: Locale.current.identifier))
            pushUploadFailed = false
        } catch {
            pushUploadFailed = true
        }
    }

    // MARK: Shared error handling

    /// Maps an API failure to the right screen or notice. `fallback` is where a voice flow returns on trouble.
    func handle(_ error: Error, fallback: Screen? = nil) {
        guard !(error is CancellationError) else { return }
        Haptics.failure()
        switch error as? APIError {
        case .unpaired:
            unpair()
        case .forbidden:
            showNotice("Você não pode decidir isso.")
            advance()
        case .decided(let by, let state):
            screen = .decided(DecidedInfo(by: by, state: state))
            Task { await refresh() }
        case .answered:
            screen = .decided(DecidedInfo(by: nil, state: "answered"))
            Task { await refresh() }
        case .rejected(let text):
            showNotice(text)
            if let fallback { screen = fallback }
        case .gone:
            showNotice("Já resolvido")
            advance()
            Task { await refresh() }
        case .hold:
            showNotice("Segure até encher pra aprovar")
        case .onlyInApp:
            showNotice("Abra no iPhone ou no computador")
        case .offline:
            connection = .offline
            if let fallback {
                showNotice("Sem conexão. Tente de novo.")
                screen = fallback
            } else {
                screen = .offline
            }
        default:
            showNotice("Não deu certo. Toque pra tentar de novo.")
            if let fallback { screen = fallback }
        }
    }

    /// Takes an item out of the queue at once and keeps it out until a refresh stops listing it.
    func settle(_ itemID: String) {
        settledIDs.insert(itemID)
        guard let current = state else { return }
        state = WatchState(me: current.me, agents: current.agents, pending: current.pending.filter { $0.id != itemID }, replies: current.replies, needs: current.needs?.filter { $0.settleKey != itemID }, asks: current.asks)
    }

    /// Applies a change to the replies summary at once (a reply read on the watch), and keeps the widgets in step.
    func updateReplySummary(_ change: (WatchRepliesSummary) -> WatchRepliesSummary) {
        guard let current = state else { return }
        let next = change(current.replies)
        guard next != current.replies else { return }
        let updated = WatchState(me: current.me, agents: current.agents, pending: current.pending, replies: next, needs: current.needs, asks: current.asks)
        state = updated
        SharedStore.save(updated)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
