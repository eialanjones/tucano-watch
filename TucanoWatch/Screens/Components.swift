import SwiftUI

/// Seconds the person has to cancel anything sent or decided by voice.
let cancelWindow: Double = 3

/// The forest lit from the top-left by the agent's colour; `reading` sinks the foliage and darkens it for long text.
struct TintedBackground: View {
    let tint: Color
    var reading = false

    var body: some View {
        ForestBackground(scene: ForestScene(reading: reading, light: tint))
    }
}

/// A ring that drains over `duration` seconds (the 3 s cancel window unless told otherwise).
struct CountdownRing: View {
    let tint: Color
    var lineWidth: CGFloat = 4
    var duration: Double = cancelWindow
    @Environment(\.isLuminanceReduced) private var dim
    @State private var progress: CGFloat = 1

    var body: some View {
        let ink = dim ? NightInk.moon : tint
        Circle()
            .trim(from: 0, to: progress)
            .stroke(ink, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .background(Circle().stroke(ink.opacity(0.2), lineWidth: lineWidth))
            .onAppear {
                withAnimation(.linear(duration: duration)) { progress = 0 }
            }
    }
}

struct BackButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.click()
            action()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 13, weight: .bold))
                .frame(width: 40, height: 40)
                .contentShape(Circle())
                .tucanoGlass(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voltar")
        // Up in the corner, level with the clock, not below the top safe area in the middle of the screen.
        // Callers put it in a topLeading ZStack with no padding, so these are the distances from the physical edges.
        .padding(.leading, ScreenEdges.side)
        .padding(.top, ScreenEdges.top)
        .ignoresSafeArea(edges: .top)
    }
}

/// Glass capsule with a round orange microphone, used to start voice input.
struct MicPill: View {
    let title: String
    let action: () -> Void
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(dim ? NightInk.moon.opacity(0.8) : Color.white)
                    .frame(width: 26, height: 26)
                    .background {
                        if dim {
                            Circle().fill(NightInk.black).overlay(Circle().stroke(NightInk.moon.opacity(0.17), lineWidth: 0.8))
                        } else {
                            Circle().fill(Color.tucanoOrange)
                        }
                    }
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 44)
            .tucanoGlass()
        }
        .buttonStyle(.plain)
    }
}

/// Small pill shown at the bottom for short messages ("Não entendi, fale de novo").
struct NoticeBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .tucanoGlass(RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Reflows words onto lines, so each word can animate in on its own.
struct WrapLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 160, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(bounds.width, subviews)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var rows: [[(index: Int, size: CGSize)]] = [[]]
        var rowWidth: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth + size.width > width, !rows[rows.count - 1].isEmpty {
                rows.append([])
                rowWidth = 0
            }
            rows[rows.count - 1].append((index, size))
            rowWidth += size.width + spacing
        }
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        var y: CGFloat = 0
        var maxWidth: CGFloat = 0
        for row in rows {
            let rowW = row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(row.count - 1, 0))
            let rowH = row.map(\.size.height).max() ?? 0
            var x = (width - rowW) / 2
            for item in row {
                frames[item.index] = CGRect(origin: CGPoint(x: x, y: y), size: item.size)
                x += item.size.width + spacing
            }
            maxWidth = max(maxWidth, rowW)
            y += rowH + 2
        }
        return (CGSize(width: width, height: max(y - 2, 0)), frames)
    }
}

/// Words that appear one by one, blurry to sharp.
struct StaggeredWords: View {
    let text: String
    @State private var shown = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var words: [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    var body: some View {
        WrapLayout {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                Text(word)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .opacity(index < shown ? 1 : 0)
                    .blur(radius: index < shown ? 0 : 6)
            }
        }
        .task {
            if reduceMotion { shown = words.count; return }
            for i in 1...max(words.count, 1) {
                withAnimation(.easeOut(duration: 0.3)) { shown = i }
                try? await Task.sleep(for: .milliseconds(110))
            }
        }
    }
}
