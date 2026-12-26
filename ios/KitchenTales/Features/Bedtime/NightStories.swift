import SwiftUI

/// Tonight's stories on the night screen. The grip moves one up or down and the others make room.
struct NightStories: View {
    let list: [Story]
    let detail: (Story) -> String
    let move: (Int, Int) -> Void
    @State private var dragging: String?
    @State private var dragY: CGFloat = 0
    @State private var heights: [String: CGFloat] = [:]
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { index, story in
                row(story, index)
            }
        }
        .background(FamilyPalette.stories.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: target)
        .onChange(of: touching) { _, now in
            if !now, dragging != nil { drop(moving: false) }
        }
    }

    private func row(_ story: Story, _ index: Int) -> some View {
        let held = dragging == story.id
        return NightStoryRow(story: story, detail: detail(story), number: index + 1, held: held, movable: list.count > 1,
                             grip: grip(story.id))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[story.id] = $0 }
            .offset(y: offset(index, story.id))
            .zIndex(held ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(index + 1), \(story.title), \(detail(story))")
            .accessibilityAction(named: "Mută mai sus") { if index > 0 { move(index, index - 1) } }
            .accessibilityAction(named: "Mută mai jos") { if index < list.count - 1 { move(index, index + 1) } }
    }

    private var from: Int? { dragging.flatMap { id in list.firstIndex { $0.id == id } } }

    private var target: Int? {
        guard let from else { return nil }
        let all: [CGFloat] = list.map { heights[$0.id] ?? 80 }
        return DragSlots.target(from: from, heights: all, drag: dragY)
    }

    private func offset(_ index: Int, _ id: String) -> CGFloat {
        guard let from, let to = target else { return 0 }
        if id == dragging { return dragY }
        return DragSlots.offset(of: index, from: from, to: to, height: heights[list[from].id] ?? 80)
    }

    private func grip(_ id: String) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in
                if dragging == nil { dragging = id; Haptics.tap() }
                let before = target
                dragY = value.translation.height
                if target != before { Haptics.select() }
            }
            .onEnded { _ in drop(moving: true) }
    }

    private func drop(moving: Bool) {
        let place = from
        let landing = target
        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86)) {
            if moving, let place, let landing, place != landing { move(place, landing) }
            dragging = nil
            dragY = 0
        }
    }
}

private struct NightStoryRow<G: Gesture>: View {
    let story: Story
    let detail: String
    let number: Int
    let held: Bool
    let movable: Bool
    let grip: G
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(spacing: 16) {
            if !size.isAccessibilitySize {
                StoryCover(story: story, cornerRadius: Theme.Radius.small).frame(width: 60, height: 60)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(story.title).font(.headline).foregroundStyle(FamilyPalette.stories.ink)
                Text(detail.isEmpty ? "\(number)" : "\(number) · \(detail)")
                    .font(.ktCallout).monospacedDigit().foregroundStyle(FamilyPalette.stories.muted)
            }
            Spacer(minLength: 0)
            if movable {
                GripDots(color: FamilyPalette.stories.muted)
                    .frame(width: 24, height: FamilyLayout.target)
                    .contentShape(Rectangle().inset(by: -10))
                    .highPriorityGesture(grip)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .background {
            if held {
                RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous)
                    .fill(FamilyPalette.stories.secondarySurface)
                    .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
            }
        }
    }
}
