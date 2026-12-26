import SwiftUI

/// A dish as one large photo with its name on it. A tap grows the photo into the recipe's page.
/// Used by Azi: today's dishes fill the top of the page (`lead`) or stand in a row.
struct DishCard<Action: View>: View {
    let recipe: Recipe
    let width: CGFloat
    /// Names this photo for the zoom, unique on the screen.
    let place: String
    var note: String?
    /// The photo reaches the screen's edges, and the page's paper lies over its bottom.
    var lead = false
    var hint = "Deschide rețeta"
    /// One button in the photo's corner; under it at the accessibility text sizes.
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.leadMelts) private var canMelt

    private var stacked: Bool { size.isAccessibilitySize }
    private var hasAction: Bool { Action.self != EmptyView.self }
    private var radius: CGFloat { lead ? 0 : Theme.Radius.sheet }
    private var melts: Bool { lead && canMelt }
    private var key: String { place + "-" + recipe.id }

    /// A little taller than wide, like the photo on top of the recipe's page.
    static func height(_ width: CGFloat) -> CGFloat { (width / 0.9).rounded() }
    static func leadHeight(_ width: CGFloat) -> CGFloat { min((width * 1.4).rounded(), 560) }
    /// Under the words of a lead: the paper's overlap, then the dots.
    static var leadFoot: CGFloat { FamilyLayout.overlap + 36 }

    private var height: CGFloat { lead ? Self.leadHeight(width) : Self.height(width) }
    private var foot: CGFloat { lead ? Self.leadFoot : 16 }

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
            .padding([.horizontal, .top], 16)
            .padding(.bottom, foot)
            .frame(width: width, alignment: .leading)
            .background { if melts { LeadMelt(paper: Theme.background) } }
            .frame(minHeight: height, alignment: .bottom)
            .background { picture }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .softShadow(!melts)
            .accessibilityElement(children: .combine)
    }

    private var words: some View {
        let nameLines: Int? = stacked ? nil : 3
        let noteHeight: CGFloat? = hasAction && !stacked ? 48 : nil
        let room: CGFloat = noteHeight == nil ? 0 : 136
        return VStack(alignment: .leading, spacing: 4) {
            Text(recipe.title)
                .font(.ktTitle)
                .lineLimit(nameLines)
            if note != nil || noteHeight != nil {
                Text(note ?? " ")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(melts ? Theme.muted : .white)
                    .lineLimit(stacked ? nil : 2)
                    .frame(minHeight: noteHeight, alignment: .leading)
                    .padding(.trailing, room)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(melts ? Theme.text : .white)
    }

    private var picture: some View {
        (melts ? Theme.background : FamilyPalette.kitchen.photoInk)
            .overlay { RecipePhoto(recipe: recipe, cornerRadius: 0).padding(.bottom, melts ? 104 : 0) }
            .overlay {
                if melts {
                    LeadShade(soft: true)
                } else if opaque || contrast == .increased || stacked {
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

/// The button on a dish photo: ivory, or in the page's accent where the photo has faded into paper.
struct DishPill: ViewModifier {
    var onPaper = false

    func body(content: Content) -> some View {
        content
            .font(.subheadline.bold())
            .foregroundStyle(onPaper ? Theme.onAccent : FamilyPalette.kitchen.photoInk)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(onPaper ? Theme.accent : FamilyPalette.coverIvory, in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
    }
}

/// How long each picture on top of Azi and Povești stays before the next one comes.
enum LeadTimer {
    static let seconds = 6.0
}

/// Today's dishes side by side, the next one showing at the edge. A flick stops on a dish. On top of a
/// page (`lead`) they also change by themselves, and the current dot fills up until the next one.
struct DishDeck<Item: Identifiable, Card: View>: View where Item.ID == String {
    let items: [Item]
    let pageWidth: CGFloat
    var ink: Color = Theme.text
    /// One photo at a time, from edge to edge, with the dots on it, changing by itself.
    var lead = false
    @ViewBuilder let card: (Item, CGFloat) -> Card
    @State private var shown: String?
    /// A finger moves the row, or it still glides from one.
    @State private var held = false
    /// Changes made by hand, for the tick; the timer's own changes are silent.
    @State private var turns = 0
    @State private var open = false
    /// Counts the starts, so coming back to the page always begins a new wait and a new dot.
    @State private var round = 0
    @State private var timer: Task<Void, Never>?
    @State private var onScreen = true
    @Environment(\.leadMelts) private var melts
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl

    private var current: String? { shown ?? items.first?.id }

    /// Nothing moves by itself out of sight, under a finger, or when that would get in the way.
    private var runs: Bool {
        let allowed = !reduceMotion && !voiceOver && !switchControl && !LaunchOptions.still
        let seen = open && onScreen && scenePhase == .active
        return lead && items.count > 1 && allowed && seen && !held
    }

    /// The timer starts again when one of these changes.
    private struct Turn: Equatable {
        let id: String?
        let runs: Bool
        let count: Int
        let round: Int
    }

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
            .onScrollPhaseChange { _, phase in held = phase == .tracking || phase == .interacting || phase == .decelerating }
            .sensoryFeedback(.selection, trigger: turns)
            if items.count > 1 && !lead { dots(ink) }
        }
        .overlay(alignment: .bottom) {
            if items.count > 1 && lead { dots(melts ? ink : .white).padding(.bottom, FamilyLayout.overlap + 8) }
        }
        .onChange(of: items.map(\.id)) { _, ids in
            if let shown, !ids.contains(shown) { self.shown = ids.first }
        }
        .onChange(of: current) { if held { turns += 1 } }
        .onAppear {
            open = true
            round += 1
        }
        .onDisappear {
            open = false
            timer?.cancel()
        }
        .onScrollVisibilityChange(threshold: 0.5) { onScreen = $0 }
        .onChange(of: Turn(id: current, runs: runs, count: items.count, round: round), initial: true) { startTimer() }
    }

    /// Not `.task(id:)`: on iOS 27 a tap on the tab cancelled it while the page came in, and it never
    /// started again.
    private func startTimer() {
        timer?.cancel()
        guard runs else { return }
        timer = Task {
            try? await Task.sleep(for: .seconds(LeadTimer.seconds))
            guard !Task.isCancelled else { return }
            next()
            // A new picture has started its own wait by now. If the row did not move, try again.
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { round += 1 }
        }
    }

    private func next() {
        guard let index = items.firstIndex(where: { $0.id == current }) else { return }
        withAnimation(.smooth(duration: 0.6)) { shown = items[(index + 1) % items.count].id }
    }

    private func dots(_ ink: Color) -> some View {
        HStack(spacing: 8) {
            ForEach(items) { item in
                let on = item.id == current
                let timed = on && runs
                let width: CGFloat = on ? (lead ? 28 : 18) : 6
                Capsule().fill(ink.opacity(on && !timed ? 0.9 : timed ? 0.35 : 0.25))
                    .frame(width: width, height: 6)
                    .overlay(alignment: .leading) {
                        if timed { TimerFill(ink: ink, width: width).id(round) }
                    }
            }
        }
        .animation(.snappy(duration: 0.25), value: current)
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// Fills the current dot from left to right in the time its picture stays.
private struct TimerFill: View {
    let ink: Color
    let width: CGFloat
    @State private var full = false

    var body: some View {
        Capsule().fill(ink.opacity(0.95))
            .frame(width: full ? width : 6, height: 6)
            .onAppear {
                withAnimation(.linear(duration: LeadTimer.seconds)) { full = true }
            }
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
