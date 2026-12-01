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

    var id: String {
        switch self {
        case .approval(let a): "a:" + a.id
        case .question(let q): "q:" + q.id
        }
    }

    var agentId: String {
        switch self {
        case .approval(let a): a.agentId
        case .question(let q): q.agentId
        }
    }

    private enum CodingKeys: String, CodingKey { case type }

    init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
        switch type {
        case "approval": self = .approval(try PendingApproval(from: decoder))
        case "question": self = .question(try PendingQuestion(from: decoder))
        default: throw DecodingError.dataCorruptedError(forKey: .type, in: try decoder.container(keyedBy: CodingKeys.self), debugDescription: "unknown type \(type)")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .approval(let a): try c.encode("approval", forKey: .type); try a.encode(to: encoder)
        case .question(let q): try c.encode("question", forKey: .type); try q.encode(to: encoder)
        }
    }
}

struct WatchState: Codable, Hashable, Sendable {
    struct Me: Codable, Hashable, Sendable { let name: String }
    let me: Me
    let agents: [WatchAgent]
    let pending: [PendingItem] // newest first; risk on top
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
    }
    let text: String
    let to: To
    let engine: String // "openai" | "local"
}

struct SayRequest: Codable, Sendable {
    let text: String
    let agentId: String?
}

struct SayResponse: Codable, Sendable {
    let conversationId: String
    let messageId: String
}

struct PushRequest: Codable, Sendable {
    let token: String
    let env: String // "production" | "sandbox"
}

struct OkResponse: Codable, Sendable { let ok: Bool }

struct PairStart: Codable, Sendable {
    let pairId: String
    let short: String // 6 digits
    let expiresAt: Double
}

struct PairKey: Codable, Sendable { let key: String }

// Push payload keys the server puts next to `aps` (categories: APPROVE, OPEN, ASK, DONE).
enum PushKey {
    static let approvalId = "approvalId"
    static let kind = "kind"
    static let messageId = "messageId"
    static let agentId = "agentId"
}
