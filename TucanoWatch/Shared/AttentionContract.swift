import Foundation

/// One thing that needs the person, ranked by the server (`state.needs`). Mirrors the server's `WatchNeed`.
struct WatchNeed: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let type: NoticeType
    let agentId: String?
    let title: String
    var why: String?
    let at: Double // ms since 1970
    let rank: Int
    /// The id of the thing itself (approval, question, skill, delivery, task...), to open its screen.
    let ref: String
    let risk: Bool?
    var detail: String?
    let conversation: String?
    let conversationId: String?
    let noticeId: String?

    private enum CodingKeys: String, CodingKey {
        case id, type, agentId, title, why, at, rank, ref, risk, detail, conversation, conversationId, noticeId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = c.lossy(NoticeType.self, forKey: .type) ?? .unknown
        agentId = c.lossy(String.self, forKey: .agentId)
        title = c.lossy(String.self, forKey: .title) ?? ""
        why = c.lossy(String.self, forKey: .why)
        at = c.lossy(Double.self, forKey: .at) ?? 0
        rank = c.lossy(Int.self, forKey: .rank) ?? 0
        ref = c.lossy(String.self, forKey: .ref) ?? id
        risk = c.lossy(Bool.self, forKey: .risk)
        detail = c.lossy(String.self, forKey: .detail)
        conversation = c.lossy(String.self, forKey: .conversation)
        conversationId = c.lossy(String.self, forKey: .conversationId)
        noticeId = c.lossy(String.self, forKey: .noticeId)
    }
}

/// `POST tasks/:id`
struct TaskDecision: Codable, Hashable, Sendable {
    let decision: String // "accept" | "dismiss"
}

/// `POST deliveries/:id`
struct DeliveryDecision: Codable, Hashable, Sendable {
    let decision: String // "accepted" | "adjust"
    let note: String?
}

/// `GET notices/:id/why`
struct WhyResponse: Codable, Hashable, Sendable {
    let words: [String]
}
