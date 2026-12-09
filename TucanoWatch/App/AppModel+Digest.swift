import Foundation

/// What the daily summary screen shows. The server serves the summary as a normal reply whose id is "digest:<noticeId>".
enum DigestState: Equatable {
    case loading
    /// `headline` is the first line of the summary; `lines` are the rest, one per line.
    case loaded(reply: WatchReply, headline: String, lines: [String])
    case empty
    case offline
}

extension WatchReply {
    /// The summary text as lines: the lead, then every block, split on line breaks, blanks dropped.
    var digestLines: [String] {
        var all: [String] = []
        for text in [lead] + blocks.map(\.text) {
            for line in text.split(whereSeparator: \.isNewline) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty, trimmed != all.last { all.append(trimmed) }
            }
        }
        return all
    }
}

extension AppModel {
    /// Fetches the summary through the existing reply route (`GET replies/:id`). Not cached: a summary changes.
    func loadDigest(noticeId: String) async -> DigestState {
        guard let api else { return .offline }
        do {
            let reply = try await api.reply(id: "digest:\(noticeId)")
            // The screen already carries the "Resumo do dia" label: a first line that only repeats it is dropped.
            var lines = reply.digestLines
            if let first = lines.first, ["resumo do dia", "daily summary"].contains(first.lowercased()), lines.count > 1 { lines.removeFirst() }
            guard let headline = lines.first else { return .empty }
            return .loaded(reply: reply, headline: headline, lines: Array(lines.dropFirst()))
        } catch is CancellationError {
            return .loading
        } catch {
            switch ReadFailure(error) {
            case .gone: return .empty
            default: return .offline
            }
        }
    }
}
