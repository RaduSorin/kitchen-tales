import SwiftUI

// Building blocks of the "Revista" style: the magazine's section titles, the hairline and the
// button that sits on a story's picture.

/// A section title in the serif with an optional paprika link at the right ("Urmează … Coada").
struct SectionHeading: View {
    let title: String
    var link: String?
    var action: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.ktTitle2)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let link {
                Button(action: action) {
                    Text(link)
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.accent)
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
    var body: some View {
        Rectangle().fill(Theme.border).frame(height: 1).accessibilityHidden(true)
    }
}

/// The one big button over a picture: a cream capsule with ink on it.
struct ArtButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ktButton)
            .foregroundStyle(Theme.Art.ink)
            .padding(.horizontal, 24)
            .frame(minHeight: 48)
            .background(Capsule().fill(Theme.Art.text))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// A round cream button face over a picture (close, ⋯), 44 points to touch.
struct ArtCircleIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.Art.ink)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Theme.Art.text.opacity(0.92)))
            .contentShape(Circle())
    }
}
