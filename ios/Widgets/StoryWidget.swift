import AppIntents
import SwiftUI
import WidgetKit

/// "Povestea de diseară": the story "Ora de culcare" would start tonight, with "Ascultă".
struct TonightStoryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.story, provider: KitchenProvider()) { entry in
            TonightStoryView(entry: entry)
        }
        .configurationDisplayName("Povestea de diseară")
        .description("Povestea de la ora de culcare. „Ascultă” o pornește direct.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct TonightStoryView: View {
    let entry: KitchenEntry
    @Environment(\.widgetFamily) private var family

    private var s: WidgetSnapshot { entry.snapshot }
    private var first: WidgetSnapshot.StoryItem? { s.tonight.first }

    var body: some View {
        content
            .widgetURL(WLinks.story(first?.id))
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium { WPaper(palette: .stories) } else { AccessoryWidgetBackground() }
            }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryRectangular: TonightRectangular(story: first, signedIn: s.signedIn, bedtime: WidgetRules.bedtimeToday(s, now: entry.date))
        case .accessoryCircular: TonightCircular(bedtime: WidgetRules.bedtimeToday(s, now: entry.date))
        case .accessoryInline: Text(Self.inline(s, now: entry.date))
        default:
            if !s.signedIn {
                WOpenApp(palette: .stories, text: "Intră în cont pentru a asculta povești.")
            } else if let first {
                if family == .systemMedium {
                    TonightMedium(story: first, next: s.tonight.dropFirst().first?.title,
                                  kicker: WidgetRules.tonightKicker(s, now: entry.date))
                } else {
                    WSmallCard(palette: .stories, image: first.image,
                               kicker: first.progress == nil ? "Diseară" : "Continuă",
                               title: first.title, progress: first.progress) {
                        TonightPlay(story: first, compact: true)
                    }
                }
            } else {
                WOpenApp(palette: .stories, text: "Adaugă prima poveste din aplicație.")
            }
        }
    }

    /// "Culcarea la 20:30", or "Diseară: Regele Leu".
    static func inline(_ s: WidgetSnapshot, now: Date) -> String {
        guard s.signedIn else { return "Povești · Intră în cont" }
        if let time = WidgetRules.bedtimeToday(s, now: now) { return "Culcarea la \(time)" }
        return s.tonight.first.map { "Diseară: \($0.title)" } ?? "Povești"
    }
}

/// Both sizes expose the same resume action. A preview has no playable id.
private struct TonightPlay: View {
    let story: WidgetSnapshot.StoryItem
    var compact = false
    private let palette = FamilyPalette.stories

    var body: some View {
        if !story.id.isEmpty {
            Button(intent: PlayTonightIntent(storyId: story.id)) {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                    if !compact { Text(story.progress == nil ? "Ascultă" : "Continuă") }
                }
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, compact ? 0 : 14)
                .frame(minWidth: 44, minHeight: 44)
                .modifier(WPrimaryAction(palette: palette))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(story.progress == nil ? "Ascultă \(story.title)" : "Continuă \(story.title)")
        }
    }
}

private struct TonightMedium: View {
    let story: WidgetSnapshot.StoryItem
    let next: String?
    let kicker: String
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        WMediumCard(palette: .stories, image: story.image) {
            if size < .xxLarge { WKicker(text: kicker, palette: .stories) }
            WTitle(title: story.title, palette: .stories)
            if let progress = story.progress {
                WProgress(value: progress)
            } else if size <= .large, !story.detail.isEmpty {
                Text(story.detail).font(.ktCaption).foregroundStyle(FamilyPalette.stories.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                TonightPlay(story: story).layoutPriority(1)
                if size <= .large, let next {
                    Text("Apoi · \(next)")
                        .font(.ktCaption)
                        .foregroundStyle(FamilyPalette.stories.muted)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Lock Screen: "Diseară / Regele Leu / 20:30 · 9 min".
private struct TonightRectangular: View {
    let story: WidgetSnapshot.StoryItem?
    let signedIn: Bool
    let bedtime: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Diseară").font(.headline)
            Text(story?.title ?? (signedIn ? "Nicio poveste" : "Intră în cont")).lineLimit(1)
            let detail = Self.line(story, bedtime: bedtime)
            if !detail.isEmpty { Text(detail).foregroundStyle(.secondary).lineLimit(1) }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .widgetAccentable()
    }

    static func line(_ story: WidgetSnapshot.StoryItem?, bedtime: String?) -> String {
        [bedtime, story?.minutes].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Lock Screen, round: the moon and the bedtime.
private struct TonightCircular: View {
    let bedtime: String?

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "moon.fill").font(.system(size: 18, weight: .semibold))
            Text(bedtime ?? "Povești")
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .widgetAccentable()
    }
}
