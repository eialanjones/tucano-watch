import SwiftUI

/// Turns the inline Markdown of a block into styled text: bold, italics and `code` stay, links lose their
/// underline (the watch cannot open them) and long bare addresses shrink to the site name.
@MainActor
enum Inline {
    private static let prURL = try? NSRegularExpression(
        pattern: #"https?://github\.com/([\w.-]+)/([\w.-]+)/pull/(\d+)[^\s)\]>]*"#
    )
    private static let bareURL = try? NSRegularExpression(pattern: #"(?<!\()https?://([^/\s)\]>]+)[^\s)\]>]*"#)

    struct PullRequest: Hashable {
        let repo: String
        let number: String
    }

    /// GitHub pull request links found in the text, once each, in order.
    static func pullRequests(in text: String) -> [PullRequest] {
        guard let prURL else { return [] }
        let ns = text as NSString
        var seen = Set<PullRequest>()
        var found: [PullRequest] = []
        for m in prURL.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let pr = PullRequest(repo: ns.substring(with: m.range(at: 2)), number: ns.substring(with: m.range(at: 3)))
            if seen.insert(pr).inserted { found.append(pr) }
        }
        return found
    }

    /// The text without its pull request links (they show as chips instead).
    static func withoutPullRequests(_ text: String) -> String {
        guard let prURL else { return text }
        var out = text
        // [label](pr-url) first, then bare pr-urls.
        if let linked = try? NSRegularExpression(pattern: #"\[[^\]]*\]\(\s*https?://github\.com/[^)\s]*/pull/\d+[^)]*\)"#) {
            out = linked.stringByReplacingMatches(in: out, range: NSRange(location: 0, length: (out as NSString).length), withTemplate: "")
        }
        out = prURL.stringByReplacingMatches(in: out, range: NSRange(location: 0, length: (out as NSString).length), withTemplate: "")
        out = out.replacingOccurrences(of: "()", with: "").replacingOccurrences(of: "  ", with: " ")
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func styled(_ text: String, dim: Bool = false) -> AttributedString {
        var source = text
        if let bareURL {
            source = bareURL.stringByReplacingMatches(in: source, range: NSRange(location: 0, length: (source as NSString).length), withTemplate: "$1")
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var attributed = try? AttributedString(markdown: source, options: options) else { return AttributedString(source) }
        let linked = attributed.runs.filter { $0.link != nil }.map(\.range)
        for range in linked {
            attributed[range].link = nil
            attributed[range].foregroundColor = dim ? NightInk.moon.opacity(0.8) : Color.tucanoOrange
        }
        return attributed
    }
}

/// A GitHub pull request as a small chip: "PR #413 · repo".
struct PullRequestChip: View {
    let pr: Inline.PullRequest
    let size: CGFloat

    var body: some View {
        Label("PR #\(pr.number) · \(pr.repo)", systemImage: "arrow.triangle.pull")
            .font(.system(size: size - 2, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .tucanoGlass()
    }
}

/// One block of a reply or a skill body. `size` is the body text size (the person's reading size).
struct BlockView: View {
    let block: WatchBlock
    let size: CGFloat
    @State private var codeOpen = false
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        switch block.kind {
        case .p: paragraph
        case .item:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(NightInk.line(dim, Color.tucanoOrange, 0.6)).frame(width: 5, height: 5).offset(y: -1)
                rich(block.text)
            }
        case .heading:
            Text(Inline.styled(block.text, dim: dim))
                .font(.system(size: size + 1, weight: .heavy, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        case .quote:
            HStack(spacing: 7) {
                Capsule().fill(NightInk.line(dim, Color.secondary.opacity(0.6), 0.3)).frame(width: 3)
                Text(Inline.styled(block.text, dim: dim))
                    .font(.system(size: size, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .code: code
        }
    }

    private var paragraph: some View { rich(block.text) }

    /// Text plus the pull request chips found in it.
    private func rich(_ raw: String) -> some View {
        let chips = Inline.pullRequests(in: raw)
        let text = chips.isEmpty ? raw : Inline.withoutPullRequests(raw)
        return VStack(alignment: .leading, spacing: 5) {
            if !text.isEmpty {
                Text(Inline.styled(text, dim: dim))
                    .font(.system(size: size, design: .rounded))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(chips, id: \.self) { PullRequestChip(pr: $0, size: size) }
        }
    }

    /// Code is folded: a line that says what it is, and the code itself after a tap.
    private var code: some View {
        let lines = block.lines ?? block.text.split(separator: "\n", omittingEmptySubsequences: false).count
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                Haptics.click()
                withAnimation(.smooth(duration: 0.2)) { codeOpen.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: codeOpen ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                    Text("Trecho de código · \(lines) \(lines == 1 ? "linha" : "linhas")")
                        .font(.system(size: size - 2, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .tucanoGlass(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            if codeOpen {
                Text(block.text)
                    .font(.system(size: size - 3, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(dim ? Color.clear : Color.white.opacity(0.06)))
            }
        }
    }
}

/// All the blocks of a reply or skill, spaced for reading.
struct BlockList: View {
    let blocks: [WatchBlock]
    let size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                BlockView(block: block, size: size)
            }
        }
    }
}

/// A thin reading-progress bar on the right edge, over a scroll view.
struct ReadingProgress: View {
    let value: Double
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Capsule().fill(NightInk.line(dim, Color.white.opacity(0.1), 0.12))
                Capsule().fill(NightInk.line(dim, Color.tucanoOrange, 0.5))
                    .frame(height: max(6, geo.size.height * min(max(value, 0), 1)))
            }
        }
        .frame(width: 3)
        .padding(.vertical, 28)
        .padding(.trailing, 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// How far a scroll view went: the offset to remember and the 0...1 progress to show.
struct ScrollMetrics: Equatable, Sendable {
    var offset: Double = 0
    var progress: Double = 0

    init() {}

    init(_ geometry: ScrollGeometry) {
        let travel = max(1, geometry.contentSize.height - geometry.containerSize.height)
        offset = geometry.contentOffset.y
        progress = min(1, max(0, (geometry.contentOffset.y + geometry.contentInsets.top) / travel))
    }
}
