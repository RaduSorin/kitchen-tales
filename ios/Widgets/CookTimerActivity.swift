import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The cooking timers on the Lock Screen and in the Dynamic Island.
struct CookTimerActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CookTimerAttributes.self) { context in
            CookLockView(attributes: context.attributes, clocks: context.state.clocks, isStale: context.isStale)
                .activityBackgroundTint(Theme.background)
                .activitySystemActionForegroundColor(Theme.accent)
                .widgetURL(WLinks.cook(context.state.clocks.first?.step ?? 0))
        } dynamicIsland: { context in
            CookIsland.make(attributes: context.attributes, clocks: context.state.clocks, isStale: context.isStale)
        }
    }
}

struct CookCountdown: View {
    let clock: CookTimerAttributes.Clock
    let isStale: Bool
    var size: CGFloat = 38

    var body: some View {
        Group {
            switch clock.phase(isStale: isStale) {
            case .done:
                Text("Gata")
            case .running(let interval):
                Text(timerInterval: interval, countsDown: true)
                    .multilineTextAlignment(.trailing)
            case .paused(let left):
                HStack(spacing: 3) {
                    Image(systemName: "pause.fill").font(.caption2)
                    Text(WidgetRules.clock(left))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("În pauză, \(WidgetRules.clock(left)) rămase")
            }
        }
        .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(Theme.accent)
        .lineLimit(1)
        .minimumScaleFactor(0.55)
    }
}

struct CookProgressLine: View {
    let clock: CookTimerAttributes.Clock
    let isStale: Bool

    var body: some View {
        Group {
            switch clock.phase(isStale: isStale) {
            case .done:
                ProgressView(value: 1.0)
            case .running(let interval):
                ProgressView(timerInterval: interval, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            case .paused(let left):
                ProgressView(value: Double(max(0, clock.total - left)), total: Double(max(1, clock.total)))
            }
        }
        .progressViewStyle(.linear)
        .tint(Theme.accent)
        .accessibilityHidden(true)
    }
}

/// The buttons under one timer: Pauză / Continuă and +1 min, or +1 min and "Pasul 4" once it rang.
struct CookButtons: View {
    let clock: CookTimerAttributes.Clock
    let stepCount: Int
    let isStale: Bool

    private var addMinute: some View {
        Button(intent: CookTimerAddMinuteIntent(step: clock.step)) { CookPill(title: "+1 min") }
            .buttonStyle(.plain)
            .accessibilityLabel("Adaugă un minut la pasul \(clock.step + 1)")
    }

    var body: some View {
        HStack(spacing: 8) {
            if clock.phase(isStale: isStale) == .done {
                addMinute
                if let url = WLinks.cook(min(clock.step + 1, stepCount - 1)) {
                    Link(destination: url) {
                        CookPill(title: Self.nextTitle(clock, stepCount: stepCount), primary: true)
                    }
                }
            } else {
                Button(intent: CookTimerPauseIntent(step: clock.step, resume: !clock.isRunning)) {
                    CookPill(title: clock.isRunning ? "Pauză" : "Continuă", primary: true)
                }
                .buttonStyle(.plain)
                addMinute
            }
        }
    }
}

extension CookButtons {
    /// "Pasul 4", or "Ultimul pas" on the last step.
    static func nextTitle(_ c: CookTimerAttributes.Clock, stepCount: Int) -> String {
        c.step + 1 < stepCount ? "Pasul \(c.step + 2)" : "Ultimul pas"
    }
}

struct CookPill: View {
    let title: String
    var primary = false

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(primary ? Theme.onAccent : Theme.text)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(primary ? Theme.accent : Theme.surface2, in: Capsule())
    }
}

/// A missing photo still leaves the compact Island with a cooking symbol.
struct CookThumb: View {
    let name: String?
    var side: CGFloat = 28
    var corner: CGFloat?

    var body: some View {
        WPhoto(name: name)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: corner ?? side / 2, style: .continuous))
    }
}

