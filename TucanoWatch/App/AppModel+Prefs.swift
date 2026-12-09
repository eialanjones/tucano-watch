import Foundation
import Observation

/// The notice preferences as the server holds them, with a copy on the watch for when there is no connection.
/// A change shows at once, is sent as a patch with only what changed, and goes back if the server refuses it.
@Observable @MainActor
final class NoticePrefsStore {
    enum State: Equatable {
        case idle
        case loading
        case saving
        /// No connection: what is shown is the last saved copy (or nothing yet).
        case offline
        /// The last save did not go through; the message is for the person.
        case failed(String)
    }

    private static let cacheKey = "prefs.cache"

    private(set) var prefs: WatchPrefs?
    var state: State = .idle

    @ObservationIgnored private var saveChain: Task<Void, Never>?
    @ObservationIgnored private var retryAction: (@MainActor () -> Void)?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey),
           let cached = try? JSONDecoder().decode(WatchPrefs.self, from: data) {
            prefs = cached
        }
    }

    // MARK: Reading

    /// The preferences to draw: the loaded ones, or the defaults while there is nothing yet.
    var current: AttentionPrefs { prefs?.prefs ?? AttentionPrefs() }

    /// The level a person really gets for a type: their own choice, else what the chosen preset says.
    func level(of type: NoticeType) -> NoticeLevel {
        current.types[type.rawValue] ?? current.preset.level(for: type)
    }

    /// How many notices of this type arrived this week, when the server said.
    func weekCount(of type: NoticeType) -> Int? { prefs?.weekCounts?[type.rawValue] }

    // MARK: Loading

    /// Reads the preferences from the server. Without a connection the saved copy stays on screen.
    func load(api: API?) async {
        #if DEBUG
        // Screenshot hook (`-prefsState offline|failed`): shows the status rows without breaking the network.
        switch UserDefaults.standard.string(forKey: "debug.prefsState") {
        case "offline": state = .offline; return
        case "failed": state = .failed("Não salvou. Toque pra tentar de novo."); return
        default: break
        }
        #endif
        if prefs == nil { state = .loading }
        guard let api else { state = .offline; return }
        do {
            let fresh = try await api.prefs()
            prefs = fresh
            cache(fresh)
            state = .idle
        } catch is CancellationError {
            if state == .loading { state = .idle }
        } catch {
            state = .offline
        }
    }

    // MARK: Saving

    /// Applies a change to the preferences at once and sends only what changed.
    func update(api: API?, _ change: @escaping @MainActor (inout AttentionPrefs) -> Void) {
        guard let before = prefs else { return }
        var after = before
        change(&after.prefs)
        guard after.prefs != before.prefs else { return }
        let patch = Self.patch(from: before.prefs, to: after.prefs)
        prefs = after
        retryAction = { [weak self] in self?.update(api: api, change) }
        enqueue(before: before, after: after) { try await api?.savePrefs(patch) }
    }

    /// Same, for this watch's own limits (receive here, loudest level).
    func setDevice(api: API?, _ change: @escaping @MainActor (inout DeviceAttention) -> Void) {
        guard let before = prefs else { return }
        var after = before
        var device = before.device ?? DeviceAttention()
        change(&device)
        guard device != (before.device ?? DeviceAttention()) else { return }
        after.device = device
        prefs = after
        retryAction = { [weak self] in self?.setDevice(api: api, change) }
        // Back at the defaults (receive on, no loudest level): the server drops this watch's override entirely.
        let isDefault = (device.watch ?? true) && device.max == nil && device.phone == nil
        enqueue(before: before, after: after) {
            try await api?.savePrefs(nil, device: isDefault ? nil : device, clearDevice: isDefault)
        }
    }

    /// "Toque pra tentar de novo": the change that did not save is made again.
    func retry() {
        guard case .failed = state, let action = retryAction else { return }
        action()
    }

    private func enqueue(before: WatchPrefs, after: WatchPrefs, send: @escaping @MainActor () async throws -> WatchPrefs?) {
        state = .saving
        let previous = saveChain
        saveChain = Task { [weak self] in
            await previous?.value
            do {
                guard let saved = try await send() else { throw APIError.offline }
                guard let self else { return }
                // Newer taps are already on screen; only adopt the server's copy when nothing newer is waiting.
                if self.prefs == after { self.prefs = saved }
                self.cache(self.prefs ?? saved)
                self.retryAction = nil
                self.state = .idle
            } catch {
                guard let self else { return }
                // Back to what it was, unless a newer change has already moved on.
                if self.prefs == after { self.prefs = before }
                self.state = Self.isOffline(error) ? .offline : .failed("Não salvou. Toque pra tentar de novo.")
                if Self.isOffline(error) { self.retryAction = nil }
            }
        }
    }

    private static func isOffline(_ error: Error) -> Bool {
        if case APIError.offline = error { return true }
        return error is URLError
    }

    private func cache(_ value: WatchPrefs) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.cacheKey)
        }
    }

    // MARK: Patch

    /// Only the fields that differ.
    private static func patch(from old: AttentionPrefs, to new: AttentionPrefs) -> PrefsPatch {
        var patch = PrefsPatch()
        if new.preset != old.preset { patch.preset = new.preset }
        if new.types != old.types { patch.types = new.types }
        if new.agents != old.agents { patch.agents = new.agents }
        if new.mutes != old.mutes { patch.mutes = new.mutes }
        if new.quiet != old.quiet {
            if let quiet = new.quiet { patch.quiet = quiet } else { patch.clearQuiet = true }
        }
        if new.presence != old.presence { patch.presence = new.presence }
        if new.batchMinutes != old.batchMinutes { patch.batchMinutes = new.batchMinutes }
        if new.channels != old.channels { patch.channels = new.channels }
        if new.sounds != old.sounds { patch.sounds = new.sounds }
        if new.digest != old.digest {
            if let digest = new.digest { patch.digest = digest } else { patch.clearDigest = true }
        }
        if new.escalateHours != old.escalateHours { patch.escalateHours = new.escalateHours }
        if new.dismissed != old.dismissed { patch.dismissed = new.dismissed }
        return patch
    }
}

