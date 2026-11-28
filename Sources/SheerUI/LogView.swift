import SwiftUI

/// One line of output from a process.
public struct LogLine: Identifiable, Sendable {
    public enum Level: Sendable { case normal, warning, error }

    public let id: Int
    public let message: String
    public let timestamp: String
    public let date: Date
    public let source: String
    public let level: Level

    public init(id: Int, message: String, timestamp: String, date: Date, source: String, failed: Bool = false) {
        self.id = id
        self.message = message
        self.timestamp = timestamp
        self.date = date
        self.source = source
        self.level = failed ? .error : Self.level(of: message)
    }

    public func text(timestamps: Bool) -> String {
        (timestamps && !timestamp.isEmpty ? timestamp + " " : "") + (source.isEmpty ? "" : "[\(source)] ") + message
    }

    public func matches(_ query: String) -> Bool {
        let words = query.split(separator: " ")
        return words.allSatisfy { message.localizedCaseInsensitiveContains($0) || source.localizedCaseInsensitiveContains($0) }
    }

    /// The level a line states about itself; which stream it came on says nothing, because many servers log everything to standard error.
    static func level(of message: String) -> Level {
        let head = message.prefix(160).lowercased()
        if head.range(of: #"(\b|\[|level=)(error|err|fatal|panic|crit|critical|emerg|alert)(\b|\]|:)"#, options: .regularExpression) != nil { return .error }
        if head.range(of: #"(\b|\[|level=)(warn|warning)(\b|\]|:)"#, options: .regularExpression) != nil { return .warning }
        return .normal
    }
}

/// Output as it is written: each line's time, its source in its own color when several sources share the view, then the message, red or orange only when the line itself says error or warning, search matches marked in place. While following, it stays at the newest line; scrolling up stops following and a capsule offers the way back with how many lines arrived since.
public struct LogView: View {
    @Environment(\.theme) private var theme
    let lines: [LogLine]
    let query: String
    let timestamps: Bool
    let wrap: Bool
    let fontSize: Double
    @Binding var follow: Bool
    var selectedID: Int?
    var highlight: ((String) -> AttributedString?)?
    var select: (LogLine) -> Void
    @State private var seenCount = 0
    @State private var userScrolling = false
    @State private var sourceWidth: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        lines: [LogLine], query: String = "", timestamps: Bool = false, wrap: Bool = true, fontSize: Double = 12, follow: Binding<Bool>, selectedID: Int? = nil,
        highlight: ((String) -> AttributedString?)? = nil, select: @escaping (LogLine) -> Void = { _ in }
    ) {
        self.lines = lines
        self.query = query
        self.timestamps = timestamps
        self.wrap = wrap
        self.fontSize = fontSize
        _follow = follow
        self.selectedID = selectedID
        self.highlight = highlight
        self.select = select
    }

    private var sourceSlots: [String: Int] {
        var slots: [String: Int] = [:]
        let standardKinds = Theme.standard.palette.kinds
        let usesStandardKinds = theme.palette.kinds == standardKinds
        for line in lines where !line.source.isEmpty && slots[line.source] == nil {
            slots[line.source] = slots.count
            if usesStandardKinds && slots.count > standardKinds.count { break }
        }
        return slots
    }

    public var body: some View {
        let slots = sourceSlots
        let font = theme.type.fixedFont(.body, size: fontSize, design: .monospaced)
        let columnWidth = sourceWidth
        ScrollViewReader { proxy in
            GeometryReader { geometry in
                ScrollView(wrap ? [.vertical] : [.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(lines) { line in
                            LogRow(
                                line: line, query: query, timestamps: timestamps, wrap: wrap, font: font,
                                sourceColor: slots.count > 1 ? color(for: slots[line.source] ?? 0) : nil,
                                sourceWidth: columnWidth, selected: line.id == selectedID, highlight: highlight
                            )
                            .onTapGesture { select(line) }
                        }
                        Color.clear.frame(height: theme.density.length(Metrics.space12)).id("end")
                    }
                    .padding(.top, theme.density.length(Metrics.space4))
                    .frame(minWidth: geometry.size.width, alignment: .leading)
                }
                .onScrollPhaseChange { _, phase in userScrolling = phase == .interacting || phase == .tracking || phase == .decelerating }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - 24
                } action: { _, atEnd in
                    guard userScrolling else { return }
                    if follow != atEnd { follow = atEnd }
                }
            }
            .background {
                if slots.count > 1 {
                    let sources = Set(lines.lazy.map(\.source)).subtracting([""]).sorted()
                    ZStack {
                        ForEach(sources, id: \.self) { source in
                            Text(source).lineLimit(1).fixedSize()
                        }
                    }
                    .font(font)
                    .fixedSize()
                    .hidden()
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { sourceWidth = $0 }
                }
            }
            .overlay(alignment: .bottom) {
                if !follow, lines.count > seenCount {
                    Button {
                        follow = true
                    } label: {
                        Label(String(localized: "\(lines.count - seenCount) new", bundle: .module), systemImage: "arrow.down")
                            .labelStyle(.titleAndIcon)
                            .monospacedDigit()
                    }
                    .buttonStyle(.prominentCapsule)
                    .padding(.bottom, theme.density.length(Metrics.space16))
                    .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : theme.density.length(Metrics.space8))))
                    .help(String(localized: "Jump to Latest", bundle: .module))
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: theme.motion.sheet, bounce: 0), value: !follow && lines.count > seenCount)
            .onChange(of: lines.last?.id) {
                if follow { proxy.scrollTo("end", anchor: .bottom) }
            }
            .onChange(of: follow) { _, value in
                if value { proxy.scrollTo("end", anchor: .bottom) } else { seenCount = lines.count }
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
        }
    }

    /// The categorical hues, so each source keeps one color for as long as the view lists it.
    private func color(for index: Int) -> Color {
        let standardOrder = [0, 5, 3, 1, 4, 2, 6, 7]
        return theme.palette.kind(theme.palette.kinds == Theme.standard.palette.kinds ? standardOrder[index % standardOrder.count] : index)
    }
}

