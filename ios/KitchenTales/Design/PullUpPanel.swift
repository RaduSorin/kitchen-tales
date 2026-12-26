import SwiftUI

/// A panel pulled up from the bottom of a page. It follows the finger both ways, unlike a sheet,
/// which only starts to move after it has opened.
struct PullUpPanel<Content: View>: View {
    var palette: FamilyPalette = .kitchen
    let title: String
    let height: CGFloat
    /// How far below its open place it is (0 open, `height` gone).
    @Binding var drop: CGFloat
    /// Open (true) or closed, after the finger lets go or a button asks.
    let settle: (Bool) -> Void
    @ViewBuilder let content: () -> Content
    @State private var held = false
    @GestureState private var touching = false

    var body: some View {
        let shown = height > 0 ? 1 - min(1, max(0, drop / height)) : 0
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45 * shown)
                .contentShape(Rectangle())
                .onTapGesture { settle(false) }
                .accessibilityHidden(true)
            panel
        }
        .ignoresSafeArea(edges: [.top, .bottom])
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { settle(false) }
    }

    private var panel: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
        return VStack(spacing: 0) {
            header
            content()
        }
        .frame(maxWidth: 620)
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background { FamilyPaper(palette: palette) }
        .clipShape(shape)
        .offset(y: drop)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Capsule().fill(palette.ink.opacity(0.3)).frame(width: 36, height: 5)
                .padding(.top, 8)
                .accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, minHeight: FamilyLayout.target)
                .accessibilityAddTraits(.isHeader)
        }
        .contentShape(Rectangle())
        .gesture(pull)
        .onChange(of: touching) { _, now in
            if !now, held { held = false; settle(true) }
        }
    }

    private var pull: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { drag in
                held = true
                let down = drag.translation.height
                drop = down > 0 ? down : CoverSwipe.resisted(down, room: 60)
            }
            .onEnded { drag in
                held = false
                settle(drag.predictedEndTranslation.height < height / 2)
            }
    }
}
