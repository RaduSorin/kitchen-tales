import SwiftUI

/// The steps of a recipe side by side: the step stays under the finger, and a flick carries it on.
struct CookPages<Page: View>: View {
    let count: Int
    let step: Int
    /// How far the pages are dragged now (0 at rest).
    @Binding var shift: CGFloat
    @Binding var width: CGFloat
    /// The direction to go to (1, 0, -1).
    let onDrop: (Int) -> Void
    @ViewBuilder let page: (Int) -> Page
    @GestureState private var touching = false
    /// Decided by the first movement: up and down belongs to a long step's text.
    @State private var sideways: Bool?

    var body: some View {
        // Until the page has its width, the neighbours would lie on top of the step.
        let near: [Int] = width > 0 ? Array(max(0, step - 1)...min(count - 1, step + 1)) : [step]
        ZStack {
            ForEach(near, id: \.self) { index in
                page(index)
                    .offset(x: CGFloat(index - step) * width + shift)
                    .accessibilityHidden(index != step)
                    .allowsHitTesting(index == step)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .clipped()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .simultaneousGesture(swipe)
        .onChange(of: touching) { _, now in
            // The system took the touch (a scroll, a call): let go without moving on.
            if !now, sideways != nil {
                sideways = nil
                onDrop(0)
            }
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { drag in
                if sideways == nil { sideways = CookSwipe.isSideways(drag.translation) }
                guard sideways == true else { return }
                shift = CoverSwipe.shift(drag.translation.width, step: width, hasNext: step < count - 1, hasBack: step > 0)
            }
            .onEnded { drag in
                let ours = sideways == true
                sideways = nil
                guard ours else { return }
                onDrop(CookSwipe.target(drag.translation.width, predicted: drag.predictedEndTranslation.width,
                                        width: width, step: step))
            }
    }
}

enum CookSwipe {
    /// A long step scrolls, so the finger has to go clearly sideways.
    static func isSideways(_ move: CGSize) -> Bool { abs(move.width) > abs(move.height) * 1.5 }

    /// After the last step comes the end of the recipe, so there is always a next one.
    static func target(_ move: CGFloat, predicted: CGFloat, width: CGFloat, step: Int) -> Int {
        CoverSwipe.target(move, predicted: predicted, step: width, hasNext: true, hasBack: step > 0)
    }

    /// How full the bar of one step is while the pages move: 1 for the steps already reached.
    static func fill(_ bar: Int, step: Int, shift: CGFloat, width: CGFloat) -> CGFloat {
        let moved = width > 0 ? shift / width : 0
        return min(1, max(0, CGFloat(step - bar) - moved + 1))
    }
}

/// One bar a step at the top of the page; they fill as the pages move.
struct CookBars: View {
    let count: Int
    let step: Int
    let shift: CGFloat
    let width: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { index in
                Capsule().fill(Theme.ink.opacity(0.12))
                    .overlay {
                        Theme.accent.scaleEffect(x: CookSwipe.fill(index, step: step, shift: shift, width: width), anchor: .leading)
                    }
                    .clipShape(Capsule())
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}
