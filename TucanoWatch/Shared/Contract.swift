import Foundation

// The wire contract with the Tucano server (`/api/watch/*`, `/pair/watch/*`).
// Source of truth: the "Contrato JSON" in the approved plan. Do not rename fields.

struct AvatarDefinition: Codable, Hashable, Sendable {
    struct Body: Codable, Hashable, Sendable { let path: String }
    struct Eyes: Codable, Hashable, Sendable {
        let x: Double
        let y: Double
        let spacing: Double
        let scale: Double
    }
    let version: Int
    let id: String
    let name: String
    let body: Body
    let eyes: Eyes
}

struct WatchAgent: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let handle: String
    let color: String // "#rrggbb"
    let avatar: AvatarDefinition?
    let working: Bool
    /// The agent has its own voice on the server. An older server (or cached state) omits it: false.
    let voice: Bool
}

extension WatchAgent {
    private enum CodingKeys: String, CodingKey { case id, name, handle, color, avatar, working, voice }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        handle = try c.decode(String.self, forKey: .handle)
        color = try c.decode(String.self, forKey: .color)
        avatar = try c.decodeIfPresent(AvatarDefinition.self, forKey: .avatar)
        working = try c.decode(Bool.self, forKey: .working)
        voice = try c.decodeIfPresent(Bool.self, forKey: .voice) ?? false
    }
}

enum ApprovalKind: String, Codable, Sendable {
    case normal, risk, paste, account
}

struct PendingApproval: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let agentId: String
    let kind: ApprovalKind
    let title: String
    let why: String?
    let command: String?
    let conversation: String
    let at: Double // ms since 1970
}

struct QuestionOption: Codable, Hashable, Sendable {
    let label: String
    let recommended: Bool?
}

struct PendingQuestion: Codable, Identifiable, Hashable, Sendable {
    let id: String // the asking message's id
    let agentId: String
    let question: String
    let multiple: Bool
    let options: [QuestionOption]
    let conversation: String
    let at: Double
}

enum PendingItem: Codable, Identifiable, Hashable, Sendable {
    case approval(PendingApproval)
    case question(PendingQuestion)
    case skill(PendingSkill)
    /// A type this build does not know yet. Kept (never thrown on) so one new item cannot break the whole state.
    case unknown(String)

    var id: String {
        switch self {
        case .approval(let a): "a:" + a.id
        case .question(let q): "q:" + q.id
        case .skill(let s): "s:" + s.id
        case .unknown(let type): "u:" + type
        }
    }

    /// Nil for a skill proposal that no agent made.
    var agentId: String? {
        switch self {
        case .approval(let a): a.agentId
        case .question(let q): q.agentId
        case .skill(let s): s.agentId
        case .unknown: nil
        }
    }

    private enum CodingKeys: String, CodingKey { case type }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
        switch type {
        case "approval": self = .approval(try PendingApproval(from: decoder))
        case "question": self = .question(try PendingQuestion(from: decoder))
        case "skill": self = .skill(try PendingSkill(from: decoder))
        default: self = .unknown(type)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .approval(let a): try c.encode("approval", forKey: .type); try a.encode(to: encoder)
        case .question(let q): try c.encode("question", forKey: .type); try q.encode(to: encoder)
        case .skill(let s): try c.encode("skill", forKey: .type); try s.encode(to: encoder)
        case .unknown(let type): try c.encode(type, forKey: .type)
        }
    }
}

struct WatchState: Codable, Hashable, Sendable {
    struct Me: Codable, Hashable, Sendable {
        let name: String
        /// The server can read replies aloud (it has a voice key). An older server omits it: false.
        let voice: Bool

        init(name: String, voice: Bool) {
            self.name = name
            self.voice = voice
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try c.decode(String.self, forKey: .name)
            voice = try c.decodeIfPresent(Bool.self, forKey: .voice) ?? false
        }

