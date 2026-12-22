import SwiftUI
import UIKit
import WidgetKit

/// Only full-colour widgets get the paper. Keep the system's foreground
/// and background together in tinted, clear and StandBy presentations.
struct WPaper: View {
    let palette: FamilyPalette
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        if mode == .fullColor { FamilyPaper(palette: palette) }
        else { Color.clear }
    }
}

/// In a monochrome rendering, filling both title and capsule with the
/// system tint would erase the label. An outline leaves the glyphs legible.
struct WPrimaryAction: ViewModifier {
    let palette: FamilyPalette
    @Environment(\.widgetRenderingMode) private var mode

    func body(content: Content) -> some View {
        if mode == .fullColor {
            content.foregroundStyle(palette.onAccent)
                .background(palette.accent, in: Capsule())
        } else {
            content.foregroundStyle(.primary)
                .overlay(Capsule().strokeBorder(lineWidth: 1.5))
        }
    }
}

struct WKicker: View {
    let text: String
    var palette: FamilyPalette = .kitchen

    var body: some View {
        Text(text)
            .font(.ktLabel)
            .foregroundStyle(palette.accent)
            .lineLimit(1)
            .widgetAccentable()
    }
}

/// No title or action depends on the brightness or availability of a photo.
struct WPhoto: View {
    let name: String?
    var palette: FamilyPalette = .kitchen
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        palette.secondarySurface.opacity(mode == .fullColor ? 1 : 0.14).overlay {
            if mode == .fullColor, let name, let image = UIImage(contentsOfFile: WidgetFiles.imageURL(name).path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: palette == .stories ? "moon.stars.fill" : "fork.knife")
                    .font(.title3)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(palette.accent)
                    .widgetAccentable()
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// The title always has its own strip of paper. At larger sizes give the
/// space of the illustration to the title and keep the playback control.
struct WSmallCard<Action: View>: View {
    let palette: FamilyPalette
    let image: String?
    let kicker: String
    let title: String
    var progress: Double? = nil
    let action: () -> Action
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if size >= .xxLarge {
                    WKicker(text: kicker, palette: palette)
                    Spacer(minLength: 0)
                } else {
                    WPhoto(name: image, palette: palette)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                action()
            }
            if size < .xxLarge { WKicker(text: kicker, palette: palette) }
            WTitle(title: title, palette: palette)
            if let progress { WProgress(value: progress) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(12)
    }
}

struct WTitle: View {
    let title: String
    let palette: FamilyPalette

    var body: some View {
        Text(title)
            .font(palette == .stories ? .system(.headline, design: .serif, weight: .bold) : .headline)
            .foregroundStyle(palette.ink)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .layoutPriority(1)
    }
}

struct WMediumCard<Content: View>: View {
    let palette: FamilyPalette
    let image: String?
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 12) {
                if size < .xxLarge {
                    WPhoto(name: image, palette: palette)
                        .frame(width: proxy.size.width * 0.32)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 4) { content() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .padding(12)
    }
}

struct WProgress: View {
    let value: Double

    var body: some View {
        let fraction = min(1, max(0, value))
        ProgressView(value: fraction)
            .progressViewStyle(.linear)
            .tint(FamilyPalette.stories.accent)
            .accessibilityLabel("Ascultat")
            .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

struct WOpenApp: View {
    let palette: FamilyPalette
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WKicker(text: palette == .stories ? "Povești" : "Ce gătim azi", palette: palette)
            Text(text).font(.ktCallout).foregroundStyle(palette.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(14)
        .accessibilityElement(children: .combine)
    }
}
