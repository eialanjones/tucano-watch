import Foundation

enum ListenIntent: Hashable, Sendable {
    case command(agentId: String?)
    case decide(approvalId: String)
    case answer(questionId: String)
}

struct RoutePlan: Hashable, Sendable {
    let text: String
    let agentId: String?
}

/// A decision understood by voice, waiting out the 3 s cancel window.
struct VoiceConfirm: Hashable, Sendable {
    enum Action: Hashable, Sendable {
        case approve(String)
        case refuse(String)
        case answer(id: String, text: String)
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
    case done(DonePayload)
    case decided(DecidedInfo)
    case compose(draft: String, agentId: String?)
}

enum ConnectionStatus: Equatable {
    case unpaired, loading, online, offline
}
