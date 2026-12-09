import SwiftUI

struct DecidedView: View {
    let info: DecidedInfo
    @Environment(AppModel.self) private var model
    @Environment(\.isLuminanceReduced) private var dim

    private var detail: String {
        let what: String
        switch info.state {
        case "approved": what = "aprovado"
        case "refused": what = "recusado"
        case "answered": what = "respondido"
        default: what = "resolvido"
        }
        if let by = info.by, !by.isEmpty { return "Já foi \(what) por \(by)." }
        return "Já foi \(what) em outro lugar."
    }

    var body: some View {
        ZStack {
            ForestBackground(scene: ForestScene(light: dim ? nil : .tucanoOrange))
            VStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(dim ? NightInk.moon.opacity(0.9) : Color.tucanoOrange)
                Text("Já decidido")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text(detail)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    Haptics.click()
                    model.advance()
                } label: {
                    Text("Ok")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .tucanoGlass()
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
        }
    }
}
