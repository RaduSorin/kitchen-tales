import SwiftUI

/// A recipe without a photo: a drawing of ingredients (a potato, an onion, a sprig) instead of an
/// empty space. On a peach panel by day, inside thin glowing rings in the evening.
struct RecipeVignette: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if scheme == .dark { rings } else { sketches(width: 250) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func sketches(width: CGFloat) -> some View {
        IngredientSketches()
            .stroke(Theme.accent, style: StrokeStyle(lineWidth: width > 200 ? 1.7 : 1.4, lineCap: .round, lineJoin: .round))
            .frame(width: width, height: width * 86 / 250)
    }

    private var rings: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                let step = CGFloat(i)
                Circle()
                    .strokeBorder(Theme.accent.opacity(i == 0 ? 1 : 0.42 - Double(i) * 0.11), lineWidth: i == 0 ? 2 : 1)
                    .frame(width: 124 + step * 26, height: 124 + step * 26)
            }
            sketches(width: 104)
        }
    }
}

/// The three ingredients as one line drawing, 250 × 86.
struct IngredientSketches: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width / 250, rect.height / 86)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * u, y: rect.minY + y * u) }
        var path = Path()
        Self.potato(&path, p)
        Self.potatoEyes(&path, p)
        Self.onion(&path, p)
        Self.onionLines(&path, p)
        Self.herb(&path, p)
        return path
    }

    private static func potato(_ path: inout Path, _ p: (CGFloat, CGFloat) -> CGPoint) {
        path.move(to: p(8, 50))
        path.addCurve(to: p(36, 22), control1: p(4, 34), control2: p(18, 20))
        path.addCurve(to: p(64, 52), control1: p(54, 24), control2: p(66, 34))
        path.addCurve(to: p(30, 72), control1: p(62, 70), control2: p(46, 74))
        path.addCurve(to: p(8, 50), control1: p(14, 70), control2: p(11, 64))
        path.closeSubpath()
    }

    private static func potatoEyes(_ path: inout Path, _ p: (CGFloat, CGFloat) -> CGPoint) {
        path.move(to: p(22, 38))
        path.addLine(to: p(22.1, 38))
        path.move(to: p(44, 34))
        path.addLine(to: p(44.1, 34))
        path.move(to: p(50, 54))
        path.addLine(to: p(50.1, 54))
        path.move(to: p(28, 58))
        path.addLine(to: p(28.1, 58))
        path.move(to: p(38, 46))
        path.addLine(to: p(38.1, 46))
    }

    private static func onion(_ path: inout Path, _ p: (CGFloat, CGFloat) -> CGPoint) {
        path.move(to: p(125, 74))
        path.addCurve(to: p(102, 44), control1: p(100, 74), control2: p(94, 56))
        path.addCurve(to: p(125, 14), control1: p(109, 34), control2: p(121, 33))
        path.addCurve(to: p(148, 44), control1: p(129, 33), control2: p(141, 34))
        path.addCurve(to: p(125, 74), control1: p(156, 56), control2: p(150, 74))
        path.closeSubpath()
    }

    private static func onionLines(_ path: inout Path, _ p: (CGFloat, CGFloat) -> CGPoint) {
        path.move(to: p(125, 74))
        path.addCurve(to: p(125, 32), control1: p(112, 66), control2: p(113, 46))
        path.addCurve(to: p(125, 74), control1: p(137, 46), control2: p(138, 66))
        path.move(to: p(106, 60))
        path.addCurve(to: p(115, 41), control1: p(103, 52), control2: p(109, 45))
        path.move(to: p(144, 60))
        path.addCurve(to: p(135, 41), control1: p(147, 52), control2: p(141, 45))
        path.move(to: p(118, 76))
        path.addLine(to: p(115, 81))
        path.move(to: p(125, 76))
        path.addLine(to: p(125, 82))
        path.move(to: p(132, 76))
        path.addLine(to: p(135, 81))
        path.move(to: p(125, 14))
        path.addLine(to: p(121, 7))
        path.move(to: p(125, 14))
        path.addLine(to: p(130, 6))
    }

    private static func herb(_ path: inout Path, _ p: (CGFloat, CGFloat) -> CGPoint) {
        path.move(to: p(204, 80))
        path.addCurve(to: p(214, 34), control1: p(208, 60), control2: p(210, 48))
        path.move(to: p(210, 56))
        path.addCurve(to: p(190, 38), control1: p(200, 54), control2: p(192, 48))
        path.addCurve(to: p(211, 52), control1: p(200, 38), control2: p(208, 44))
        path.move(to: p(212, 46))
        path.addCurve(to: p(235, 30), control1: p(222, 46), control2: p(232, 40))
        path.addCurve(to: p(213, 42), control1: p(225, 29), control2: p(216, 34))
        path.move(to: p(214, 34))
        path.addCurve(to: p(208, 8), control1: p(206, 28), control2: p(204, 18))
        path.addCurve(to: p(214, 34), control1: p(216, 13), control2: p(220, 24))
        path.move(to: p(207, 68))
        path.addCurve(to: p(234, 58), control1: p(218, 70), control2: p(228, 66))
        path.addCurve(to: p(208, 65), control1: p(224, 54), control2: p(212, 58))
    }
}
