import SwiftUI
import UIKit

enum FamilyPalette: Hashable {
    case kitchen, stories

    /// Fixed colors for lettering on dark artwork, independent of system appearance.
    static let coverGold = Color(hex: 0xFFDA8B)
    static let coverIvory = Color(hex: 0xFFF9EE)

    var accent: Color { self == .kitchen ? Theme.accent : Color(light: 0x215B60, dark: 0xFFDA8B) }
    var ink: Color { self == .kitchen ? Theme.text : Color(light: 0x18363A, dark: 0xF9F4E9) }
    var muted: Color { self == .kitchen ? Theme.muted : Color(light: 0x446165, dark: 0xBED3D4) }
    var paper: Color { self == .kitchen ? Theme.background : Color(light: 0xFAF3E6, dark: 0x11262D) }
    var surface: Color { self == .kitchen ? Theme.surface : Color(light: 0xFFFCF6, dark: 0x1C373D) }
    var onAccent: Color { self == .kitchen ? Theme.onAccent : Color(light: 0xFFFFFF, dark: 0x11262D) }
    var secondarySurface: Color { self == .kitchen ? Theme.surface2 : Color(light: 0xDFEAE5, dark: 0x254148) }
    var photoInk: Color { Color(hex: self == .kitchen ? 0x402619 : 0x113B40) }
}

/// The two halves of the C3 drawing are independent tiles. Decode each once.
struct FamilyPaper: View {
    let palette: FamilyPalette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let tiles: [FamilyPalette: UIImage] = {
        guard let source = UIImage(named: "FamilyPatterns")?.cgImage else { return [:] }
        let width = source.width / 2
        var result: [FamilyPalette: UIImage] = [:]
        for palette in [FamilyPalette.kitchen, .stories] {
            let rect = CGRect(x: palette == .stories ? width : 0, y: 0, width: width, height: source.height)
            if let crop = source.cropping(to: rect) {
                result[palette] = UIImage(cgImage: crop, scale: CGFloat(width) / 390, orientation: .up)
            }
        }
        return result
    }()

    var body: some View {
        let dark = scheme == .dark
        palette.paper.overlay {
            if contrast == .standard && !reduceTransparency {
                Image(uiImage: PaperGrain.tile(dark: dark)).resizable(resizingMode: .tile)
                if let tile = Self.tiles[palette] {
                    let pattern = Image(uiImage: tile).resizable(resizingMode: .tile)
                    Group {
                        if dark { pattern.colorInvert().blendMode(.screen) }
                        else { pattern.blendMode(.multiply) }
                    }
                    .opacity(dark ? 0.11 : (palette == .kitchen ? 0.12 : 0.085))
                }
            }
        }
        .compositingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The paper of the family notebook (style B): the page color with a faint grain, drawn once
/// into a small tile and repeated.
struct PaperBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Theme.background
            .overlay {
                if contrast == .standard && !reduceTransparency {
                    Image(uiImage: PaperGrain.tile(dark: scheme == .dark))
                        .resizable(resizingMode: .tile)
                        .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea()
    }
}

enum PaperGrain {
    @MainActor private static var cache: [Bool: UIImage] = [:]

    /// A 160 pt square of scattered specks. The specks come from a fixed seed, so every
    /// launch draws the same paper.
    @MainActor static func tile(dark: Bool) -> UIImage {
        if let image = cache[dark] { return image }
        let side: CGFloat = 160
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            var seed: UInt64 = 0x5EED_CA1E
            func next() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
            }
            let speck: UIColor = dark ? .white : UIColor(red: 0.17, green: 0.16, blue: 0.13, alpha: 1)
            for _ in 0..<900 {
                let x = next() * side
                let y = next() * side
                let size = 0.5 + next() * 1.1
                let alpha = (dark ? 0.025 : 0.045) * (0.4 + next())
                speck.withAlphaComponent(alpha).setFill()
                context.fill(CGRect(x: x, y: y, width: size, height: size))
            }
        }
        cache[dark] = image
        return image
    }
}

extension View {
    /// The notebook paper behind a screen, with list backgrounds cleared so it shows through.
    func paperBackground() -> some View {
        background { PaperBackground() }
            .scrollContentBackground(.hidden)
    }
}
