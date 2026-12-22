import SwiftUI

// Shared pieces older than the "Revista" style: the row chevron, the yellow sticky note (cook mode
// keeps it) and the side menu in the first page's title.

/// The chevron at the end of a row that opens something.
struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(.footnote, weight: .semibold))
            .foregroundStyle(Theme.muted.opacity(0.7))
            .accessibilityHidden(true)
    }
}

/// The yellow sticky note with a family note in handwriting.
struct StickyNote: View {
    let text: String
    var tilt: Double = 3
    var width: CGFloat = 130

    var body: some View {
        Text(text)
            .font(.ktHand)
            .foregroundStyle(Theme.stickyInk)
            .lineLimit(4)
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(width: width, alignment: .topLeading)
            .background(Theme.sticky)
            .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
            .rotationEffect(.degrees(tilt))
            .accessibilityLabel("Notă: \(text)")
    }
}

/// The side switch in the navigation title of Acasă ("Rețete ⌄"): the system title
/// menu with Povești and Rețete.
struct AreaTitleMenu: View {
    @Environment(AreaModel.self) private var area

    var body: some View {
        @Bindable var area = area
        Picker("Partea aplicației", selection: $area.current) {
            Label("Rețete", systemImage: "fork.knife").tag(AppArea.recipes)
            Label("Povești", systemImage: "headphones").tag(AppArea.stories)
        }
    }
}

/// Today in words, above the day's dish: "marți, 1 decembrie".
enum NotebookDate {
    static func today(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "EEEE, d MMMM"
        return f.string(from: date)
    }
}

/// The title of the first page on both sides, with the side switch on it: tap "Rețete ⌄"
/// or "Povești ⌄" for the system menu with Povești and Rețete. Large at the top of a page, small in
/// the bar once the page scrolls, or as the bar's own title. In kid mode it is only the title.
struct AreaSwitchTitle: View {
    enum Size { case large, bar, small }

    let title: String
    var italic = false
    var size: Size = .large
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area

    var body: some View {
        if kid.active {
            label(chevron: false)
        } else {
            Menu { AreaTitleMenu() } label: { label(chevron: true) }
                .accessibilityLabel(title)
                .accessibilityHint("Alege între Povești și Rețete")
                // The other side takes a moment to appear: the tap is felt at once.
                .sensoryFeedback(.selection, trigger: area.current)
        }
    }

    private func label(chevron: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(Self.font(size, italic: italic))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            if chevron {
                // In a tinted circle, so it reads as a control and not as part of the title.
                Image(systemName: "chevron.down")
                    .font(Self.chevronFont(size))
                    .foregroundStyle(Theme.accent)
                    .frame(width: size == .small ? 20 : 28, height: size == .small ? 20 : 28)
                    .background(Circle().fill(Theme.accent.opacity(0.14)))
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + chevronLift }
            }
        }
        .contentShape(Rectangle())
    }

    /// Lifts the chevron to the middle of the letters.
    private var chevronLift: CGFloat {
        switch size {
        case .large: 11
        case .bar: 9
        case .small: 5
        }
    }

    static func font(_ size: Size, italic: Bool) -> Font {
        let style: Font.TextStyle = switch size {
        case .large: .largeTitle
        case .bar: .title
        case .small: .headline
        }
        let base = Font.system(style, design: .serif, weight: .semibold)
        return italic ? base.italic() : base
    }

    static func chevronFont(_ size: Size) -> Font {
        .system(size == .small ? .caption2 : .footnote, weight: .bold)
    }
}
