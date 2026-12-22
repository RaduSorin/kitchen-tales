import SwiftUI

// Shared pieces: the row chevron, the yellow sticky note of cook mode and the day in words.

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

/// Today in words, above the day's dish: "marți, 1 decembrie".
enum NotebookDate {
    static func today(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "EEEE, d MMMM"
        return f.string(from: date)
    }
}

