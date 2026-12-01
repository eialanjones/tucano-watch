import SwiftUI

struct OfflineView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            TintedBackground(tint: .gray, tint2: Color(red: 0.1, green: 0.1, blue: 0.14))
            VStack(spacing: 8) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 34))
                    .foregroundStyle(.secondary)
                Text("Sem conexão com o Tucano")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                Button {
                    Haptics.click()
                    Task { await model.retryConnection() }
                } label: {
                    Group {
                        if model.busy {
                            ProgressView()
                        } else {
                            Text("Tentar de novo")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .tucanoGlass()
                }
                .buttonStyle(.plain)
                .disabled(model.busy)
            }
            .padding(.horizontal, 8)
        }
    }
}
