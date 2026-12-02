import Foundation
import Observation

/// Why a reply, a skill body or a voice could not be shown, in words a person understands.
enum ReadFailure: Equatable, Sendable {
    case gone, offline, busy, other

    init(_ error: Error) {
        switch error as? APIError {
        case .gone?, .server(404)?: self = .gone
        case .offline?: self = .offline
        case .rateLimited?: self = .busy
        default: self = .other
        }
    }

    var message: String {
        switch self {
        case .gone: "Essa resposta não está mais disponível."
        case .offline: "Sem conexão. Tente de novo."
        case .busy: "Muitos pedidos de uma vez. Espere um minuto."
        case .other: "Não consegui abrir agora. Tente de novo."
        }
    }
}

/// Replies already opened and where the person stopped reading, kept while the app runs.
@MainActor
enum ReplyCache {
    private static var replies: [String: WatchReply] = [:]
    private static var offsets: [String: Double] = [:]

    static func reply(_ id: String) -> WatchReply? { replies[id] }
    static func offset(_ id: String) -> Double { offsets[id] ?? 0 }

    static func store(_ reply: WatchReply) {
        if replies.count > 20 { replies.removeAll() }
        replies[reply.id] = reply
    }

    static func remember(offset: Double, for id: String) {
        if offsets.count > 40 { offsets.removeAll() }
        offsets[id] = offset
    }
}

/// Loads one full reply, from the cache when the person opened it before.
@Observable @MainActor
final class ReplyLoader {
    enum State: Equatable {
        case loading
        case ready(WatchReply)
        case failed(ReadFailure)
    }

    private(set) var state: State = .loading

    var reply: WatchReply? {
        if case .ready(let r) = state { return r }
        return nil
    }

    func load(id: String, api: API?) async {
        if let cached = ReplyCache.reply(id) {
            state = .ready(cached)
            return
        }
        guard let api else { state = .failed(.other); return }
        state = .loading
        do {
            let reply = try await api.reply(id: id)
            ReplyCache.store(reply)
            state = .ready(reply)
        } catch is CancellationError {
            return
        } catch {
            state = .failed(ReadFailure(error))
        }
    }
}

extension WatchReply {
    /// Items and headings after the lead: "+4 tópicos". Plain paragraphs count when there are no items.
    var extraTopics: Int {
        let topics = blocks.filter { $0.kind == .item || $0.kind == .heading }.count
        return topics > 0 ? topics : max(0, blocks.count - 1)
    }
}
