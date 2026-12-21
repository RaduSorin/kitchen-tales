import SwiftUI

/// How far the stories home has scrolled, for the forest's parallax. A screen that wants the
/// layers to move puts one in the environment and writes its scroll offset into it; only the
/// backdrop reads it, so scrolling never redraws the screen itself.
@MainActor @Observable final class NightParallax {
    var offset: CGFloat = 0
}

/// The stories background "Pădure de hârtie": a night sky with stars and the moon over three
/// layers of cut-paper hills with fir trees and a little house with its window lit. Below the
/// hills the front layer's plum runs to the bottom of the screen, so lists and text sit on a
/// plain colour. Every shape comes from a fixed seed, so the same landscape is drawn each time.
struct PaperForest: View {
    @Environment(NightParallax.self) private var parallax: NightParallax?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let scroll = reduceMotion ? 0 : min(max(parallax?.offset ?? 0, 0), 320)
            ZStack(alignment: .top) {
                ForestSky()
                if !reduceMotion { ForestTwinkle() }
                ForEach(ForestPlan.layers.indices, id: \.self) { index in
                    ForestLayerView(index: index)
                        .frame(width: geo.size.width, height: geo.size.height + ForestPlan.overscan)
                        .offset(y: -scroll * ForestPlan.layers[index].depth)
                }
                Image(uiImage: PaperGrain.tile(dark: true)).resizable(resizingMode: .tile)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .clipped()
        }
    }
}

/// The landscape's numbers in one place: heights are fractions of the screen, widths too.
enum ForestPlan {
    struct Layer {
        let hill: Color
        let tree: Color
        /// The hill line, as heights at evenly spaced points across the screen.
        let ridge: [CGFloat]
        let trees: Int
        let treeHeight: CGFloat
        /// How fast the layer moves when the page scrolls: far layers move least.
        let depth: CGFloat
    }

    /// Extra plum under each layer, so a layer that moves up never shows a gap at the bottom.
    static let overscan: CGFloat = 120

    static let layers: [Layer] = [
        Layer(hill: Color(hex: 0x4B3A69), tree: Color(hex: 0x57447A),
              ridge: [0.560, 0.531, 0.549, 0.523, 0.543, 0.529, 0.554], trees: 10, treeHeight: 36, depth: 0.05),
        Layer(hill: Color(hex: 0x372A55), tree: Color(hex: 0x2E2348),
              ridge: [0.646, 0.614, 0.654, 0.609, 0.640, 0.629], trees: 7, treeHeight: 32, depth: 0.10),
        Layer(hill: Color(hex: 0x221A37), tree: Color(hex: 0x1D1530),
              ridge: [0.729, 0.717, 0.734, 0.720, 0.731], trees: 7, treeHeight: 28, depth: 0.16),
    ]

    /// The house stands on the far hills, at this share of the width: near the right edge, away
    /// from the labels and titles that start on the left.
    static let houseX: CGFloat = 0.9
    /// Top right, below the bar's buttons and past where a large title ends, so it never sits on
    /// a word ("Cartea de seară", "Textul poveștii").
    static let moon = UnitPoint(x: 0.82, y: 0.135)
    static let gold = Color(hex: 0xE9C46A)
    static let moonLight = Color(hex: 0xF6E3A6)
    static let star = Color(hex: 0xFFF7E0)

    /// The ridge height at x (both as fractions), following the same smooth curve as `ridgePath`.
    static func ridgeY(_ ridge: [CGFloat], at x: CGFloat) -> CGFloat {
        let step = 1 / CGFloat(ridge.count - 1)
        let i = min(max(Int(x / step), 0), ridge.count - 2)
        let t = min(max((x - CGFloat(i) * step) / step, 0), 1)
        let s = t * t * (3 - 2 * t)
        return ridge[i] + (ridge[i + 1] - ridge[i]) * s
    }

    /// The hill as a closed shape: a smooth ridge, then down to the bottom of the rect.
    static func ridgePath(_ ridge: [CGFloat], width: CGFloat, height: CGFloat, bottom: CGFloat) -> Path {
        var path = Path()
        let step = width / CGFloat(ridge.count - 1)
        path.move(to: CGPoint(x: 0, y: bottom))
        path.addLine(to: CGPoint(x: 0, y: ridge[0] * height))
        for i in 1..<ridge.count {
            let x0 = CGFloat(i - 1) * step
            let x1 = CGFloat(i) * step
            let y0 = ridge[i - 1] * height
            let y1 = ridge[i] * height
            path.addCurve(to: CGPoint(x: x1, y: y1),
                          control1: CGPoint(x: x0 + step / 2, y: y0),
                          control2: CGPoint(x: x1 - step / 2, y: y1))
        }
        path.addLine(to: CGPoint(x: width, y: bottom))
        path.closeSubpath()
        return path
    }

