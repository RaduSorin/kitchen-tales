import SwiftUI
import UIKit

/// The colour under a story's picture: taken from the bottom of the picture, so the picture seems
/// to continue into the panel, and darkened until the cream text on it is easy to read.
enum ArtColor {
    /// The cream of `Theme.Art.text`.
    static let cream: UInt32 = 0xFFF6E6
    /// Above WCAG AA (4.5), because the panel also carries small text.
    static let wanted = 7.0

    /// From the picture when there is one, else from the drawn cover's hills.
    static func panel(_ story: Story, image: UIImage?) -> UInt32 {
        readable(image.flatMap(bottomAverage) ?? CoverScene.of(story).hill)
    }

    /// The average colour of the picture's bottom sixth.
    static func bottomAverage(_ image: UIImage) -> UInt32? {
        guard let picture = image.cgImage else { return nil }
        let strip = max(1, picture.height / 6)
        let area = CGRect(x: 0, y: picture.height - strip, width: picture.width, height: strip)
        guard let bottom = picture.cropping(to: area) else { return nil }
        var pixel: [UInt8] = [0, 0, 0, 0]
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(bottom, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        return UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2])
    }

    /// The same hue, darker in small steps until cream text reaches the wanted contrast.
    static func readable(_ color: UInt32) -> UInt32 {
        var scale = 1.0
        var out = color
        while contrast(out, cream) < wanted, scale > 0.05 {
            scale -= 0.05
            out = darker(color, scale)
        }
        return out
    }

    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func darker(_ color: UInt32, _ scale: Double) -> UInt32 {
        func part(_ shift: UInt32) -> UInt32 {
            let value = Double((color >> shift) & 0xFF) * scale
            return UInt32(value.rounded()) << shift
        }
        return part(16) | part(8) | part(0)
    }

    private static func luminance(_ color: UInt32) -> Double {
        func part(_ shift: UInt32) -> Double {
            let c = Double((color >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0)
    }
}

/// A story's picture from edge to edge at the top of a page, under the status bar: shaded at the
/// top so the bar stays readable, melting into `fade` at the bottom, and growing when the page is
/// pulled down.
struct StoryHeroArt: View {
    let story: Story
    let height: CGFloat
    var fade: Color?
    var onImage: ((UIImage) -> Void)?

    var body: some View {
        StoryCover(story: story, cornerRadius: 0, onImage: onImage)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.5), .black.opacity(0.28), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 170)
            }
            .overlay(alignment: .bottom) {
                if let fade {
                    LinearGradient(colors: [fade.opacity(0), fade.opacity(0.85), fade], startPoint: .top, endPoint: .bottom)
                        .frame(height: 170)
                }
            }
            .visualEffect { content, proxy in
                let pull: CGFloat = max(0, proxy.frame(in: .scrollView).minY)
                let full: CGFloat = max(1, proxy.size.height)
                return content.scaleEffect(1 + pull / full, anchor: .bottom)
            }
    }
}

// MARK: The cover that grows into the story's page

private struct StoryZoomKey: EnvironmentKey {
    static var defaultValue: Namespace.ID? { nil }
}

extension EnvironmentValues {
    /// The namespace of the page's covers that open with the zoom (nil: the usual push).
    var storyZoom: Namespace.ID? {
        get { self[StoryZoomKey.self] }
        set { self[StoryZoomKey.self] = newValue }
    }
}

/// Marks a cover as the place the story's page grows from.
struct StoryZoomSource: ViewModifier {
    let id: String?
    @Environment(\.storyZoom) private var zoom

    @ViewBuilder func body(content: Content) -> some View {
        if let id, let zoom {
            content.matchedTransitionSource(id: id, in: zoom)
        } else {
            content
        }
    }
}