// MARK: Presets

extension NoticePreset {
    /// Mirror of the server's PRESETS table (`src/shared/attention.ts`).
    func level(for type: NoticeType) -> NoticeLevel {
        switch self {
        case .everything:
            return .call
        case .needsMe:
            switch type {
            case .approvalRisk, .approval, .question, .reviewForMe, .deliveryForMe, .raisedHand, .failed,
                 .accountLimit, .directMessage, .mention, .doneMine:
                return .call
            case .taskSuggested, .goalAlert, .digest:
                return .quiet
            case .doneAuto, .routineResult, .unknown:
                return .off
            }
        case .focus:
            switch type {
            case .approvalRisk, .question, .raisedHand:
                return .call
            case .doneAuto, .routineResult, .unknown:
                return .off
            default:
                return .quiet
            }
        }
    }
}

extension NoticeLevel {
    var label: String {
        switch self {
        case .call: "Chamar"
        case .quiet: "Quieto"
        case .off: "Desligado"
        }
    }
}

extension NoticeType {
    /// Plain-language name, same words as the server's `typeLabel`.
    var label: String {
        switch self {
        case .approvalRisk: "Aprovação de risco"
        case .approval: "Aprovação"
        case .question: "Pergunta"
        case .reviewForMe: "Para você aprovar"
        case .deliveryForMe: "Entrega esperando você"
        case .taskSuggested: "Tarefa sugerida"
        case .raisedHand: "Agente chamou você"
        case .failed: "Deu errado"
        case .accountLimit: "Conta perto do limite"
        case .goalAlert: "Meta com sinal ruim"
        case .doneMine: "Terminou o que você pediu"
        case .doneAuto: "Terminou trabalho automático"
        case .routineResult: "Resultado de rotina"
        case .mention: "Menção"
        case .directMessage: "Mensagem direta"
        case .digest: "Resumo do dia"
        case .unknown: "Outro aviso"
        }
    }
}
