import Foundation

enum ListenIntent: Hashable, Sendable {
    case command(agentId: String?)
    case decide(approvalId: String)
    case answer(questionId: String)
    case skill(id: String)
    /// Spoken accept, or what to send back, for a delivery (the id is the `WatchNeed.id`).
    case delivery(needId: String)
}

struct RoutePlan: Hashable, Sendable {
    let text: String
    let agentId: String?
    /// Why this destination ("name" | "router" | "choice" | "tuca"); nil when unknown.
    var by: String? = nil
    /// Who picked, for "router".
    var via: String? = nil
}

/// A decision understood by voice, waiting out the 3 s cancel window.
struct VoiceConfirm: Hashable, Sendable {
    enum Action: Hashable, Sendable {
        case approve(String)
        case refuse(String)
        case answer(id: String, text: String)
        case approveSkill(String)
        case refuseSkill(String)
        /// Attention decisions: the id is the `WatchNeed.id` (the server id is its `ref`).
        case acceptDelivery(id: String)
        case sendBack(id: String, note: String)
        case acceptTask(id: String)
        case dismissTask(id: String)
    }
    let word: String
    let action: Action
}

struct DecidedInfo: Hashable, Sendable {
    let by: String?
    let state: String?
}

struct DonePayload: Hashable, Sendable {
    let agentId: String?
    let body: String
    /// The message to read in full. Nil when the push did not carry it.
    let replyId: String?
}

/// A reply opened for reading or listening. `preview` is the short text the push carried.
struct ReplyPayload: Hashable, Sendable {
    let id: String
    let agentId: String?
    let preview: String
}

/// What the "learned" screen needs after a skill was approved.
struct SkillDonePayload: Hashable, Sendable {
    let agentId: String?
    let title: String
    let undo: SkillUndo?
}

enum Screen: Hashable {
    case home
    case connect
    case offline
    case queue
    case listen(ListenIntent)
    case route(RoutePlan)
    case sent(agentId: String?)
    case approval(String)
    case question(String)
    case confirm(VoiceConfirm)
    case success(String)
    case skill(String)
    case skillBody(String)
    case skillDone(SkillDonePayload)
    case reply(ReplyPayload)
    case readAloud(ReplyPayload)
    /// Listening to the start of each new reply, one after the other.
    case briefing
    case done(DonePayload)
    case decided(DecidedInfo)
    case compose(draft: String, agentId: String?)
    // Attention: the value is the `WatchNeed.id` (the notice id for `.digest`).
    case delivery(String)
    case task(String)
    case raisedHand(String)
    case failure(String)
    case goal(String)
    case digest(String)
    case notices
}

extension Screen {
    /// Screens where a reading aloud may go on. Any other screen ends it.
    var keepsReading: Bool {
        switch self {
        case .done, .reply, .readAloud, .briefing, .digest: true
        default: false
        }
    }
}

enum ConnectionStatus: Equatable {
    case unpaired, loading, online, offline
}
