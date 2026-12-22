import SwiftUI

// Building blocks of style B "Caiet de familie": grouped lists on paper, a polaroid photo, the
// yellow sticky note for family notes and the side menu in the navigation title. Controls stay
// the system's; only the paper, the photos and the notes are playful.

/// A grouped list section on a ScrollView page: an uppercase header and rows on a card, with
/// hairlines between them, like an inset grouped `List`.
struct NotebookGroup<Content: View>: View {
    var title: String?
    var trailing: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title.uppercased(with: Locale(identifier: "ro")))
                        .font(.ktLabel)
                        .tracking(0.8)
                        .foregroundStyle(Theme.muted)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let trailing {
                        Text(trailing).font(.ktHand).foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 16)
            }
            VStack(spacing: 0) { content }
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border.opacity(0.7), lineWidth: 0.5))
        }
    }
}

/// The hairline between two rows of a `NotebookGroup`, inset from the leading edge.
struct NotebookDivider: View {
    var inset: CGFloat = 16
    var body: some View {
        Rectangle().fill(Theme.border).frame(height: 0.5).padding(.leading, inset)
    }
}

/// The chevron at the end of a row that opens something.
struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(.footnote, weight: .semibold))
            .foregroundStyle(Theme.muted.opacity(0.7))
            .accessibilityHidden(true)
    }
}

/// A photo in a white polaroid frame with a handwritten caption, slightly tilted.
struct Polaroid<Photo: View>: View {
    var caption: String?
    var tilt: Double = -2
    @ViewBuilder var photo: Photo

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            photo
                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
            if let caption {
                Text(caption)
                    .font(.ktHand)
                    .foregroundStyle(Color(hex: 0x2B2A26))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 4)
            }
        }
        .padding(10)
        .padding(.bottom, caption == nil ? 14 : 4)
        .background(Color(hex: 0xFFFEFA))
        .shadow(color: .black.opacity(0.14), radius: 10, y: 6)
        .rotationEffect(.degrees(tilt))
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

/// The side switch in the navigation title of Acasă ("Caietul de rețete ⌄"): the system title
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

/// Today in words, for the handwritten line under a title: "marți, 1 decembrie".
enum NotebookDate {
    static func today(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "EEEE, d MMMM"
        return f.string(from: date)
    }
}

/// The title of the first page on both sides, with the side switch on it: tap "Caietul de rețete ⌄"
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
