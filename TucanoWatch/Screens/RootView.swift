import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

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
        .animation(.smooth(duration: 0.25), value: model.screen)
        .animation(.smooth, value: model.notice)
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
        case .home: HomeView()
        case .connect: ConnectView()
        case .offline: OfflineView()
        case .queue: QueueView()
        case .listen(let intent): ListenView(intent: intent)
        case .route(let plan): RouteView(plan: plan)
        case .sent(let agentId): SentView(agentId: agentId)
        case .approval(let id): approvalScreen(id)
        case .question(let id):
            if let q = model.question(id) { QuestionView(question: q) } else { Color.clear.onAppear { model.advance() } }
        case .confirm(let confirm): ConfirmView(confirm: confirm)
        case .success(let text): SuccessView(text: text)
        case .done(let payload): DoneView(payload: payload)
        case .decided(let info): DecidedView(info: info)
        case .compose(let draft, let agentId): ComposeView(draft: draft, agentId: agentId)
        }
    }

    @ViewBuilder private func approvalScreen(_ id: String) -> some View {
        if let a = model.approval(id) {
            switch a.kind {
            case .normal: DecisionView(approval: a)
            case .risk: RiskView(approval: a)
            case .paste, .account: BlockedApprovalView(approval: a)
            }
        } else {
            Color.clear.onAppear { model.advance() }
        }
    }
}
