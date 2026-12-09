import SwiftUI

/// The save or connection state of the notice preferences, as one row at the top of an Avisos list.
/// Shows nothing while all is well.
struct NoticeStatusRow: View {
    let store: NoticePrefsStore

    var body: some View {
        switch store.state {
        case .failed(let message):
            Button(message) { store.retry() }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.tucanoOrange)
        case .offline:
            Text("Sem conexão. Mostrando o último salvo.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Color.tucanoOrange)
        default:
            EmptyView()
        }
    }
}
