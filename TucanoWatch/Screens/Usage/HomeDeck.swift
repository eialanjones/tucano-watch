import SwiftUI

/// Home plus the two consumption pages, stacked: swipe up (or turn the Digital Crown) to move between them.
struct HomeDeck: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.homePage) {
            HomeView().tag(HomePage.start)
            TodayView().tag(HomePage.today)
            PaceView().tag(HomePage.pace)
        }
        .tabViewStyle(.verticalPage)
        .onChange(of: model.homePage) { _, page in
            switch page {
            case .start: break
            case .today: Haptics.click()
            case .pace: if model.usage != nil { paceHaptic() }
            }
        }
        // Usage can arrive after the Ritmo page was already opened: buzz once then, while it is still on screen.
        .onChange(of: model.usage == nil) { _, isNil in
            if !isNil, model.homePage == .pace { paceHaptic() }
        }
        // Reads the consumption only while a usage page is on screen, then every 60 s. The task is cancelled
        // on going back to Início or when the app is not active.
        .task(id: model.homePage != .start && phase == .active) {
            guard model.homePage != .start, phase == .active else { return }
            while !Task.isCancelled {
                await model.loadUsage()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onDisappear { model.homePage = .start }
    }

    /// Same over/ok decision as the Ritmo gauge (weekly window, else the 5 h one), not the server's any-window verdict.
    private func paceHaptic() {
        guard let pace = model.usage?.pace,
              let src = PaceView.source(UsageWindowLength.week, pace) ?? PaceView.source(UsageWindowLength.session, pace)
        else { return }
        if PaceReading(used: src.used, pace: src.pace).isOver { Haptics.notification() } else { Haptics.success() }
    }
}
