import SwiftUI

/// The player is a page, not a sheet: it comes in from the right and leaves to the right, and from
/// the left edge it follows the finger. The system's full screen cover holds it, see-through and
/// without its own movement from the bottom.
struct PlayerSlide<Content: View>: View {
    /// Called once the page is off the screen.
    let gone: () -> Void
    @ViewBuilder let content: () -> Content
    @Environment(StoryPlayer.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 1 off the screen on the right, 0 in place.
    @State private var away: CGFloat = 1
    @State private var pull: CGFloat = 0
    @State private var holding = false
    @GestureState private var touching = false

    private var move: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 1)
    }

    var body: some View {
        let still = reduceMotion
        let part = away
        let drag = pull
        content()
            .opacity(still ? 1 - part : 1)
            .visualEffect { page, geo in
                page.offset(x: still ? 0 : part * geo.size.width + drag)
            }
            .background { Color.black.opacity(0.4 * (1 - part)).ignoresSafeArea() }
            .simultaneousGesture(back)
            .presentationBackground(.clear)
            .onAppear { withAnimation(move) { away = 0 } }
            .onChange(of: player.showsPlayer) { _, open in open ? stay() : leave() }
            .onChange(of: touching) { _, now in
                if !now, holding { stay() }
            }
    }

    private func stay() {
        holding = false
        withAnimation(move) { away = 0; pull = 0 }
    }

    private func leave() {
        holding = false
        withAnimation(move) { away = 1 } completion: {
            if !player.showsPlayer { gone() }
        }
    }

    private var back: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { drag in
                let across = drag.translation.width
                if !holding {
                    guard drag.startLocation.x < playerEdge, across > abs(drag.translation.height) else { return }
                    holding = true
                }
                pull = max(0, across)
            }
            .onEnded { drag in
                guard holding else { return }
                holding = false
                if drag.predictedEndTranslation.width > 160 { player.showsPlayer = false } else { stay() }
            }
    }
}

/// How close to the left edge the way back starts.
let playerEdge: CGFloat = 24

/// Shows the player over the app, wherever it was opened from.
struct PlayerPage: ViewModifier {
    @Environment(StoryPlayer.self) private var player
    @State private var mounted = false

    func body(content: Content) -> some View {
        content
            .onChange(of: player.showsPlayer, initial: true) { _, open in
                if open { quietly(true) }
            }
            .fullScreenCover(isPresented: $mounted) {
                PlayerSlide(gone: { quietly(false) }) {
                    PlayerView().volumeCapNotice()
                }
            }
    }

    private func quietly(_ show: Bool) {
        var now = Transaction()
        now.disablesAnimations = true
        withTransaction(now) { mounted = show }
    }
}
