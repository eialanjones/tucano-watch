import SwiftUI

private enum HomeSide: Hashable { case main, replies }

/// Home with the consumption pages stacked under it (swipe up, or turn the Digital Crown), and Respostas one
/// swipe to the right of Home. `model.homePage` stays the single source of truth for what is on screen.
struct HomeDeck: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    /// The page of the vertical deck to come back to when leaving Respostas (only .start, .today or .pace).
    @State private var lastVertical: HomePage = .start
    /// The deck's size, and where the pages really are while a finger drags them (nil until measured).
    @State private var deckSize: CGSize = .zero
    @State private var liveLift: Double?
    @State private var livePan: Double?

    private static let space = "homeDeck"

    /// Where the camera looks in the shared forest. While the pages are measured, the camera follows them
    /// frame by frame (the forest moves with the finger); before that, it glides to the page on screen.
    private var scene: ForestScene {
        var scene = ForestScene(offline: model.connection == .offline, rustle: model.homeRustle)
        if let liveLift, let livePan {
            scene.lift = liveLift
            scene.pan = livePan
            scene.tracked = true
            return scene
        }
        switch model.homePage {
        case .start: break
        case .today: scene.lift = 1
        case .pace: scene.lift = 2
        case .replies: scene.pan = 1
        }
        return scene
    }

    /// A vertical page at `index` reports its centre: any page near the screen gives the same lift
    /// (Início at 0, Hoje at 1, Ritmo at 2, moving continuously in between).
    private func measureVertical(_ index: Int) -> some ViewModifier {
        PageCentre(space: Self.space) { centre in
            let height = deckSize.height
            guard height > 0 else { return }
            let offset = centre.y - height / 2
            guard abs(offset) < height * 1.5 else { return }
            liveLift = min(max(Double(index) - offset / height, 0), 2)
        }
    }

    /// Transparent pages: the one forest behind them is what the person sees.
    private var pages: some View {
        TabView(selection: side) {
            TabView(selection: vertical) {
                HomeView().tag(HomePage.start).modifier(measureVertical(0))
                TodayView().tag(HomePage.today).modifier(measureVertical(1))
                PaceView().tag(HomePage.pace).modifier(measureVertical(2))
            }
            .tabViewStyle(.verticalPage)
            .containerBackground(.clear, for: .tabView)
            // The vertical deck's centre slides left when Respostas comes in from the right.
            .modifier(PageCentre(space: Self.space) { centre in
                let width = deckSize.width
                guard width > 0 else { return }
                livePan = min(max(-(centre.x - width / 2) / width, 0), 1)
            })
            .tag(HomeSide.main)
            RepliesView().tag(HomeSide.replies)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    var body: some View {
        ZStack {
            ForestBackground(scene: scene)
            pages
        }
        .coordinateSpace(.named(Self.space))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { deckSize = $0 }
        .onChange(of: model.homePage) { _, page in
            if page != .replies { lastVertical = page }
            switch page {
            case .start: break
            case .replies: Haptics.click()
            case .today: Haptics.click()
            case .pace: if model.usage != nil { paceHaptic() }
            }
        }
        // Usage can arrive after the Ritmo page was already opened: buzz once then, while it is still on screen.
        .onChange(of: model.usage == nil) { _, isNil in
            if !isNil, model.homePage == .pace { paceHaptic() }
        }
        // Loads the inbox whenever Respostas is the page on screen and the app is active.
        .task(id: model.homePage == .replies && phase == .active) {
            guard model.homePage == .replies, phase == .active else { return }
            await model.replies.loadFirst(api: model.api)
        }
        // A new reply arrived while the inbox is open: refresh it quietly. (Reading one only ever lowers the count.)
        .onChange(of: model.state?.replies.unread) { old, new in
            guard (new ?? 0) > (old ?? 0), model.homePage == .replies, phase == .active else { return }
            Task { await model.replies.loadFirst(api: model.api) }
        }
        // Reads the consumption only while a usage page is on screen, then every 60 s. The task is cancelled
        // on going back to Início or when the app is not active.
        .task(id: (model.homePage == .today || model.homePage == .pace) && phase == .active) {
            guard model.homePage == .today || model.homePage == .pace, phase == .active else { return }
            while !Task.isCancelled {
                await model.loadUsage()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        // Coming back from reading a reply lands on the inbox again; the consumption pages go back to Início.
        .onDisappear { if model.homePage != .replies { model.homePage = .start } }
    }

    private var side: Binding<HomeSide> {
        Binding(
            get: { model.homePage == .replies ? .replies : .main },
            set: { model.homePage = $0 == .replies ? .replies : lastVertical }
        )
    }

    private var vertical: Binding<HomePage> {
        Binding(
            get: { model.homePage == .replies ? lastVertical : model.homePage },
            set: { page in
                lastVertical = page
                model.homePage = page
            }
        )
    }

    /// Same over/ok decision as the Ritmo gauge (weekly window, else the 5 h one), not the server's any-window verdict.
    private func paceHaptic() {
        guard let pace = model.usage?.pace,
              let src = PaceView.source(UsageWindowLength.week, pace) ?? PaceView.source(UsageWindowLength.session, pace)
        else { return }
        if PaceReading(used: src.used, pace: src.pace).isOver { Haptics.notification() } else { Haptics.success() }
    }
}

/// Reports a page's centre in the deck's coordinate space every time it moves.
private struct PageCentre: ViewModifier {
    let space: String
    let report: (CGPoint) -> Void

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .named(space))
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { report($0) }
    }
}
