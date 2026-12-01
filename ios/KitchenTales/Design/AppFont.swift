import SwiftUI
import UIKit

/// The app's typefaces. Titles use the system serif (New York), body text the system font,
/// kids mode Baloo 2 and family notes Caveat. Fraunces and Figtree stay for the fixed-size
/// passport, album and cookbook PDF art.
/// Every style scales with Dynamic Type through `relativeTo:`.
enum AppFont {
    // PostScript names of the bundled fonts (Resources/Fonts, listed in UIAppFonts).
    static let display = "Fraunces-Regular"
    static let displaySemibold = "Fraunces-SemiBold"
    static let displayItalic = "Fraunces-SemiBoldItalic"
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

    static let all = [display, displaySemibold, displayItalic, body, bodySemibold, bodyBold, bodyHeavy,
                      kids, kidsSemibold, kidsHeavy, storyDisplay, hand]

    /// A UIKit font that follows Dynamic Type, falling back to the system font if the file is missing.
    static func uiFont(_ name: String, size: CGFloat, textStyle: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base)
    }

    /// The system serif (New York) for UIKit titles, following Dynamic Type.
    static func uiSerif(size: CGFloat, weight: UIFont.Weight, textStyle: UIFont.TextStyle) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        let base = system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base)
    }
}

extension Font {
    // Recipes side, style B "Caiet de familie": serif titles (New York), system body text.
    static let ktLargeTitle = Font.system(.largeTitle, design: .serif, weight: .semibold)
    static let ktTitle = Font.system(.title, design: .serif, weight: .semibold)
    static let ktTitle2 = Font.system(.title2, design: .serif, weight: .semibold)
    static let ktTitle3 = Font.system(.title3, design: .serif, weight: .semibold)
    static let ktBody = Font.body
    static let ktBodyEmphasis = Font.body.weight(.semibold)
    static let ktCallout = Font.callout
    static let ktButton = Font.body.weight(.semibold)
    static let ktFootnote = Font.footnote
    static let ktCaption = Font.caption
    /// Uppercase section labels ("RESTUL SĂPTĂMÂNII"), like grouped list headers.
    static let ktLabel = Font.system(.caption, weight: .semibold)
    /// Handwritten family notes ("de la bunica"), used sparingly.
    static let ktHand = Font.custom(AppFont.hand, size: 19, relativeTo: .callout)
    /// The italic serif of the stories side ("Cartea de seară", story quotes).
    static let ktStoryItalic = Font.system(.title, design: .serif, weight: .semibold).italic()

    // Stories side.
    static let ktKidsTitle = Font.custom(AppFont.kidsHeavy, size: 30, relativeTo: .largeTitle)
    static let ktKidsHeadline = Font.custom(AppFont.kidsSemibold, size: 20, relativeTo: .title3)
    static let ktKidsBody = Font.custom(AppFont.kids, size: 17, relativeTo: .body)
    static let ktStoryTitle = Font.custom(AppFont.storyDisplay, size: 24, relativeTo: .title)
}
