import SwiftUI

/// A page's opening sentence, with room for a mark or count between phrases. Each run moves to the next line when it no longer fits.
public struct FlowSummary<Content: View>: View {
    private let content: Content
    @Environment(\.theme) private var theme

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        SummaryLayout(spacing: theme.density.length(4)) { content }
            .textRole(.body)
            .foregroundStyle(theme.palette.ink)
            .accessibilityElement(children: .combine)
    }
}

private struct SummaryLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines = arrangement(proposal: proposal, subviews: subviews)
        for index in subviews.indices {
            let frame = lines.frames[index]
            subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: lines.runs[index].proposal)
        }
    }

    private func arrangement(proposal: ProposedViewSize, subviews: Subviews) -> SummaryLines {
        let width = proposal.width ?? .infinity
        let runs = subviews.map { subview in
            var runProposal = ProposedViewSize.unspecified
            var dimensions = subview.dimensions(in: runProposal)
            if dimensions.width > width {
                runProposal = ProposedViewSize(width: width, height: nil)
                dimensions = subview.dimensions(in: runProposal)
            }
            return SummaryLines.Run(
                size: CGSize(width: dimensions.width, height: dimensions.height), baseline: dimensions[.firstTextBaseline], proposal: runProposal)
        }
        return SummaryLines(runs: runs, width: width, spacing: spacing)
    }
}

struct SummaryLines {
    struct Run {
        let size: CGSize
        let baseline: CGFloat
        var proposal = ProposedViewSize.unspecified
    }

    let runs: [Run]
    let frames: [CGRect]
    let size: CGSize

    init(runs: [Run], width: CGFloat, spacing: CGFloat) {
        self.runs = runs
        var frames: [CGRect] = []
        var first = 0
        var lineWidth: CGFloat = 0
        var baseline: CGFloat = 0
        var descent: CGFloat = 0
        var size = CGSize.zero

        func finishLine() {
            for index in first..<frames.count {
                frames[index].origin.y += size.height + baseline
            }
            size.width = max(size.width, lineWidth)
            size.height += baseline + descent
        }

        for run in runs {
            if frames.count > first && lineWidth + spacing + run.size.width > width {
                finishLine()
                size.height += spacing
                first = frames.count
                lineWidth = 0
                baseline = 0
                descent = 0
            }
            let x = first == frames.count ? 0 : lineWidth + spacing
            frames.append(CGRect(origin: CGPoint(x: x, y: -run.baseline), size: run.size))
            lineWidth = x + run.size.width
            baseline = max(baseline, run.baseline)
            descent = max(descent, run.size.height - run.baseline)
        }
        finishLine()
        self.frames = frames
        self.size = size
    }
}
