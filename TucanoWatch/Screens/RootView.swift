import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(SpeechPlayer.self) private var speech

    var body: some View {
        ZStack {
            content
                .transition(.opacity)
                .id(model.screen)
        }
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                NoticeBanner(text: notice)
            }
        }
        .overlay(alignment: .top) {
            if let toast = model.replyToast {
                ReplyToast(item: toast)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.25), value: model.screen)
        .animation(.smooth, value: model.notice)
        .animation(.spring(duration: 0.45, bounce: 0.25), value: model.replyToast?.id)
        .onChange(of: model.screen) { _, new in
            // A reading aloud only goes on over the screens about that reply.
            if !new.keepsReading { speech.stop() }
            model.screenChanged(to: new)
            // An answer that came while the person was busy opens now that they are home.
            if new == .home { model.flushArrival() }
        }
        .onChange(of: phase, initial: true) { _, new in
            if new == .active {
                if model.deviceKey != nil { model.startPolling() }
            } else {
                model.stopPolling()
            }
        }
        .onChange(of: model.deviceKey) { _, new in
            if new != nil, phase == .active { model.startPolling() }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.screen {
        case .home: HomeDeck()
        case .connect: ConnectView()
        case .offline: OfflineView()
        case .queue: QueueView()
        case .listen(let intent): ListenView(intent: intent)
        case .route(let plan): RouteView(plan: plan)
        case .sent(let agentId, let asked): SentView(agentId: agentId, asked: asked)
        case .approval(let id): approvalScreen(id)
        case .question(let id):
            if let q = model.question(id) { closable(QuestionView(question: q)) } else { Color.clear.onAppear { model.advance() } }
        case .confirm(let confirm): ConfirmView(confirm: confirm)
        case .success(let text): SuccessView(text: text)
        case .skill(let id): skillScreen(id)
        case .skillBody(let id): SkillBodyView(skillId: id)
        case .skillDone(let payload): SkillDoneView(payload: payload)
        case .reply(let payload): ReplyView(payload: payload)
        case .readAloud(let payload): ReadAloudView(payload: payload)
        case .briefing: BriefingView()
        case .arrival(let payload): ArrivalView(payload: payload)
        case .decided(let info): DecidedView(info: info)
        case .compose(let draft, let agentId, let replyTo): ComposeView(draft: draft, agentId: agentId, replyTo: replyTo)
        case .delivery(let id): needScreen(id) { DeliveryView(need: $0) }
        case .task(let id): needScreen(id) { TaskSuggestionView(need: $0) }
        case .raisedHand(let id): needScreen(id) { RaisedHandView(need: $0) }
        case .failure(let id): needScreen(id) { FailureView(need: $0) }
        case .goal(let id): needScreen(id) { GoalAlertView(need: $0) }
        case .digest(let noticeId): DigestView(noticeId: noticeId)
        case .notices: noticesScreen
        }
    }

    /// Avisos opened from Home: its own stack, so the sub-settings push, and a close button back to Home.
    private var noticesScreen: some View {
        NavigationStack {
            NoticesView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fechar") { model.screen = .home }
                    }
                }
        }
        .nightInkRoot()
    }

    /// An attention screen for one need. When the need is gone (resolved somewhere else) the queue takes over.
    @ViewBuilder private func needScreen<Content: View>(_ id: String, @ViewBuilder _ build: (WatchNeed) -> Content) -> some View {
        if let need = model.need(id) {
            build(need)
        } else {
            Color.clear.onAppear {
                model.showNotice("Já resolvido")
                model.advanceAttention()
            }
        }
    }

    @ViewBuilder private func skillScreen(_ id: String) -> some View {
        if let skill = model.skill(id) {
            closable(SkillView(skill: skill))
        } else {
            Color.clear.onAppear { model.advance() }
        }
    }

    @ViewBuilder private func approvalScreen(_ id: String) -> some View {
        if let a = model.approval(id) {
            switch a.kind {
            case .normal: closable(DecisionView(approval: a))
            case .risk: closable(RiskView(approval: a))
            case .paste, .account: closable(BlockedApprovalView(approval: a))
            }
        } else {
            Color.clear.onAppear { model.advance() }
        }
    }

    /// Pending-item screens get a close button next to the clock: the item stays waiting and the person goes home.
    private func closable<Content: View>(_ content: Content) -> some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            Haptics.click()
                            model.screen = .home
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("Fechar e decidir depois")
                    }
                }
        }
    }
}
