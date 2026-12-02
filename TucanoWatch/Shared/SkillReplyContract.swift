import Foundation

// Wire types for skill proposals and long replies (`/api/watch/skills/*`, `/api/watch/replies/*`).
// Names match `src/shared/watch.ts` on the server. Do not rename fields.

/// Steps of a proposed skill compared with the one it replaces; titles only.
struct SkillSteps: Codable, Hashable, Sendable {
    let added: [String]
    let removed: [String]
    let same: [String]
}

/// A skill an agent wants to create or change. Only admins receive these.
struct PendingSkill: Codable, Identifiable, Hashable, Sendable {
    enum Change: String, Codable, Sendable { case new, change }

    let id: String
    let agentId: String?
    let name: String
    /// The name made readable: "testar-vitrine" becomes "Testar vitrine".
    let title: String
    let reason: String?
    let change: Change
    let steps: SkillSteps
    let at: Double
}

/// One piece of a reply or a skill body. `text` keeps inline Markdown; for `code` it is the raw code.
struct WatchBlock: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case p, item, heading, quote, code

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Kind(rawValue: raw) ?? .p // a newer server kind reads as a paragraph
        }
    }

    let kind: Kind
    let text: String
    let lines: Int?
}

struct WatchReply: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let agentId: String?
    let at: Double // ms since 1970
    let lead: String
    let blocks: [WatchBlock]
    /// Plain spoken text, one per paragraph or item; code is left out.
    let parts: [String]
    let minutes: Int
}

struct SkillBody: Codable, Sendable { let blocks: [WatchBlock] }

struct SkillDecideRequest: Codable, Sendable {
    let decision: String // "approved" | "refused"
}

/// What the server needs to take an approval back.
struct SkillUndo: Codable, Hashable, Sendable {
    let skillId: String
    let versionId: Int?
}

struct SkillDecideResponse: Codable, Sendable {
    let ok: Bool
    let undo: SkillUndo?
}

struct SkillUndoRequest: Codable, Sendable {
    let versionId: Int?
}
