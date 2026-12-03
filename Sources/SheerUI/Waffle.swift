import SwiftUI

public struct Waffle: View {
    @Environment(\.theme) private var theme
    @Environment(\.chartHiddenSeries) private var hiddenSeries
    private let layout = ChartLayoutCache<Set<Int>, WaffleData>()
    private let parts: [CapacityPart]
    private let total: Double
    private let format: (Double) -> String

    public init(parts: [CapacityPart], total: Double, format: @escaping (Double) -> String) {
        self.parts = parts
        self.total = total
        self.format = format
    }

    public var body: some View {
        let data = layout.value(for: hiddenSeries) { WaffleData(parts: parts, total: total, hiding: hiddenSeries) }
        let spacing = theme.density.length(Metrics.space8)
        PartChartLayout(sideBySideAt: 480, horizontalGap: 48, verticalGap: spacing, minimumStackedSide: 120) {
            WaffleDots(data: data, name: { $0.name(in: parts) }, value: { $0.formattedValue(format) })
            CapacityLedger(segments: data.segments, parts: parts, format: format, spacing: spacing)
        }
        .transaction { $0.animation = nil }
    }
}

struct CapacityLedger: View {
    @Environment(\.theme) private var theme
    let segments: [CapacitySegment]
    let parts: [CapacityPart]
    let format: (Double) -> String
    let spacing: CGFloat
    var rowHeight: CGFloat?
    var highlighted: Int?

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: theme.density.length(Metrics.space8), verticalSpacing: spacing) {
            ForEach(segments) { segment in
                GridRow {
                    Circle()
                        .fill(segment.style)
                        .frame(width: Metrics.space6, height: Metrics.space6)
                        .frame(minHeight: Metrics.space24)
                        .accessibilityHidden(true)
                    segment.name(in: parts)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    segment.formattedValue(format)
                        .gridColumnAlignment(.trailing)
                    Text(segment.fraction, format: .percent.precision(.significantDigits(1...3)))
                        .foregroundStyle(theme.palette.secondaryInk)
                        .gridColumnAlignment(.trailing)
                }
                .frame(height: rowHeight)
                .opacity(highlighted == nil || highlighted == segment.id ? 1 : 0.35)
                .accessibilityElement(children: .combine)
            }
        }
        .textRole(.rowMeta)
        .foregroundStyle(theme.palette.ink)
        .monospacedDigit()
        .lineLimit(1)
    }
}

struct PartChartLayout: Layout {
    let sideBySideAt: CGFloat
    let horizontalGap: CGFloat
    let verticalGap: CGFloat
    var minimumStackedSide: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let layout = arrangement(proposal, ledger: subviews[1])
        return CGSize(width: layout.width, height: layout.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrangement(proposal, ledger: subviews[1])
        let plotY = layout.sideBySide ? (layout.height - layout.side) / 2 : 0
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + plotY), anchor: .topLeading,
            proposal: ProposedViewSize(width: layout.side, height: layout.side)
        )
        let ledgerX = layout.sideBySide && layout.side > 0 ? layout.side + max(horizontalGap, (layout.width - layout.side - layout.ledgerWidth) / 2) : 0
        let ledgerY = layout.sideBySide ? (layout.height - layout.ledgerHeight) / 2 : layout.side + layout.gap
        subviews[1].place(
            at: CGPoint(x: bounds.minX + ledgerX, y: bounds.minY + ledgerY), anchor: .topLeading, proposal: layout.ledgerProposal
        )
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        guard guide == .center, bounds.width < sideBySideAt, let height = proposal.height, height < bounds.height else { return nil }
        return height / 2
    }

    private func arrangement(_ proposal: ProposedViewSize, ledger: LayoutSubview) -> Arrangement {
        let maximumSide: CGFloat = 220
        let maximumLedgerWidth: CGFloat = 360
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? maximumSide + horizontalGap + maximumLedgerWidth
        let sideBySide = width >= sideBySideAt
        let availableHeight = proposal.height ?? .infinity
        let preferredSide = min(maximumSide, width, availableHeight)
        let ledgerWidth = sideBySide ? max(0, width - preferredSide - (preferredSide > 0 ? horizontalGap : 0)) : width
        let ledgerProposal = ProposedViewSize(width: min(sideBySide ? maximumLedgerWidth : 320, ledgerWidth), height: nil)
        let ledgerSize = ledger.sizeThatFits(ledgerProposal)
        let ledgerHeight = ledgerSize.height
        let spacing = ledgerHeight > 0 ? verticalGap : 0
        let side = sideBySide ? preferredSide : max(min(width, minimumStackedSide), min(preferredSide, availableHeight - ledgerHeight - spacing))
        let gap = side > 0 ? spacing : 0
        let height = sideBySide ? max(side, ledgerHeight) : side + gap + ledgerHeight
        return Arrangement(
            width: width, height: height, side: side, sideBySide: sideBySide, gap: gap, ledgerProposal: ledgerProposal, ledgerWidth: ledgerSize.width,
            ledgerHeight: ledgerHeight)
    }

    private struct Arrangement {
        let width: CGFloat
        let height: CGFloat
        let side: CGFloat
        let sideBySide: Bool
        let gap: CGFloat
        let ledgerProposal: ProposedViewSize
        let ledgerWidth: CGFloat
        let ledgerHeight: CGFloat
    }
}

