import SwiftUI

/// A dish as one large photo with its name on it. A tap grows the photo into the recipe's page.
/// Used by Azi: today's dishes fill the top of the page (`lead`) or stand in a row, small in Favorite.
struct DishCard<Action: View>: View {
    let recipe: Recipe
    let width: CGFloat
    /// Names this photo for the zoom, unique on the screen.
    let place: String
    var note: String?
    var large = true
    /// The photo reaches the screen's edges, and the page's paper lies over its bottom.
    var lead = false
    var hint = "Deschide rețeta"
    /// One button in the photo's corner; under it at the accessibility text sizes.
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque

    private var stacked: Bool { size.isAccessibilitySize }
    private var hasAction: Bool { Action.self != EmptyView.self }
    private var radius: CGFloat { lead ? 0 : large ? Theme.Radius.sheet : Theme.Radius.card }
    private var key: String { place + "-" + recipe.id }

    /// A little taller than wide, like the photo on top of the recipe's page.
    static func height(_ width: CGFloat) -> CGFloat { (width / 0.9).rounded() }
    static func leadHeight(_ width: CGFloat) -> CGFloat { min((width * 1.4).rounded(), 560) }
    /// Under the words of a lead: the paper's overlap, then the dots.
    static var leadFoot: CGFloat { FamilyLayout.overlap + 36 }

    private var height: CGFloat { lead ? Self.leadHeight(width) : Self.height(width) }
    private var foot: CGFloat { lead ? Self.leadFoot : large ? 16 : 12 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: RecipeRoute.recipe(recipe.id, from: key)) { face }
                .buttonStyle(PressableStyle())
                .recipeContextMenu(recipe)
                .recipeZoomSource(key, cornerRadius: radius)
                .accessibilityHint(hint)
                .overlay(alignment: .bottomTrailing) {
                    if !stacked { action().buttonStyle(PressableStyle()).padding(.horizontal, 16).padding(.bottom, foot) }
                }
            if stacked { action().buttonStyle(PressableStyle()) }
        }
        .frame(width: width)
    }

    private var face: some View {
        words
            .padding([.horizontal, .top], large ? 16 : 12)
            .padding(.bottom, foot)
            .frame(width: width, alignment: .leading)
            .frame(minHeight: height, alignment: .bottom)
            .background { picture }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .softShadow()
            .accessibilityElement(children: .combine)
    }

    private var words: some View {
        let nameLines: Int? = stacked ? nil : (large ? 3 : 2)
        let noteHeight: CGFloat? = large && hasAction && !stacked ? 48 : nil
        let room: CGFloat = noteHeight == nil ? 0 : 136
        return VStack(alignment: .leading, spacing: 4) {
            Text(recipe.title)
                .font(large ? .ktTitle : .headline)
                .lineLimit(nameLines)
            if note != nil || noteHeight != nil {
                Text(note ?? " ")
                    .font(.subheadline.weight(.medium))
                    .lineLimit(stacked ? nil : 2)
                    .frame(minHeight: noteHeight, alignment: .leading)
                    .padding(.trailing, room)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(.white)
    }

    private var picture: some View {
        FamilyPalette.kitchen.photoInk
            .overlay { RecipePhoto(recipe: recipe, cornerRadius: 0) }
            .overlay {
                if opaque || contrast == .increased || stacked {
                    FamilyPalette.kitchen.photoInk.opacity(0.86)
                } else {
                    shade
                    if lead { LeadShade() }
                }
            }
            .accessibilityHidden(true)
    }

    /// Dark only behind the words.
    private var shade: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0.38),
                               .init(color: .black.opacity(0.62), location: 0.7),
                               .init(color: .black.opacity(0.86), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}

extension DishCard where Action == EmptyView {
    init(recipe: Recipe, width: CGFloat, place: String, note: String? = nil, large: Bool = true) {
        self.init(recipe: recipe, width: width, place: place, note: note, large: large, hint: "Deschide rețeta") { EmptyView() }
    }
}

/// The ivory button on a dish photo.
struct DishPill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.bold())
            .foregroundStyle(FamilyPalette.kitchen.photoInk)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(FamilyPalette.coverIvory, in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
    }
}

/// Today's dishes side by side, the next one showing at the edge. A flick stops on a dish.
struct DishDeck<Item: Identifiable, Card: View>: View where Item.ID == String {
    let items: [Item]
    let pageWidth: CGFloat
    var ink: Color = Theme.text
    /// One photo at a time, from edge to edge, with the dots on it.
    var lead = false
    @ViewBuilder let card: (Item, CGFloat) -> Card
    @State private var shown: String?

    private var current: String? { shown ?? items.first?.id }

    /// One dish fills the page; with more, the next one shows at the edge.
    static func cardWidth(page: CGFloat, count: Int) -> CGFloat {
        max(0, min(460, page - (count > 1 ? 56 : 32)))
    }

    var body: some View {
        let width = lead ? pageWidth : Self.cardWidth(page: pageWidth, count: items.count)
        let margin: CGFloat = lead ? 0 : FamilyLayout.gutter
        VStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: lead ? 0 : 12) {
                    ForEach(items) { item in card(item, width) }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $shown)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .sensoryFeedback(.selection, trigger: current) { old, new in old != nil && new != nil }
            if items.count > 1 && !lead { dots(ink) }
        }
        .overlay(alignment: .bottom) {
            if items.count > 1 && lead { dots(.white).padding(.bottom, FamilyLayout.overlap + 8) }
        }
        .onChange(of: items.map(\.id)) { _, ids in
            if let shown, !ids.contains(shown) { self.shown = ids.first }
        }
    }

    private func dots(_ ink: Color) -> some View {
        HStack(spacing: 8) {
            ForEach(items) { item in
                let on = item.id == current
                Capsule().fill(ink.opacity(on ? 0.9 : 0.25)).frame(width: on ? 18 : 6, height: 6)
            }
        }
        .animation(.snappy(duration: 0.25), value: current)
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

extension View {
    /// The bar of a landing page whose pictures fill the top: white buttons on the picture, and the
    /// title only once the picture is gone. Without pictures it is the usual large title.
    func leadBar(_ title: String, lead: Bool, scrolled: Bool, accent: Color = Theme.accent) -> some View {
        let clear = lead && !scrolled
        return self.modifier(ClearTopEdge(clear: clear))
            .navigationTitle(clear ? "" : title)
            .navigationBarTitleDisplayMode(lead ? .inline : .large)
            .toolbarBackground(clear ? .hidden : .automatic, for: .navigationBar)
            .toolbarColorScheme(clear ? .dark : nil, for: .navigationBar)
            .tint(clear ? Color.white : accent)
    }
}