/// The Lock Screen card.
struct CookLockView: View {
    let attributes: CookTimerAttributes
    let clocks: [CookTimerAttributes.Clock]
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                CookThumb(name: attributes.photo)
                Text(attributes.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(CookActivityText.corner(clocks, stepCount: attributes.stepCount))
                    .font(.ktLabel)
                    .lineLimit(1)
                    .layoutPriority(1)
                    .foregroundStyle(Theme.muted)
            }
            if clocks.count > 1 {
                CookRows(clocks: Array(clocks.prefix(2)), isStale: isStale)
            } else if let clock = clocks.first {
                CookSingle(clock: clock, stepCount: attributes.stepCount, isStale: isStale)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// One timer: what to do now on the left, the time on the right, the line and the buttons.
private struct CookSingle: View {
    @Environment(\.dynamicTypeSize) private var size
    let clock: CookTimerAttributes.Clock
    let stepCount: Int
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(clock.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(size > .large || !clock.detail.isEmpty ? 1 : 2)
                    if size <= .large { detail }
                }
                Spacer(minLength: 4)
                CookCountdown(clock: clock, isStale: isStale)
                    .frame(maxWidth: 150, alignment: .trailing)
            }
            .padding(.top, 4)
            CookProgressLine(clock: clock, isStale: isStale).padding(.top, 6)
            CookButtons(clock: clock, stepCount: stepCount, isStale: isStale).padding(.top, 6)
        }
    }

    @ViewBuilder private var detail: some View {
        if clock.phase(isStale: isStale) == .done {
            Text("Timpul a expirat").lineLimit(1).font(.ktCaption).foregroundStyle(Theme.muted)
        } else if !clock.detail.isEmpty {
            Text(clock.detail).font(.ktCaption).foregroundStyle(Theme.muted).lineLimit(1)
        }
    }
}

/// Two timers, one under the other, the one ending first on top; no buttons, so they fit.
private struct CookRows: View {
    let clocks: [CookTimerAttributes.Clock]
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(clocks, id: \.step) { clock in
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Pasul \(clock.step + 1) · \(clock.title)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        CookCountdown(clock: clock, isStale: isStale, size: 30)
                            .frame(maxWidth: 110, alignment: .trailing)
                    }
                    CookProgressLine(clock: clock, isStale: isStale)
                }
            }
        }
        .padding(.top, 6)
    }
}

/// The Dynamic Island: photo and time when small, the Lock Screen's buttons when held.
@MainActor
enum CookIsland {
    static func make(attributes: CookTimerAttributes, clocks: [CookTimerAttributes.Clock], isStale: Bool) -> DynamicIsland {
        let first = clocks.first
        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                CookThumb(name: attributes.photo, side: 42, corner: 12).padding(.leading, 4)
            }
            DynamicIslandExpandedRegion(.trailing) {
                if let first {
                    CookCountdown(clock: first, isStale: isStale, size: 34)
                        .frame(maxWidth: 120, alignment: .trailing)
                        .padding(.trailing, 4)
                }
            }
            DynamicIslandExpandedRegion(.center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(attributes.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    if let first {
                        Text("Pasul \(first.step + 1) · \(first.title)")
                            .font(.ktCaption)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            DynamicIslandExpandedRegion(.bottom) {
                if let first {
                    VStack(spacing: 12) {
                        CookProgressLine(clock: first, isStale: isStale)
                        CookButtons(clock: first, stepCount: attributes.stepCount, isStale: isStale)
                    }
                    .padding(.top, 8)
                }
            }
        } compactLeading: {
            CookThumb(name: attributes.photo, side: 24)
        } compactTrailing: {
            if let first {
                CookCountdown(clock: first, isStale: isStale, size: 16)
                    .frame(width: 52, alignment: .trailing)
            }
        } minimal: {
            if let first {
                switch first.phase(isStale: isStale) {
                case .running(let interval):
                    ProgressView(timerInterval: interval, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.circular)
                    .tint(Theme.accent)
                    .accessibilityLabel("Timp rămas")
                case .paused:
                    Image(systemName: "pause.fill").foregroundStyle(Theme.accent)
                        .accessibilityLabel("Cronometru în pauză")
                case .done:
                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                        .accessibilityLabel("Timpul a expirat")
                }
            }
        }
        .widgetURL(WLinks.cook(first?.step ?? 0))
        .keylineTint(Theme.accent)
    }
}