        private enum CodingKeys: String, CodingKey { case name, voice }
    }
    let me: Me
    let agents: [WatchAgent]
    let pending: [PendingItem] // newest first; risk on top
    /// The replies inbox summary. An older server omits it: nothing unread.
    var replies: WatchRepliesSummary = .empty
    /// What needs the person, ranked by the server. An older server omits it: the app falls back to `pending`.
    var needs: [WatchNeed]? = nil
    /// What the person asked from this watch and where it stands. An older server omits it: nil.
    var asks: [WatchAsk]? = nil
}

/// One request sent from the watch ("Junior, quantos erros tivemos hoje?") and how it is going.
struct WatchAsk: Codable, Identifiable, Hashable, Sendable {
    enum State: String, Codable, Sendable { case working, done, stopped }

    let id: String // the sent message's id (the `messageId` the say call returned)
    let agentId: String?
    let text: String
    let at: Double // ms since 1970
    var state: State
    /// The reply that answers it, once `state` is "done".
    var replyId: String?

    private enum CodingKeys: String, CodingKey { case id, agentId, text, at, state, replyId }

    init(id: String, agentId: String?, text: String, at: Double, state: State, replyId: String? = nil) {
        self.id = id
        self.agentId = agentId
        self.text = text
        self.at = at
        self.state = state
        self.replyId = replyId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        agentId = try c.decodeIfPresent(String.self, forKey: .agentId)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        at = try c.decode(Double.self, forKey: .at)
        // A state this build does not know is never shown as "working".
        state = (try? c.decodeIfPresent(State.self, forKey: .state)) ?? .stopped
        replyId = try c.decodeIfPresent(String.self, forKey: .replyId)
    }

    var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

struct DecideRequest: Codable, Sendable {
    let decision: String // "approved" | "refused"
    let held: Bool?
}

// 409 {error:"decided", by?, state} · 409 {error:"answered"} · 422 {error:"hold"|"only-in-app"}
struct APIErrorBody: Codable, Sendable {
    let error: String
    let by: String?
    let state: String?
}

struct AnswerRequest: Codable, Sendable { let text: String }

struct HearResponse: Codable, Sendable {
    struct To: Codable, Sendable {
        let agentId: String?
        let rest: String
        /// "name" | "router" | "choice" | "tuca". An older server omits it.
        let by: String?
        /// Who picked, only when `by` is "router" (e.g. "Jev", "Haiku").
        let via: String?
        /// The chosen agent is not visible any more, so the words went to the Tuca.
        let missing: Bool?
    }
    let text: String
    let to: To
    let engine: String // "openai" | "local"
}

struct SayRequest: Codable, Sendable {
    let text: String
    let agentId: String?
    /// A reply id: the words continue that thread instead of opening a new one.
    var replyTo: String? = nil
}

struct SayResponse: Codable, Sendable {
    let conversationId: String
    let messageId: String
}

struct PushRequest: Codable, Sendable {
    let token: String
    let env: String // "production" | "sandbox"
    /// IANA time zone of the watch, for quiet hours and the daily summary. An older server ignores it.
    var tz: String? = nil
    var locale: String? = nil
}

struct OkResponse: Codable, Sendable { let ok: Bool }

struct PairStart: Codable, Sendable {
    let pairId: String
    let short: String // 6 digits
    let expiresAt: Double
}

struct PairKey: Codable, Sendable { let key: String }

// Push payload keys the server puts next to `aps` (categories: APPROVE, RISK, OPEN, ASK, DELIVERY, TASK, HAND, FAIL, GOAL, DONE, DIGEST, SKILL).
enum PushKey {
    static let approvalId = "approvalId"
    static let kind = "kind"
    static let messageId = "messageId"
    static let agentId = "agentId"
    static let skillId = "skillId"
    static let replyId = "replyId"
    static let type = "type"
    static let level = "level"
    static let why = "why"
    static let noticeId = "noticeId"
    static let taskId = "taskId"
    static let conversationId = "conversationId"
    /// On a DONE push that answers a request sent from the watch: the request's id and its text (80 characters at most).
    static let askId = "askId"
    static let asked = "asked"
}
