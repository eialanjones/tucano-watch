import Foundation

enum ListenIntent: Hashable, Sendable {
    /// `replyTo`: a reply id, so what is said continues that thread.
    case command(agentId: String?, replyTo: String? = nil)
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
    /// The reply this answers, so the words stay in its thread.
    var replyTo: String? = nil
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

/// An answer that has just arrived. Without `askId` and `asked` it is a plain "terminou" (a routine, an older server).
struct ArrivalPayload: Hashable, Sendable {
    /// Whether and how the answer is read aloud right away.
    enum Speak: Hashable, Sendable {
        case none
        /// By itself: headphones are on and the settings allow it.
        case auto
        /// The person asked ("Ouvir" on the notification).
        case asked
    }

    let agentId: String?
    /// The message to read in full. Nil when the push did not carry it.
    let replyId: String?
    /// The request this answers, when the person made it from the watch.
    let askId: String?
    /// What the person asked (80 characters at most).
    let asked: String?
    /// The first sentence, as far as the push or the inbox knew it.
    let body: String
    var speak: Speak = .none
    /// When the answer was first received: a deferred one is read aloud only while it is still fresh.
    var receivedAt = Date()

    // The time it came in is not part of what it is: the same answer arriving again must not restart its screen.
    static func == (a: ArrivalPayload, b: ArrivalPayload) -> Bool {
        a.agentId == b.agentId && a.replyId == b.replyId && a.askId == b.askId && a.asked == b.asked && a.body == b.body && a.speak == b.speak
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(agentId); hasher.combine(replyId); hasher.combine(askId); hasher.combine(asked); hasher.combine(body); hasher.combine(speak)
    }

    /// The clip starts with an echo of the request only when the request is known whole: the server cuts longer
    /// asks with "…" and then sends no echo.
    var hasEcho: Bool {
        guard let asked, !asked.isEmpty, asked.count <= 80, !asked.hasSuffix("…") else { return false }
        return true
    }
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
    case sent(agentId: String?, asked: String)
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
    case arrival(ArrivalPayload)
    case decided(DecidedInfo)
    case compose(draft: String, agentId: String?, replyTo: String? = nil)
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
        case .arrival, .reply, .readAloud, .briefing, .digest: true
        default: false
        }
    }
}

enum ConnectionStatus: Equatable {
    case unpaired, loading, online, offline
}
