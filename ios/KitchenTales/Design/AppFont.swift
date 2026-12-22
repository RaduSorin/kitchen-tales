import SwiftUI
import UIKit

/// The app's typefaces: titles and quotes in Gelasio (a free serif with the shapes of Georgia),
/// body text in Figtree, kids mode in Baloo 2 and family notes in Caveat. The cook mode screen keeps the
/// system fonts it was designed with.
/// Every style scales with Dynamic Type through `relativeTo:`.
enum AppFont {
    // PostScript names of the bundled fonts (Resources/Fonts, listed in UIAppFonts).
    static let display = "Gelasio-Regular"
    static let displaySemibold = "Gelasio-SemiBold"
    static let displayItalic = "Gelasio-SemiBoldItalic"
    static let displayRegularItalic = "Gelasio-Italic"
    static let body = "Figtree-Regular"
    static let bodySemibold = "Figtree-SemiBold"
    static let bodyBold = "Figtree-Bold"
    static let bodyHeavy = "Figtree-ExtraBold"
    static let kids = "Baloo2-Regular"
    static let kidsSemibold = "Baloo2-SemiBold"
    static let kidsHeavy = "Baloo2-ExtraBold"
    static let storyDisplay = "YoungSerif-Regular"
    /// Handwriting, for the passport and the sticker album (as on the web).
    static let hand = "Caveat-Bold"

    static let all = [display, displaySemibold, displayItalic, displayRegularItalic, body, bodySemibold, bodyBold, bodyHeavy,
                      kids, kidsSemibold, kidsHeavy, storyDisplay, hand]

    /// A UIKit font that follows Dynamic Type, falling back to the system font if the file is missing.
    static func uiFont(_ name: String, size: CGFloat, textStyle: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base)
    }

    /// The title serif for UIKit titles, following Dynamic Type.
    static func uiSerif(size: CGFloat, textStyle: UIFont.TextStyle) -> UIFont {
        uiFont(display, size: size, textStyle: textStyle)
    }

    /// The bundled Figtree cut for a weight (each weight is its own file).
    static func bodyName(_ weight: Font.Weight) -> String {
        switch weight {
        case .medium, .semibold: bodySemibold
        case .bold: bodyBold
        case .heavy, .black: bodyHeavy
        default: body
        }
    }

    /// The bundled Gelasio cut for a weight.
    static func displayName(_ weight: Font.Weight, italic: Bool) -> String {
        let light = weight == .regular || weight == .light
        if italic { return light ? displayRegularItalic : displayItalic }
        return light ? display : displaySemibold
    }

    /// The system's default point size of a text style, which Dynamic Type then scales.
    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }
}

extension Font {
    /// Body text and controls: Figtree at a system text style, following Dynamic Type.
    static func kt(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .custom(AppFont.bodyName(weight), size: AppFont.size(style), relativeTo: style)
    }

    /// Titles and quotes: Gelasio at a system text style, following Dynamic Type.
    static func ktSerif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        .custom(AppFont.displayName(weight, italic: italic), size: AppFont.size(style), relativeTo: style)
    }

    static let ktLargeTitle = Font.ktSerif(.largeTitle)
    static let ktTitle = Font.ktSerif(.title)
    static let ktTitle2 = Font.ktSerif(.title2)
    static let ktTitle3 = Font.ktSerif(.title3)
    static let ktBody = Font.kt(.body)
    static let ktBodyEmphasis = Font.kt(.body, .semibold)
    static let ktCallout = Font.kt(.callout)
    static let ktButton = Font.kt(.body, .semibold)
    static let ktFootnote = Font.kt(.footnote)
    static let ktCaption = Font.kt(.caption)
    /// Uppercase section labels ("RESTUL SĂPTĂMÂNII"), like grouped list headers.
    static let ktLabel = Font.kt(.caption, .bold)
    /// Handwritten family notes ("de la bunica"), used sparingly.
    static let ktHand = Font.custom(AppFont.hand, size: 19, relativeTo: .callout)
    /// The italic serif of the stories side ("Povești", story titles and quotes).
    static let ktStoryItalic = Font.ktSerif(.title, italic: true)

    // Stories side.
    static let ktKidsTitle = Font.custom(AppFont.kidsHeavy, size: 30, relativeTo: .largeTitle)
    static let ktKidsHeadline = Font.custom(AppFont.kidsSemibold, size: 20, relativeTo: .title3)
    static let ktKidsBody = Font.custom(AppFont.kids, size: 17, relativeTo: .body)
    static let ktStoryTitle = Font.ktSerif(.title2)
}