private struct LogRow: View {
    @Environment(\.theme) var theme
    let line: LogLine
    let query: String
    let timestamps: Bool
    let wrap: Bool
    let font: Font
    let sourceColor: Color?
    let sourceWidth: CGFloat
    let selected: Bool
    let highlight: ((String) -> AttributedString?)?

    private var tone: Color? {
        switch line.level {
        case .error: theme.palette.danger
        case .warning: theme.palette.warning
        case .normal: nil
        }
    }

    private var message: AttributedString {
        var text = AttributedString(line.message)
        if let tone { text.foregroundColor = tone } else if let highlighted = highlight?(line.message) { text = highlighted }
        for word in query.split(separator: " ") where !word.isEmpty {
            var start = text.startIndex
            while start < text.endIndex, let range = text[start...].range(of: word, options: .caseInsensitive) {
                text[range].backgroundColor = (theme.palette.warning == Theme.standard.palette.warning ? Color.yellow : theme.palette.warning).opacity(0.4)
                start = range.upperBound
            }
        }
        return text
    }

    var body: some View {
        let length = theme.density.length
        HStack(alignment: .firstTextBaseline, spacing: length(Metrics.space12)) {
            if timestamps {
                Text(line.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().second())
                    .foregroundStyle(RowSecondaryInk(resting: theme.palette.tertiaryInk))
                    .fixedSize()
            }
            if let sourceColor {
                Text(line.source)
                    .foregroundStyle(sourceColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: sourceWidth, alignment: .leading)
            }
            Text(message)
                .foregroundStyle(tone ?? theme.palette.ink)
                .fixedSize(horizontal: !wrap, vertical: true)
                .frame(maxWidth: wrap ? .infinity : nil, alignment: .leading)
        }
        .font(font)
        .textSelection(.enabled)
        .padding(.leading, length(Metrics.pageInset))
        .padding(.trailing, length(Metrics.pageInset))
        .padding(.vertical, length(Metrics.space3) / 2)
        .background(alignment: .leading) {
            if let tone { tone.frame(width: length(Metrics.space2)).padding(.leading, length(Metrics.pageInset) - length(Metrics.space10)) }
        }
        .modifier(RowSurface(selected: selected, radius: 0))
        .accessibilityElement(children: .combine)
    }
}
