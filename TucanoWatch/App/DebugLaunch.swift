import SwiftUI

#if DEBUG
/// Development-only launch arguments, so screens can be captured in the simulator (which has no touch input
/// here) using the server's real state. Never compiled into release builds.
///   -noPushPrompt          skip the notification permission prompt
///   -server <url> -key <k> use a test server for this launch only (nothing is saved)
///   -wristDown             draw everything in the wrist-down (Always On, "mata ao luar") look
///   -hour <0-24>           paint the forest at this hour (ForestPalette reads it)
///   -screen <name>         after the first refresh open: home, replies, briefing, today, pace, queue, approval, question, skill, compose,
///                          arrival / speaking / followup (the answer screens: newest finished request, or -replyId <id>
///                          [-agentId <id>] [-body <lead>] [-asked <text>]), sent (the newest request, or -asked <text> [-agentId <id>]),
///                          reply / listen (with -replyId <id> [-agentId <id>] [-body <push text>])
enum DebugLaunch {
    private static let args = ProcessInfo.processInfo.arguments

    static var skipsPushPrompt: Bool { args.contains("-noPushPrompt") }

    static var forcesWristDown: Bool { args.contains("-wristDown") }

    static var screenName: String? { value("-screen") }

    static func value(_ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
}

extension View {
    /// Forces the wrist-down look when launched with `-wristDown`. Apply outside `nightInkRoot()`.
    @ViewBuilder func debugWristDown() -> some View {
        if DebugLaunch.forcesWristDown {
            environment(\.isLuminanceReduced, true)
        } else {
            self
        }
    }
}

extension AppModel {
    /// Opens the requested screen once, from the real pending items.
    func applyDebugScreen() {
        guard let name = DebugLaunch.screenName else { return }
        switch name {
        case "replies": screen = .home; homePage = .replies
        case "briefing": screen = .briefing
        case "today": screen = .home; homePage = .today
        case "pace": screen = .home; homePage = .pace
        case "queue": screen = .queue
        case "skill":
            for item in pending { if case .skill(let k) = item { screen = .skill(k.id); return } }
        case "compose": screen = .compose(draft: "", agentId: nil)
        case "sent":
            // The newest request the server knows, or the one given on the command line.
            let ask = state?.asks?.max { $0.at < $1.at }
            let text = DebugLaunch.value("-asked") ?? ask?.text ?? "Quantos erros tivemos hoje?"
            screen = .sent(agentId: DebugLaunch.value("-agentId") ?? ask?.agentId, asked: text)
        case "arrival", "speaking", "followup":
            // A real finished request from the server, unless -replyId says which reply to show.
            let ask = state?.asks?.filter { $0.state == .done && $0.replyId != nil }.max { $0.at < $1.at }
            guard let id = DebugLaunch.value("-replyId") ?? ask?.replyId ?? state?.replies.latest?.id else { return }
            let lead = DebugLaunch.value("-body") ?? (state?.replies.latest?.id == id ? state?.replies.latest?.lead : nil) ?? ""
            let asked = DebugLaunch.value("-asked") ?? ask?.text
            screen = .arrival(ArrivalPayload(agentId: DebugLaunch.value("-agentId") ?? ask?.agentId, replyId: id,
                                             askId: ask?.id, asked: asked, body: lead))
        case "reply", "listen":
            // -replyId <id> -agentId <id> -body <text>: a real reply from the server, opened as a push would.
            guard let id = DebugLaunch.value("-replyId") else { return }
            let agent = DebugLaunch.value("-agentId"), body = DebugLaunch.value("-body") ?? ""
            let reply = ReplyPayload(id: id, agentId: agent, preview: body)
            screen = name == "reply" ? .reply(reply) : .readAloud(reply)
        case "approval":
            for item in pending { if case .approval(let a) = item { screen = .approval(a.id); return } }
        case "question":
            for item in pending { if case .question(let q) = item { screen = .question(q.id); return } }
        default: screen = .home
        }
    }
}
#else
extension View {
    func debugWristDown() -> some View { self }
}
#endif
