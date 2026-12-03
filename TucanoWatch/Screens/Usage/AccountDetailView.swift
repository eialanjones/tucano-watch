import SwiftUI

/// One account: its big ring, week and 5-hour numbers, whether the Tucano will use it first, and how fresh the reading is.
struct AccountDetailView: View {
    let login: WatchUsageLogin
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isLuminanceReduced) private var dim

    /// The freshest copy of the account (the page refreshes every minute while it is open).
    private var current: WatchUsageLogin {
        model.usage?.pace.logins.first { $0.id == login.id } ?? login
    }

    var body: some View {
        let account = current
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    MiniRing(window: account.week ?? account.short, size: 92, lineWidth: 11)
                    row("Semana", account.week)
                    row("5 horas", account.short)
                    if let spare = model.usage?.pace.spare, spare.loginId == account.id {
                        Text("Vai sobrar \(UsageFormat.percent(spare.left))% — \(UsageFormat.resetSentence(spare.resetsAt)). O Tucano usa ela primeiro.")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(NightInk.text(dim, Color.tucanoGreen))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    freshness(account.readAt)
                }
                .padding(.horizontal, 4)
            }
            .navigationTitle(account.name)
            .toolbar { UsageCloseToolbar { dismiss() } }
        }
    }

    private func row(_ title: String, _ window: WatchUsageWindow?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
            if let window {
                let reading = PaceReading(used: window.used, pace: window.pace)
                Text("\(UsageFormat.percent(window.used))% usado · \(reading.sentence)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(reading.isOver ? (dim ? NightInk.ember : Color.tucanoRisk) : .primary)
                Text(UsageFormat.resetSentence(window.resetsAt))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            } else {
                Text("sem leitura").font(.system(size: 12, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .tucanoGlass(RoundedRectangle(cornerRadius: 14))
    }

    private func freshness(_ readAt: Double?) -> some View {
        let read = UsageFormat.readWords(readAt)
        return Text(read.stale && readAt != nil ? "\(read.text) · leitura antiga" : read.text)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(read.stale && !dim ? Color.orange : .secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
