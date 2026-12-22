import SwiftUI

// Building blocks shared by the two sides: section titles, the hairline, questions, chips, fields
// and rows. They take the side's colours from `\.tales`.

/// A section title in the serif with an optional link at the right ("Urmează … Coada").
struct SectionHeading: View {
    let title: String
    var link: String?
    /// The link opens a page (else it acts here), so it gets a small arrow.
    var opens = false
    var action: () -> Void = {}
    @Environment(\.tales) private var tales

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.ktTitle2)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let link {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(link).font(.kt(.subheadline, .bold))
                        if opens { Image(systemName: "chevron.right").font(.system(.caption2, weight: .bold)) }
                    }
                    .foregroundStyle(SidePalette.of(tales: tales).accent)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(link), \(title)")
            }
        }
    }
}

/// The hairline between rows on the page.
struct PageRule: View {
    @Environment(\.tales) private var tales

    var body: some View {
        Rectangle().fill(SidePalette.of(tales: tales).border).frame(height: 1).accessibilityHidden(true)
    }
}

/// The small capitals above a title ("REȚETĂ NOUĂ").
struct PageKicker: View {
    let text: String
    @Environment(\.tales) private var tales

    var body: some View {
        Text(text.uppercased(with: Locale(identifier: "ro")))
            .font(.ktLabel).tracking(1.4)
            .foregroundStyle(SidePalette.of(tales: tales).accent)
    }
}

/// The top of a page that asks for something: the kicker, the question in the big serif and a
/// line under it.
struct PageQuestion: View {
    let kicker: String
    let title: String
    var text: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PageKicker(text: kicker)
            Text(title)
                .font(.ktLargeTitle)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let text {
                Text(text)
                    .font(.ktCallout)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A choice as a capsule: filled when chosen, outlined otherwise.
struct PageChip: View {
    let title: String
    let on: Bool
    let choose: () -> Void
    @Environment(\.tales) private var tales

    var body: some View {
        let palette = SidePalette.of(tales: tales)
        Button { Haptics.select(); choose() } label: {
            Text(title)
                .font(.kt(.subheadline, .semibold))
                .foregroundStyle(on ? palette.onAccent : Theme.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(Capsule().fill(on ? palette.action : palette.surface))
                .overlay(Capsule().strokeBorder(on ? Color.clear : palette.border))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A labelled text field on the page (the keyboard's microphone dictates).
struct PageField: View {
    let label: String
    @Binding var text: String
    var placeholder = ""
    @Environment(\.tales) private var tales

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.ktTitle3).foregroundStyle(Theme.text)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.muted))
                .font(.ktBody)
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(minHeight: 50)
                .fieldBox(tales: tales)
                .accessibilityLabel(label)
        }
    }
}

/// A row that leads somewhere: a drawing or a symbol, the name in serif, what it does, a chevron.
struct PageLinkRow<Art: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let art: () -> Art

    var body: some View {
        HStack(spacing: 16) {
            art().frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.ktTitle3).foregroundStyle(Theme.text)
                Text(detail).font(.ktFootnote).foregroundStyle(Theme.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            RowChevron()
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The box with a hairline around something you write in. Not tied to the main actor, so
    /// the photo picker's label can use it too.
    nonisolated func fieldBox(tales: Bool = false) -> some View {
        background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tales ? Theme.Tale.surface : Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(tales ? Theme.Tale.border : Theme.border))
    }
}

extension View {
    /// The navigation bar over a picture that starts at the top of the screen. While `on`, nothing
    /// is drawn behind the bar: iOS 26 would otherwise lay a milky band over the picture.
    @ViewBuilder func barOverArt(_ on: Bool) -> some View {
        if #available(iOS 26, *) {
            self.toolbarBackground(on ? .hidden : .automatic, for: .navigationBar)
                .toolbarColorScheme(on ? .dark : nil, for: .navigationBar)
                .scrollEdgeEffectHidden(on, for: .top)
        } else {
            self.toolbarBackground(on ? .hidden : .automatic, for: .navigationBar)
                .toolbarColorScheme(on ? .dark : nil, for: .navigationBar)
        }
    }

    /// A bar button over a picture is cream; on the page it has the accent.
    func barTint(onArt: Bool) -> some View {
        tint(onArt ? Theme.Art.text : Theme.accent)
    }
}
