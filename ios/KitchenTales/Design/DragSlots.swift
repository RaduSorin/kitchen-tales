import SwiftUI

/// Where a row dragged by its grip would land, and how far the others move to make room.
enum DragSlots {
    static func target(from: Int, heights: [CGFloat], drag: CGFloat) -> Int {
        guard heights.indices.contains(from) else { return from }
        var middles: [CGFloat] = []
        var y: CGFloat = 0
        for height in heights { middles.append(y + height / 2); y += height }
        let centre = middles[from] + drag
        var to = from
        while to < middles.count - 1 && centre > middles[to + 1] { to += 1 }
        while to > 0 && centre < middles[to - 1] { to -= 1 }
        return to
    }

    static func offset(of index: Int, from: Int, to: Int, height: CGFloat) -> CGFloat {
        if from < index && index <= to { return -height }
        if to <= index && index < from { return height }
        return 0
    }
}

/// The six dots a row is dragged by.
struct GripDots: View {
    var color: Color = Theme.muted.opacity(0.7)

    var body: some View {
        Canvas { ctx, size in
            for x in [9.0, 15.0] {
                for y in [6.0, 12.0, 18.0] {
                    let p = CGPoint(x: size.width / 2 + (x - 12), y: size.height / 2 + (y - 12))
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.4, y: p.y - 1.4, width: 2.8, height: 2.8)), with: .color(color))
                }
            }
        }
    }
}
