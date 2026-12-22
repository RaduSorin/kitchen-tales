import SwiftUI

/// "Dealuri de hârtie", the page behind the stories: three layers of cut-paper hills with a few fir
/// trees at the bottom of the screen, a pale sun by day, stars in the evening. The top stays plain,
/// so titles are easy to read, and the same landscape is drawn every time.
struct PaperHills: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            Theme.Tale.background
            Canvas { context, size in
                if dark { HillPlan.drawStars(in: context, size: size) } else { HillPlan.drawSun(in: context, size: size) }
                HillPlan.drawHills(in: context, size: size, dark: dark)
            }
            if dark { HillTwinkle(still: reduceMotion) }
        }
    }
}

/// The landscape's numbers in one place: heights and widths are fractions of the screen.
enum HillPlan {
    struct Layer {
        let day: Color
        let night: Color
        /// The hill line, as heights at evenly spaced points across the screen.
        let ridge: [CGFloat]
        func color(dark: Bool) -> Color { dark ? night : day }
    }

    static let layers: [Layer] = [
        Layer(day: Color(hex: 0xE3EEDD), night: Color(hex: 0x17243C), ridge: [0.775, 0.735, 0.770, 0.745, 0.720]),
        Layer(day: Color(hex: 0xD5E6D3), night: Color(hex: 0x1C2D49), ridge: [0.875, 0.835, 0.870, 0.865, 0.830]),
        Layer(day: Color(hex: 0xC4DCCB), night: Color(hex: 0x223757), ridge: [0.960, 0.935, 0.965, 0.950]),
    ]

    struct Tree {
        let x: CGFloat
        let height: CGFloat
    }

    /// The fir trees stand on the middle hills, away from the names at the left.
    static let trees = [Tree(x: 0.64, height: 24), Tree(x: 0.69, height: 34), Tree(x: 0.74, height: 24)]
    static let treeDay = Color(hex: 0xB4D0BC)
    static let treeNight = Color(hex: 0x2A4266)
    static let star = Color(hex: 0xFFE8BE)

    /// The ridge height at x (both as fractions), following the same smooth curve as `ridgePath`.
    static func ridgeY(_ ridge: [CGFloat], at x: CGFloat) -> CGFloat {
        let step = 1 / CGFloat(ridge.count - 1)
        let i = min(max(Int(x / step), 0), ridge.count - 2)
        let t = min(max((x - CGFloat(i) * step) / step, 0), 1)
        let s = t * t * (3 - 2 * t)
        return ridge[i] + (ridge[i + 1] - ridge[i]) * s
    }

    /// The hill as a closed shape: a smooth ridge, then down to the bottom of the screen.
    static func ridgePath(_ ridge: [CGFloat], size: CGSize) -> Path {
        var path = Path()
        let step = size.width / CGFloat(ridge.count - 1)
        path.move(to: CGPoint(x: 0, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: ridge[0] * size.height))
        for i in 1..<ridge.count {
            let x0 = CGFloat(i - 1) * step
            let x1 = CGFloat(i) * step
            let y0 = ridge[i - 1] * size.height
            let y1 = ridge[i] * size.height
            path.addCurve(to: CGPoint(x: x1, y: y1),
                          control1: CGPoint(x: x0 + step / 2, y: y0),
                          control2: CGPoint(x: x1 - step / 2, y: y1))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }

    static func drawHills(in context: GraphicsContext, size: CGSize, dark: Bool) {
        for (index, layer) in layers.enumerated() {
            context.fill(ridgePath(layer.ridge, size: size), with: .color(layer.color(dark: dark)))
            guard index == 1 else { continue }
            for tree in trees {
                let base = ridgeY(layer.ridge, at: tree.x) * size.height + 5
                let x = tree.x * size.width
                var path = Path()
                path.move(to: CGPoint(x: x, y: base - tree.height))
                path.addLine(to: CGPoint(x: x + tree.height * 0.32, y: base))
                path.addLine(to: CGPoint(x: x - tree.height * 0.32, y: base))
                path.closeSubpath()
                context.fill(path, with: .color(dark ? treeNight : treeDay))
            }
        }
    }

    /// A pale sun at the top right, half behind the first picture.
    static func drawSun(in context: GraphicsContext, size: CGSize) {
        let centre = CGPoint(x: size.width * 0.89, y: size.height * 0.18)
        context.fill(Path(ellipseIn: CGRect(x: centre.x - 46, y: centre.y - 46, width: 92, height: 92)),
                     with: .color(Color(hex: 0xF6DFA8, opacity: 0.55)))
    }

    /// The still stars, in the same places every time.
    static func drawStars(in context: GraphicsContext, size: CGSize) {
        var state: UInt64 = 0xF0_2E57
        func next() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(state >> 33) / CGFloat(UInt32.max >> 1)
        }
        for _ in 0..<46 {
            let x = next() * size.width
            let y = next() * size.height * 0.72
            let r = 0.5 + next() * 0.8
            let alpha = Double(0.2 + next() * 0.45)
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(star.opacity(alpha)))
        }
    }

    /// A four-pointed sparkle centred on `c`.
    static func sparkle(_ c: CGPoint, radius r: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        path.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
        path.closeSubpath()
        return path
    }
}

/// A few amber sparkles that slowly brighten and fade, like fireflies; still with Reduce Motion on.
private struct HillTwinkle: View {
    let still: Bool

    private struct Spark {
        let x: CGFloat
        let y: CGFloat
        let radius: CGFloat
        let phase: Double
    }

    private static let sparks = [
        Spark(x: 0.07, y: 0.54, radius: 5, phase: 0), Spark(x: 0.93, y: 0.56, radius: 7, phase: 1.7),
        Spark(x: 0.88, y: 0.13, radius: 4, phase: 3.1), Spark(x: 0.54, y: 0.55, radius: 4, phase: 4.4),
    ]

    var body: some View {
        if still {
            canvas(at: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 10)) { timeline in
                canvas(at: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func canvas(at time: Double) -> some View {
        Canvas { context, size in
            for spark in Self.sparks {
                let glow = 0.5 + 0.5 * sin(time * 2 * .pi / 6.4 + spark.phase)
                let centre = CGPoint(x: spark.x * size.width, y: spark.y * size.height)
                context.fill(HillPlan.sparkle(centre, radius: spark.radius),
                             with: .color(Theme.Art.accent.opacity(0.25 + 0.5 * glow)))
            }
        }
    }
}
