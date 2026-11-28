import SwiftUI

/// Where one step of a longer job stands.
public enum StepState: Equatable, Sendable {
    case waiting, active, complete, failed

    var title: String {
        switch self {
        case .waiting: String(localized: "Waiting", bundle: .module)
        case .active: String(localized: "In progress", bundle: .module)
        case .complete: String(localized: "Done", bundle: .module)
        case .failed: String(localized: "Failed", bundle: .module)
        }
    }
}

/// One step of a job the person is watching: its state as a mark in a fixed leading column (an empty ring, live dots, a check, or an exclamation mark), so every title stays on one line as the steps advance; then the title over an optional detail, the seconds it has taken, and at most one trailing command, which a failed step uses to offer its retry.
public struct StepRow<Action: View>: View {
    @Environment(\.theme) private var theme
    let title: Text
    var detail: Text?
    let state: StepState
    @ViewBuilder let action: Action
    @State private var started: Date?
    @State private var finished: Date?

    public init(title: Text, detail: Text? = nil, state: StepState, @ViewBuilder action: () -> Action) {
        self.title = title
        self.detail = detail
        self.state = state
        self.action = action()
    }

    public var body: some View {
        let length = theme.density.length
        HStack(spacing: length(Metrics.space12)) {
            mark
                .frame(width: length(Metrics.stepMark), height: length(Metrics.stepMark))
            VStack(alignment: .leading, spacing: length(Metrics.space3)) {
                title
                    .textRole(.rowTitle)
                    .foregroundStyle(state == .waiting ? theme.palette.secondaryInk : theme.palette.ink)
                    .lineLimit(1)
                if let detail {
                    detail
                        .textRole(.rowMeta)
                        .foregroundStyle(state == .failed ? theme.palette.danger : theme.palette.secondaryInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: length(Metrics.space8))
            HStack(spacing: length(Metrics.space10)) {
                elapsed
                action
                    .buttonStyle(.capsule)
            }
        }
        .padding(.horizontal, length(Metrics.space10))
        .frame(minHeight: detail == nil ? length(Metrics.nestedRowHeight) : length(Metrics.listRowHeight))
        .onChange(of: state, initial: true) { _, state in
            switch state {
            case .active:
                started = Date()
                finished = nil
            case .complete, .failed:
                if started != nil, finished == nil { finished = Date() }
            case .waiting:
                started = nil
                finished = nil
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(state.title))
    }

    @ViewBuilder private var mark: some View {
        switch state {
        case .waiting:
            Image(systemName: "circle")
                .font(.system(size: theme.density.length(Metrics.smallMark)))
                .foregroundStyle(theme.palette.tertiaryInk)
        case .active:
            DotMatrix()
        case .complete:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: theme.density.length(Metrics.stateMark)))
                .foregroundStyle(theme.palette.ok)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: theme.density.length(Metrics.stateMark)))
                .foregroundStyle(theme.palette.danger)
        }
    }

    @ViewBuilder private var elapsed: some View {
        if let started {
            Group {
                if let finished {
                    Text(Self.seconds(from: started, to: finished))
                } else {
                    TimelineView(.periodic(from: started, by: 1)) { context in
                        Text(Self.seconds(from: started, to: context.date))
                    }
                }
            }
            .textRole(.rowMeta)
            .monospacedDigit()
            .foregroundStyle(theme.palette.secondaryInk)
        }
    }

    private static func seconds(from start: Date, to end: Date) -> String {
        String(localized: "\(max(0, Int(end.timeIntervalSince(start))))s", bundle: .module)
    }
}

extension StepRow {
    public init(title: LocalizedStringKey, detail: LocalizedStringKey? = nil, state: StepState, @ViewBuilder action: () -> Action) {
        self.init(title: Text(title), detail: detail.map { Text($0) }, state: state, action: action)
    }
}

extension StepRow where Action == EmptyView {
    public init(title: Text, detail: Text? = nil, state: StepState) {
        self.init(title: title, detail: detail, state: state) { EmptyView() }
    }

    public init(title: LocalizedStringKey, detail: LocalizedStringKey? = nil, state: StepState) {
        self.init(title: Text(title), detail: detail.map { Text($0) }, state: state) { EmptyView() }
    }
}
