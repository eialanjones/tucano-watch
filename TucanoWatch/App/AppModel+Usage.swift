import Foundation

/// The pages of the Home deck, top to bottom.
enum HomePage: Hashable, Sendable {
    case start, replies, today, pace
}

extension AppModel {
    /// Reads the consumption. A failed refresh never wipes data already on screen; the error flag only
    /// matters to the views while there is no data at all.
    func loadUsage() async {
        guard let api, !usageLoading else { return }
        // A retry goes back to "Lendo o consumo…" instead of keeping the failure message up.
        usageError = false
        usageLoading = true
        defer { usageLoading = false }
        do {
            let fresh = try await api.usage()
            if fresh != usage { usage = fresh }
            usageError = false
        } catch is CancellationError {
            return
        } catch APIError.unpaired {
            unpair()
        } catch {
            usageError = true
        }
    }
}