    /// A rounded fir tree standing on `base`.
    static func treePath(x: CGFloat, base: CGFloat, height h: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x, y: base - h))
        path.addCurve(to: CGPoint(x: x + h * 0.3, y: base),
                      control1: CGPoint(x: x + h * 0.28, y: base - h * 0.55),
                      control2: CGPoint(x: x + h * 0.34, y: base - h * 0.1))
        path.addLine(to: CGPoint(x: x - h * 0.3, y: base))
        path.addCurve(to: CGPoint(x: x, y: base - h),
                      control1: CGPoint(x: x - h * 0.34, y: base - h * 0.1),
                      control2: CGPoint(x: x - h * 0.28, y: base - h * 0.55))
        path.closeSubpath()
        return path
    }

    /// A four-pointed sparkle centred on `c`.
    static func sparklePath(_ c: CGPoint, radius r: CGFloat) -> Path {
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

/// Random numbers from a fixed seed, so the stars and trees land in the same places every time.
private struct ForestRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> CGFloat {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return CGFloat(state >> 33) / CGFloat(UInt32.max >> 1)
    }
}

/// The sky: deep blue at the top warming to dusky rose at the horizon, the still stars and the moon.
private struct ForestSky: View {
    var body: some View {
        Canvas { context, size in
            let sky = Gradient(stops: [
                .init(color: Color(hex: 0x1C1838), location: 0),
                .init(color: Color(hex: 0x2D2450), location: 0.42),
                .init(color: Color(hex: 0x6A4766), location: 0.58),
            ])
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

            var random = ForestRandom(seed: 0xF0_2E57)
            for _ in 0..<60 {
                let x = random.next() * size.width
                let y = random.next() * size.height * 0.54
                let r = 0.4 + random.next() * 1.0
                let alpha = 0.3 + random.next() * 0.6
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(ForestPlan.star.opacity(alpha)))
            }

            let moon = CGPoint(x: ForestPlan.moon.x * size.width, y: ForestPlan.moon.y * size.height)
            context.fill(Path(ellipseIn: CGRect(x: moon.x - 30, y: moon.y - 30, width: 60, height: 60)),
                         with: .color(ForestPlan.moonLight.opacity(0.06)))
            context.fill(Path(ellipseIn: CGRect(x: moon.x - 14, y: moon.y - 14, width: 28, height: 28)),
                         with: .color(ForestPlan.moonLight))
        }
    }
}

/// A few gold sparkles that slowly brighten and fade. Left out when Reduce Motion is on.
private struct ForestTwinkle: View {
    /// Position (fractions of the screen), size and phase of each sparkle.
    private static let sparkles: [(x: CGFloat, y: CGFloat, r: CGFloat, phase: Double)] = [
        (0.10, 0.11, 5, 0.0), (0.62, 0.27, 4, 1.7), (0.88, 0.40, 4, 3.1),
        (0.27, 0.36, 3, 4.4), (0.80, 0.07, 3, 2.3), (0.05, 0.47, 3, 5.2),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                for sparkle in Self.sparkles {
                    let glow = 0.5 + 0.5 * sin(t * 2 * .pi / 6.4 + sparkle.phase)
                    let centre = CGPoint(x: sparkle.x * size.width, y: sparkle.y * size.height)
                    context.fill(ForestPlan.sparklePath(centre, radius: sparkle.r),
                                 with: .color(ForestPlan.gold.opacity(0.25 + 0.7 * glow)))
                }
            }
        }
    }
}

/// One cut-paper hill with its trees, casting a soft shadow upward onto the layer behind.
private struct ForestLayerView: View {
    let index: Int

    var body: some View {
        Canvas { context, size in
            let layer = ForestPlan.layers[index]
            // Fractions are of the screen, not of this taller frame.
            let height = size.height - ForestPlan.overscan
            var paper = context
            paper.addFilter(.shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: -2))
            paper.fill(ForestPlan.ridgePath(layer.ridge, width: size.width, height: height, bottom: size.height),
                       with: .color(layer.hill))

            var random = ForestRandom(seed: 0x7EE5 + UInt64(index) * 977)
            for _ in 0..<layer.trees {
                let x = random.next()
                let h = layer.treeHeight * (0.7 + random.next() * 0.5)
                let base = ForestPlan.ridgeY(layer.ridge, at: x) * height + 6 + random.next() * 4
                paper.fill(ForestPlan.treePath(x: x * size.width, base: base, height: h), with: .color(layer.tree))
            }
            if index == 0 { drawHouse(in: &paper, width: size.width, height: height) }
        }
    }

    private func drawHouse(in context: inout GraphicsContext, width: CGFloat, height: CGFloat) {
        let x = ForestPlan.houseX * width
        let ground = ForestPlan.ridgeY(ForestPlan.layers[0].ridge, at: ForestPlan.houseX) * height + 4
        context.fill(Path(ellipseIn: CGRect(x: x - 22, y: ground - 32, width: 44, height: 44)),
                     with: .color(ForestPlan.gold.opacity(0.10)))
        context.fill(Path(CGRect(x: x - 14, y: ground - 20, width: 28, height: 20)), with: .color(Color(hex: 0x5C4884)))
        var roof = Path()
        roof.move(to: CGPoint(x: x - 18, y: ground - 18))
        roof.addLine(to: CGPoint(x: x, y: ground - 34))
        roof.addLine(to: CGPoint(x: x + 18, y: ground - 18))
        roof.closeSubpath()
        context.fill(roof, with: .color(Color(hex: 0x3E2F5C)))
        context.fill(Path(CGRect(x: x - 4.5, y: ground - 15, width: 9, height: 9)), with: .color(ForestPlan.gold))
    }
}
