import SwiftUI

// Shared grouped sections and legacy recipe stationery.

/// A grouped list on the paper of its parent section.
struct NotebookGroup<Content: View>: View {
    var title: String?
    var trailing: String?
    var palette: FamilyPalette = .kitchen
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                FamilyHeading(title: title, palette: palette) {
                    if let trailing { Text(trailing).monospacedDigit() }
                }
            }
            VStack(spacing: 0) { content }
                .background(palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        }
    }
}

/// The hairline between two rows of a `NotebookGroup`, inset from the leading edge.
struct NotebookDivider: View {
    var inset: CGFloat = 16
    var palette: FamilyPalette = .kitchen
    var body: some View {
        Rectangle().fill(palette.ink.opacity(0.16)).frame(height: 0.5).padding(.leading, inset)
    }
}

/// The chevron at the end of a row that opens something.
struct RowChevron: View {
    var palette: FamilyPalette = .kitchen
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(.footnote, weight: .semibold))
            .foregroundStyle(palette.muted)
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
    var font: Font = .ktHand
    /// nil shows the whole note.
    var lines: Int? = 4

    var body: some View {
        Text(text)
            .font(font)
            .foregroundStyle(Theme.stickyInk)
            .lineLimit(lines)
            .fixedSize(horizontal: false, vertical: lines == nil)
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(width: width, alignment: .topLeading)
            .background(Theme.sticky)
            .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
            .rotationEffect(.degrees(tilt))
            .accessibilityLabel("Notă: \(text)")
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
