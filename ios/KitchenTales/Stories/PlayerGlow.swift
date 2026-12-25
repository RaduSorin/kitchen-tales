import CoreImage
import SwiftUI

/// The colours of one story in the player's ground, and how much of them shows.
struct GlowLayer: Identifiable {
    let story: Story
    let light: CoverLight?
    /// 1 for the story playing; a neighbour's grows as its cover is dragged in.
    let strength: Double
    let front: Bool
    var id: String { story.id }

    /// The neighbour coming in covers the story playing by as much as the covers have moved.
    static func strength(place: Int, shift: CGFloat, step: CGFloat) -> Double {
        if place == 0 { return 1 }
        guard step > 0 else { return 0 }
        return min(1, max(0, Double(-shift * CGFloat(place) / step)))
    }
}

/// The player's ground: the cover's own colours, blurred over the whole page. While a cover is
/// dragged the colours of the next one come in with it.
struct PlayerGround: View {
    let layers: [GlowLayer]
    /// The story changed under the finger, so its colours are already here.
    let dragged: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if opaque || contrast == .increased {
            FamilyPaper(palette: .stories).ignoresSafeArea()
        } else {
            let change: Animation? = dragged || reduceMotion ? nil : .easeInOut(duration: 0.8)
            ZStack {
                Color.black
                ForEach(layers) { layer in
                    StoryGlow(scene: CoverScene.of(layer.story), glow: layer.light)
                        .opacity(layer.strength)
                        .zIndex(layer.front ? 1 : 0)
                }
            }
            .animation(change, value: layers.first?.id)
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }
}

/// One cover's colours over the whole page.
private struct StoryGlow: View {
    let scene: CoverScene
    let glow: CoverLight?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            drawn
            if let glow {
                Color.clear
                    .overlay { picture(glow) }
                    .clipped()
                    .id(glow.id)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: glow?.id)
    }

    /// A story without a picture glows from the colours of its drawn cover.
    private var drawn: some View {
        LinearGradient(colors: [Color(hex: scene.top), Color(hex: scene.bottom), Color(hex: scene.hill)],
                       startPoint: .top, endPoint: .bottom)
            .overlay { Color.black.opacity(0.4) }
    }

    /// Black over the picture, more of it for a bright cover, so the white text stays readable.
    private func picture(_ glow: CoverLight) -> some View {
        Image(uiImage: glow.image)
            .resizable()
            .interpolation(.high)
            .overlay { Color.black.opacity(glow.shade) }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.3)], startPoint: .center, endPoint: .bottom)
            }
    }
}

/// A cover blurred once into a tiny picture. Scaled up it looks like a live blur of the cover, but
/// costs nothing while the player stays open for a whole story.
struct CoverLight: Sendable {
    let id = UUID()
    let image: UIImage
    /// How much black goes over it (0 to 1).
    let shade: Double

    private static let side = 96

    /// White text needs a ground no brighter than this (0 to 1) for a contrast of 4.5 to 1.
    static func shade(brightest: Double) -> Double {
        guard brightest > 0 else { return 0.15 }
        return min(0.62, max(0.15, 1 - 0.4 / brightest))
    }

    static func make(from cover: UIImage) async -> CoverLight? {
        await Task.detached(priority: .userInitiated) { blurred(cover) }.value
    }

    nonisolated static func blurred(_ cover: UIImage) -> CoverLight? {
        guard let source = cover.cgImage, let small = bitmap(), let read = bitmap() else { return nil }
        let frame = CGRect(x: 0, y: 0, width: side, height: side)
        small.interpolationQuality = .medium
        small.draw(source, in: frame)
        guard let shrunk = small.makeImage() else { return nil }
        let soft = CIImage(cgImage: shrunk)
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 13])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.35])
            .cropped(to: frame)
        guard let result = CIContext().createCGImage(soft, from: frame) else { return nil }
        read.draw(result, in: frame)
        return CoverLight(image: UIImage(cgImage: result), shade: shade(brightest: brightest(read)))
    }

    private nonisolated static func bitmap() -> CGContext? {
        CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// The brightest spot left after the blur, as the eye sees it.
    private nonisolated static func brightest(_ context: CGContext) -> Double {
        guard let data = context.data else { return 1 }
        let count = side * side
        let bytes = data.bindMemory(to: UInt8.self, capacity: count * 4)
        var top = 0.0
        for i in 0..<count {
            let red = Double(bytes[i * 4]), green = Double(bytes[i * 4 + 1]), blue = Double(bytes[i * 4 + 2])
            let light: Double = red * 0.2126 + green * 0.7152 + blue * 0.0722
            top = max(top, light / 255)
        }
        return top
    }
}
