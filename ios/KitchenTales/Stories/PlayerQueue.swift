import SwiftUI

/// "Urmează" pulled up from the line at the bottom of the player. It follows the finger both ways.
struct PlayerQueue: View {
    /// The panel's whole height.
    let height: CGFloat
    /// How far below its open place it is (0 open, `height` gone).
    @Binding var drop: CGFloat
    let settle: (Bool) -> Void
    @State private var held = false
    @GestureState private var touching = false

    static func height(page: CGFloat) -> CGFloat { (page * 0.82).rounded() }

    /// Open or closed after the finger lets go, by where its speed would carry the panel.
    static func opens(drop: CGFloat, height: CGFloat) -> Bool { drop < height / 2 }

    var body: some View {
        let shown = height > 0 ? 1 - min(1, max(0, drop / height)) : 0
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5 * shown)
                .contentShape(Rectangle())
                .onTapGesture { settle(false) }
                .accessibilityHidden(true)
            panel
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { settle(false) }
    }

    private var panel: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
        return VStack(spacing: 0) {
            header
            UpNextList()
        }
        .frame(maxWidth: 620)
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background { FamilyPaper(palette: .stories) }
        .clipShape(shape)
        .offset(y: drop)
    }

    private var header: some View {
        VStack(spacing: 4) {
            Capsule().fill(FamilyPalette.stories.ink.opacity(0.35)).frame(width: 36, height: 5)
                .padding(.top, 8)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                Button("Gata") { settle(false) }
                    .font(.ktBodyEmphasis)
                    .frame(minWidth: 64, minHeight: 44, alignment: .leading)
                Text("Urmează").font(.headline)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                ClearQueueButton()
                    .frame(minWidth: 64, minHeight: 44, alignment: .trailing)
            }
            .padding(.horizontal, FamilyLayout.gutter)
        }
        .foregroundStyle(FamilyPalette.stories.ink)
        .tint(FamilyPalette.stories.accent)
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
                settle(Self.opens(drop: drag.predictedEndTranslation.height, height: height))
            }
    }
}
