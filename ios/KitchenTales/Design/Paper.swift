import SwiftUI
import UIKit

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
