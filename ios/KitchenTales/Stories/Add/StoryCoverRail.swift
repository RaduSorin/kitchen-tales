import SwiftUI

/// The covers a new story can have, in the order they are swiped: its own picture (a photo or one
/// drawn by AI) when there is one, then the drawn ones.
enum StoryCoverChoice {
    static let picture = -1

    static func places(hasPicture: Bool, scenes: Int) -> [Int] {
        (hasPicture ? [picture] : []) + Array(0..<scenes)
    }

    static func name(_ place: Int) -> String {
        place == picture ? "Poza aleasă" : "Copertă desenată \(place + 1)"
    }
}

/// The cover in the middle is the one the story gets; its neighbours wait at the edges.
struct StoryCoverRail: View {
    let draft: StoryDraft
    /// The last photo or AI picture, kept while a drawn cover is tried.
    let picture: UIImage?
    /// The drawn cover the story has now (from its title until one is chosen).
    let scene: Int
    @State private var place: Int?
    @State private var width: CGFloat = 393
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(draft: StoryDraft, picture: UIImage?, scene: Int) {
        self.draft = draft
        self.picture = picture
        self.scene = scene
        _place = State(initialValue: draft.cover != nil ? StoryCoverChoice.picture : scene)
    }

    private var places: [Int] { StoryCoverChoice.places(hasPicture: picture != nil, scenes: CoverScene.all.count) }
    private var current: Int { draft.cover != nil ? StoryCoverChoice.picture : scene }

    var body: some View {
        let side = max(160, min(280, width - 112))
        ScrollView(.horizontal) {
            HStack(spacing: 16) {
                ForEach(places, id: \.self) { item in
                    cover(item)
                        .frame(width: side, height: side)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
                        .softShadow()
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.88)
                                .opacity(phase.isIdentity ? 1 : 0.6)
                        }
                        .onTapGesture { move(to: item) }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $place, anchor: .center)
        .contentMargins(.horizontal, max(0, (width - side) / 2), for: .scrollContent)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .frame(height: side)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: place) { _, now in choose(now) }
        .onChange(of: current) { _, now in if place != now { move(to: now) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Coperta")
        .accessibilityValue(StoryCoverChoice.name(current))
        .accessibilityAdjustableAction { direction in step(direction == .increment ? 1 : -1) }
    }

    @ViewBuilder private func cover(_ item: Int) -> some View {
        if item == StoryCoverChoice.picture, let picture {
            Color.clear.overlay { Image(uiImage: picture).resizable().scaledToFill() }.clipped()
        } else if CoverScene.all.indices.contains(item) {
            DrawnCover(scene: CoverScene.all[item], emoji: draft.emoji)
        }
    }

    private func choose(_ item: Int?) {
        guard let item, item != current else { return }
        if item == StoryCoverChoice.picture {
            draft.cover = picture
        } else {
            draft.cover = nil
            draft.scene = item
        }
        Haptics.select()
    }

    private func move(to item: Int) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88)) { place = item }
    }

    private func step(_ by: Int) {
        guard let i = places.firstIndex(of: current), places.indices.contains(i + by) else { return }
        move(to: places[i + by])
    }
}
