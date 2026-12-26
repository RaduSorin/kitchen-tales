import SwiftUI

/// The rules of dragging the cover sideways, apart from the view so they can be tested.
enum CoverSwipe {
    /// From one cover's centre to the next: far enough that the neighbours wait outside the page.
    static func step(side: CGFloat, width: CGFloat) -> CGFloat {
        max(side + 24, (width + side) / 2 + 8)
    }

    /// Past the last story the cover follows less and less, instead of stopping dead.
    static func resisted(_ over: CGFloat, room: CGFloat) -> CGFloat {
        guard room > 0 else { return 0 }
        let pull = abs(over)
        let soft = pull * room * 0.55 / (room + 0.55 * pull)
        return over < 0 ? -soft : soft
    }

    /// How far the cover is, for a finger moved by `move`.
    static func shift(_ move: CGFloat, step: CGFloat, hasNext: Bool, hasBack: Bool) -> CGFloat {
        let open = move < 0 ? hasNext : hasBack
        return open ? min(step, max(-step, move)) : resisted(move, room: step)
    }

    /// 1 for the next story, -1 for the one before, 0 to fall back. `predicted` is where the
    /// finger's speed would carry the cover.
    static func target(_ move: CGFloat, predicted: CGFloat, step: CGFloat, hasNext: Bool, hasBack: Bool) -> Int {
        // A finger that turned back wants to stay, whatever the distance.
        guard move != 0, (move < 0) == (predicted < 0), abs(predicted) > step / 2 else { return 0 }
        if move < 0 { return hasNext ? 1 : 0 }
        return hasBack ? -1 : 0
    }
}

/// A story on the player's page: the one playing (0), the one before (-1) or after it (1).
struct CoverPlace: Identifiable {
    let story: Story
    let place: Int
    var id: String { story.id }

    /// Each story once; with only two in the folder the other one waits on the right.
    static func around(_ current: Story, before: Story?, after: Story?) -> [CoverPlace] {
        var list = [CoverPlace(story: current, place: 0)]
        if let after, after.id != current.id { list.append(CoverPlace(story: after, place: 1)) }
        if let before, !list.contains(where: { $0.id == before.id }) {
            list.append(CoverPlace(story: before, place: -1))
        }
        return list
    }
}

/// The cover with its neighbours beside it. It stays under the finger, and a flick carries it on.
struct PlayerCovers: View {
    let places: [CoverPlace]
    let side: CGFloat
    let width: CGFloat
    /// How far the covers are dragged now (0 at rest).
    let shift: CGFloat
    /// The story changed under the finger, so the covers are already in their places.
    let dragged: Bool
    let onPicture: (UIImage?, String) -> Void
    let onDrag: (CGFloat) -> Void
    /// The direction to go to (1, 0, -1).
    let onDrop: (Int) -> Void

    @Environment(StoryPlayer.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var touching = false
    /// Decided by the first movement: sideways is ours, up and down belongs to the page.
    @State private var sideways: Bool?

    private var step: CGFloat { CoverSwipe.step(side: side, width: width) }
    private var hasNext: Bool { places.contains { $0.place == 1 } }
    private var hasBack: Bool { places.contains { $0.place == -1 } }
    private var resting: Bool { !player.isPlaying && !player.isLoading }

    var body: some View {
        let change: Animation? = dragged || reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.9)
        ZStack {
            ForEach(places) { item in cover(item) }
        }
        .animation(change, value: places.first?.id)
        .frame(maxWidth: .infinity)
        .frame(height: side)
        .contentShape(Rectangle())
        .simultaneousGesture(swipe)
        .onChange(of: touching) { _, now in
            // The system took the touch (a scroll, a call): let go without moving on.
            if !now, sideways != nil {
                sideways = nil
                onDrop(0)
            }
        }
        .accessibilityHidden(true)
    }

    private func cover(_ item: CoverPlace) -> some View {
        let small = resting && item.place == 0
        let x = CGFloat(item.place) * step + shift
        let settle: Animation? = reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.8)
        return StoryCover(story: item.story, cornerRadius: 24) { picture in onPicture(picture, item.id) }
            .frame(width: side, height: side)
            .softShadow()
            .scaleEffect(small ? 0.86 : 1)
            .animation(settle, value: small)
            .offset(x: x)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { drag in
                if sideways == nil {
                    // The left edge belongs to the page's own way back.
                    let edge = drag.startLocation.x < playerEdge
                    sideways = !edge && abs(drag.translation.width) > abs(drag.translation.height)
                }
                guard sideways == true else { return }
                onDrag(CoverSwipe.shift(drag.translation.width, step: step, hasNext: hasNext, hasBack: hasBack))
            }
            .onEnded { drag in
                let ours = sideways == true
                sideways = nil
                guard ours else { return }
                onDrop(CoverSwipe.target(drag.translation.width, predicted: drag.predictedEndTranslation.width,
                                         step: step, hasNext: hasNext, hasBack: hasBack))
            }
    }
}