struct WaffleData {
    let segments: [CapacitySegment]
    let dots: [Int?]

    func cell(at point: CGPoint, pitch: CGFloat) -> Int? {
        guard let column = chartCell(at: point.x, length: pitch, count: 10), let row = chartCell(at: point.y, length: pitch, count: 10) else { return nil }
        return dots[row * 10 + column]
    }

    init(parts: [CapacityPart], total: Double, hiding hidden: Set<Int> = []) {
        segments = CapacitySegment.folded(parts, total: total, hiding: hidden)
        let fractions = segments.map(\.fraction)
        let unused = clampedFraction(1 - fractions.reduce(0, +))
        let quotas = (fractions + [unused]).map { $0 * 100 }
        let empty = fractions.count
        let minimums = Array(repeating: 1, count: empty) + [0]
        var counts = quotas.indices.map { max(minimums[$0], Int(quotas[$0])) }
        var allocated = counts.reduce(0, +)
        while allocated < 100 {
            guard let index = counts.indices.max(by: { quotas[$0] - Double(counts[$0]) < quotas[$1] - Double(counts[$1]) }) else { break }
            counts[index] += 1
            allocated += 1
        }
        while allocated > 100 {
            let donors = counts.indices.filter { counts[$0] > minimums[$0] }
            guard let index = donors.reversed().max(by: { Double(counts[$0]) - quotas[$0] < Double(counts[$1]) - quotas[$1] }) else { break }
            counts[index] -= 1
            allocated -= 1
        }
        dots = counts.indices.flatMap { index in Array(repeating: index == empty ? nil : index, count: counts[index]) }
    }
}

private struct WaffleDots: View {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.theme) private var theme
    let data: WaffleData
    let name: (CapacitySegment) -> Text
    let value: (CapacitySegment) -> Text

    var body: some View {
        Canvas { context, size in
            let pitch = size.height / 10
            let empty = AnyShapeStyle(theme.palette.ink.opacity(0.06))
            for (index, part) in data.dots.enumerated() {
                let cell = CGRect(x: CGFloat(index % 10) * pitch, y: CGFloat(index / 10) * pitch, width: pitch, height: pitch)
                let dot = Path(ellipseIn: cell.insetBy(dx: pitch * 0.15, dy: pitch * 0.15))
                context.fill(dot, with: .style(part.map { data.segments[$0].style } ?? empty))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(data.segments.isEmpty ? Text("No data", bundle: .module) : Text("Chart", bundle: .module))
        .accessibilityValue(summary)
        .modifier(
            ChartPlotHover { point, _, size in
                let pitch = size.height / 10
                if let point, let part = data.cell(at: CGPoint(x: direction == .rightToLeft ? size.width - point.x : point.x, y: point.y), pitch: pitch) {
                    WaffleHighlight(dots: data.dots, part: part, pitch: pitch)
                    let segment = data.segments[part]
                    ChartTooltip(point: point) {
                        VStack(alignment: .leading) {
                            name(segment); value(segment)
                        }
                    }
                }
            }
        )
        .compositingGroup()
    }

    private var summary: Text {
        data.segments.reduce(nil as Text?) { previous, segment in
            let part = Text("\(name(segment)): \(value(segment))", bundle: .module)
            return previous.map { Text("\($0)\n\(part)", bundle: .module) } ?? part
        } ?? Text(verbatim: "")
    }
}

private struct WaffleHighlight: View {
    let dots: [Int?]
    let part: Int
    let pitch: CGFloat

    var body: some View {
        Canvas { context, _ in
            var dimmed = Path()
            for index in dots.indices where dots[index] != part {
                dimmed.addRect(CGRect(x: CGFloat(index % 10) * pitch, y: CGFloat(index / 10) * pitch, width: pitch, height: pitch))
            }
            context.fill(dimmed, with: .color(.black.opacity(0.6)))
        }
        .blendMode(.destinationOut)
    }
}
