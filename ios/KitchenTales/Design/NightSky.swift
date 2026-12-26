import SwiftUI

/// The evening sky behind the night screen and the end of kid mode: stars over the drawn paper.
struct NightSky: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let colors: [Color] = [Color(hex: 0x0A1A2E), Color(hex: 0x142B45), Color(hex: 0x11262D)]

    var body: some View {
        ZStack {
            FamilyPaper(palette: .stories)
            LinearGradient(colors: Self.colors, startPoint: .top, endPoint: .bottom)
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.45), .init(color: .clear, location: 0.95)],
                                   startPoint: .top, endPoint: .bottom)
                }
            if reduceMotion {
                Canvas { context, size in Self.stars(context, size, time: 0) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 12)) { timeline in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in Self.stars(context, size, time: time) }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func stars(_ context: GraphicsContext, _ size: CGSize, time: Double) {
        for index in 0..<36 {
            let number = Double(index)
            let x: Double = (number * 0.618 + 0.07).truncatingRemainder(dividingBy: 1) * Double(size.width)
            let y: Double = (number * 0.373 + 0.04).truncatingRemainder(dividingBy: 0.46) * Double(size.height)
            let radius: Double = 0.8 + Double(index % 3) * 0.5
            let glow: Double = 0.5 + 0.5 * sin(time * 0.9 + number * 1.7)
            let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.2 + 0.6 * glow)))
        }
    }
}

/// The full moon, with a soft light around it.
struct NightMoon: View {
    let size: CGFloat

    private static let light: [Color] = [Color(hex: 0xFFFBE6), Color(hex: 0xFFE9A8), Color(hex: 0xF0C667)]
    private static let craters: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [(0.62, 0.6, 0.075), (0.34, 0.66, 0.05), (0.58, 0.28, 0.042)]

    var body: some View {
        Circle()
            .fill(RadialGradient(colors: Self.light, center: UnitPoint(x: 0.36, y: 0.32), startRadius: 0, endRadius: size * 0.75))
            .overlay {
                Canvas { context, area in
                    for crater in Self.craters {
                        let radius = crater.r * area.width
                        let centre = CGPoint(x: crater.x * area.width, y: crater.y * area.height)
                        let rect = CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
                        context.fill(Path(ellipseIn: rect), with: .color(Color(hex: 0xE8BF6A).opacity(0.4)))
                    }
                }
            }
            .frame(width: size, height: size)
            .shadow(color: Color(hex: 0xFFE08A).opacity(0.35), radius: size * 0.35)
            .accessibilityHidden(true)
    }
}
