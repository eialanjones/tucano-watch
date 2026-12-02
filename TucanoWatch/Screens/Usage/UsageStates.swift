import SwiftUI
import WatchKit

enum UsageLayout {
    /// 41/42 mm watches: smaller rings so everything still fits on one page.
    static var compact: Bool { WKInterfaceDevice.current().screenBounds.width < 190 }
}

/// Shown while there is no data yet: a dimmed empty ring and either "reading" or a tap-to-retry message.
struct UsageWaiting: View {
    let failed: Bool
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            DonutRing(slices: [], lineWidth: 12)
                .frame(width: 84, height: 84)
                .opacity(0.4)
            Text(failed ? "Não deu para ler o consumo · toque para tentar" : "Lendo o consumo…")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard failed else { return }
            Haptics.click()
            retry()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(failed ? .isButton : [])
    }
}

/// Round glass close button for sheets of the usage pages.
struct UsageCloseToolbar: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: action) { Image(systemName: "xmark") }
                .accessibilityLabel("Fechar")
        }
    }
}
