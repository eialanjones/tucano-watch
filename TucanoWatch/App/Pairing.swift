import Foundation
import Observation

/// Pairing by short code: shows 6 digits on the watch, the person types them in the Tucano app.
@Observable @MainActor
final class Pairing {
    enum State: Equatable {
        case idle, starting
        case code(String)
        case limited(code: String?)
        case expired
        case failed
        case saveFailed
    }

    private(set) var state: State = .idle

    /// The key could not be kept after pairing succeeded: the person has to start again.
    func markSaveFailed() {
        state = .saveFailed
    }

    /// Runs one pairing attempt. Returns the device key, or nil when it expired, failed or was cancelled.
    func run(api: API) async -> String? {
        state = .starting
        let start: PairStart
        do {
            start = try await api.pairStart()
        } catch is CancellationError {
            return nil
        } catch APIError.rateLimited {
            state = .limited(code: nil)
            return nil
        } catch {
            state = .failed
            return nil
        }
        state = .code(start.short)
        var pause: Duration = .seconds(2)
        while !Task.isCancelled {
            try? await Task.sleep(for: pause)
            if Task.isCancelled { break }
            do {
                switch try await api.pairPoll(start.pairId) {
                case .waiting:
                    state = .code(start.short) // the 10 s back-off stays for the rest of this attempt
                case .key(let key): return key
                case .expired:
                    state = .expired
                    return nil
                }
            } catch is CancellationError {
                break
            } catch APIError.rateLimited {
                state = .limited(code: start.short)
                pause = .seconds(10) // back off while the server is limiting us
            } catch {
                continue // transient network trouble: keep polling until the code expires
            }
        }
        return nil
    }
}
