import SwiftUI

/// "Raft cu vitrină" (the web's components/BookShelf.tsx): the folder's stories stand on wooden
/// shelves with their spines out, and the chosen one's cover sits in the window above. Tap a
/// spine to choose it, tap it again (or the cover) to listen; ‹ › step to the next book. Keep a
/// finger on the spines and slide sideways: the book under the finger is chosen, with a tick for
/// each one (an up-and-down slide still scrolls the page, like `touch-action: pan-y` on the web).
struct BookShelfView: View {
    let stories: [Story]
    let folderName: String
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var chosen: String?
    @State private var width: CGFloat = 0
    /// Where each spine stands, in the shelves' own space, so a slide knows which book is under the finger.
    @State private var frames: [String: CGRect] = [:]
    /// The window is pinned at the top of the page (it gets its frosted background).
    @State private var pinned = false

    static let sheen = 0.06
    private static let gap: CGFloat = 3
    private static let full: CGFloat = 180

    var body: some View {
        let sel = stories.first { $0.id == (chosen ?? Self.pick(folderName)) } ?? stories.first
        // As on the web, the window with the chosen cover stays pinned at the top and the shelves
        // scroll beneath it; once pinned it gets a frosted background so the books don't show through.
        LazyVStack(spacing: 18, pinnedViews: size.isAccessibilitySize || heightClass == .compact ? [] : [.sectionHeaders]) {
            Section {
                VStack(spacing: 0) {
                    ForEach(Array(rows().enumerated()), id: \.offset) { _, row in
                        shelf(row, sel: sel)
                    }
                }
                .frame(maxWidth: .infinity)
                .coordinateSpace(.named(Self.space))
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .gesture(SidewaysSlide { p in if let id = book(at: p) { choose(id) } })
                .onChange(of: stories.map(\.id)) { _, ids in
                    let visible = Set(ids)
                    frames = frames.filter { visible.contains($0.key) }
                }
            } header: {
                if let sel { pinnedWindow(sel) }
            }
        }
        .padding(.horizontal, 16)
    }

    /// The window as the section's pinned header, with the frosted background once it is stuck.
    private func pinnedWindow(_ s: Story) -> some View {
        window(s)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .background {
                // Reaches up under the status bar too, so nothing shows above the window.
                ZStack {
                    if !opaque { Rectangle().fill(.ultraThinMaterial) }
                    FamilyPalette.stories.paper.opacity(opaque ? 1 : 0.94)
                }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26))
                .shadow(color: .black.opacity(0.18), radius: 12, y: 10)
                .padding(.horizontal, -16)
                .padding(.top, -120)
                .opacity(pinned ? 1 : 0)
                .allowsHitTesting(false)
            }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY < 1 } action: { pinned = $0 }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: pinned)
    }

    // MARK: The window

    private func window(_ s: Story) -> some View {
        let i = stories.firstIndex { $0.id == s.id } ?? 0
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                arrow("chevron.left", enabled: i > 0) { choose(stories[i - 1].id) }
                Button { open(s) } label: {
                    StoryCover(story: s, cornerRadius: 24)
                        .frame(width: size.isAccessibilitySize ? 124 : 172, height: size.isAccessibilitySize ? 124 : 172)
                        .shadow(color: FamilyPalette.stories.photoInk.opacity(0.22), radius: 10, y: 6)
                        .overlay(alignment: .bottomTrailing) { PlayDisc().softShadow().offset(x: 8, y: 8) }
                        .id(s.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                .buttonStyle(PressableStyle())
                .storyContextMenu(s)
                .accessibilityLabel("Ascultă „\(s.title)”")
                arrow("chevron.right", enabled: i < stories.count - 1) { choose(stories[i + 1].id) }
            }
            Text(s.title)
                .font(.ktStoryTitle)
                .foregroundStyle(FamilyPalette.stories.ink)
                .multilineTextAlignment(.center)
                .lineLimit(size.isAccessibilitySize ? nil : 2)
            Text(Self.meta(s))
                .font(.ktFootnote)
                .foregroundStyle(FamilyPalette.stories.muted)
        }
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { CoverGlow(story: s).frame(width: 260, height: 220) }
        .animation(reduceMotion ? nil : .snappy, value: s.id)
    }

    private func arrow(_ symbol: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(FamilyPalette.stories.accent.opacity(enabled ? 1 : 0.35))
                .frame(width: 44, height: 44)
        }
        .disabled(!enabled)
        .accessibilityLabel(symbol == "chevron.left" ? "Povestea dinainte" : "Povestea următoare")
    }

    // MARK: The shelves

    private func rows() -> [[Story]] {
        guard width > 0 else { return stories.map { [$0] } }
        var rows: [[Story]] = []
        var cur: [Story] = []
        var used: CGFloat = 0
        for s in stories {
            let w = Self.spineWidth(s) + Self.gap
            if used + w > width - 20, !cur.isEmpty { rows.append(cur); cur = []; used = 0 }
            cur.append(s); used += w
        }
        if !cur.isEmpty { rows.append(cur) }
        return rows
    }

    private func shelf(_ row: [Story], sel: Story?) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: Self.gap) {
                ForEach(row) { s in
                    let on = s.id == sel?.id
                    Button {
                        if on { open(s) } else { choose(s.id) }
                    } label: {
                        Spine(story: s, on: on)
                            .frame(width: Self.spineWidth(s), height: Self.spineHeight(s.title))
                            .overlay(alignment: .top) { QueuePlaceBadge(id: s.id).offset(y: -22) }
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { frames[s.id] = $0 }
                    .buttonStyle(.plain)
                    .offset(y: on ? -18 : 0)
                    .zIndex(on ? 1 : 0)
                    .accessibilityLabel(s.title)
                    .accessibilityHint(on ? "Ascultă povestea" : "Arată coperta și detaliile")
                    .accessibilityIdentifier("shelf.spine." + s.id)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .bottom) {
                EllipticalGradient(colors: [FamilyPalette.stories.accent.opacity(0.14), FamilyPalette.stories.accent.opacity(0.04), .clear],
                                   center: .bottom, endRadiusFraction: 0.75)
                    .frame(height: Self.full * 0.75)
                    .allowsHitTesting(false)
            }
            // The plank the books stand on.
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(hex: 0x6B4A33), Color(hex: 0x38261A)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(FamilyPalette.coverGold.opacity(0.55)).frame(height: 1) }
                .frame(height: 13)
                .shadow(color: FamilyPalette.stories.photoInk.opacity(0.23), radius: 6, y: 5)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: sel?.id)
    }

    /// The book under the finger: on the shelf the finger is over (from a little above the tallest
    /// book down to the plank), the spine it is on or the one whose gap it is in.
    private func book(at p: CGPoint) -> String? {
        let half = Self.gap / 2
        for (id, f) in frames where p.x >= f.minX - half && p.x <= f.maxX + half && p.y >= f.minY - 40 && p.y <= f.maxY + 13 {
            return id
        }
        return nil
    }

    private func choose(_ id: String) {
        guard id != (chosen ?? Self.pick(folderName) ?? stories.first?.id) else { return }
        chosen = id
        UserDefaults.standard.set(id, forKey: Self.pickKey(folderName))
        if shelfClick { Haptics.select() }
    }

    private func open(_ s: Story) {
        Haptics.tap()
        Task { await player.play(s, queue: stories, store: store) }
        player.showsPlayer = true
    }

    // MARK: Sizes (src/lib/shelf.ts)

    private static let space = "shelfBooks"

    private static func pickKey(_ folder: String) -> String { "kt-shelf-pick-\(folder)" }
    static func pick(_ folder: String) -> String? { UserDefaults.standard.string(forKey: pickKey(folder)) }

    /// Keep a full touch target even for the shortest recording.
    static func spineWidth(_ s: Story) -> CGFloat {
        guard let seconds = s.durationSec, seconds > 0 else { return FamilyLayout.target + 6 }
        let minutes = min(15, max(3, seconds / 60))
        return FamilyLayout.target + CGFloat((minutes - 3).rounded())
    }

    /// 86–100% of the shelf's book height, from the title (FNV-1a, like the web).
    nonisolated static func spineHeight(_ title: String, full: CGFloat = 180) -> CGFloat {
        var h: UInt32 = 2166136261
        for c in title.unicodeScalars { h ^= c.value; h = h &* 16777619 }
        return CGFloat((Double(full) * (0.86 + 0.14 * Double(h % 1000) / 1000)).rounded())
    }

    /// "12 min · continuă de la 3:12" (bookMeta).
    static func meta(_ s: Story) -> String {
        var parts: [String] = []
        if let m = s.minutesLabel { parts.append(m) }
        let pos = PlaybackMemory.position(s.id)
        if pos > 5 { parts.append("continuă de la \(clockTime(pos))") }
        return parts.joined(separator: " · ")
    }
}

/// What is printed on a spine (collector's edition): two gold bands, the title in gold from top
/// to bottom, a heart for a favourite, a small moon and the length at the foot; the cloth is the
/// cover's colour, darkened. A gold ribbon hangs from the book you were listening to.
private struct Spine: View {
    let story: Story
    let on: Bool

    var body: some View {
        let scene = CoverScene.of(story)
        ZStack(alignment: .topTrailing) {
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4)
                .fill(LinearGradient(colors: [Color(hex: scene.bottom), Color(hex: scene.hill)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    LinearGradient(stops: [.init(color: .white.opacity(BookShelfView.sheen), location: 0), .init(color: .clear, location: 0.25),
                                           .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.45), location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4))
                }
            VStack(spacing: 6) {
                band
                // The title runs top to bottom; its slot is as tall as the spine allows.
                GeometryReader { g in
                    Text(story.title)
                        .font(.system(.footnote, design: .serif, weight: .semibold))
                        .foregroundStyle(FamilyPalette.coverIvory)
                        .tracking(0.3)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(width: g.size.height, height: g.size.width)
                        .rotationEffect(.degrees(90))
                        .position(x: g.size.width / 2, y: g.size.height / 2)
                }
                if story.favorite {
                    Image(systemName: "heart.fill").font(.system(size: 9))
                }
                band
                Image(systemName: "moon.fill").font(.system(size: 10))
                if let d = story.durationSec, d > 0 {
                    Text("\(max(1, Int((d / 60).rounded())))′")
                        .font(.system(.caption2, weight: .bold))
                }
            }
            .foregroundStyle(FamilyPalette.coverGold)
            // The full title and duration scale without a cap above the shelf.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            if PlaybackMemory.position(story.id) > 5 {
                Rectangle().fill(FamilyPalette.coverGold).frame(width: 7, height: 28).padding(.trailing, 4)
                    .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
            }
        }
        .overlay {
            if on {
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4)
                    .strokeBorder(FamilyPalette.coverGold, lineWidth: 2)
            }
        }
        .shadow(color: .black.opacity(on ? 0.6 : 0.4), radius: on ? 12 : 0, x: on ? 0 : 1, y: on ? 14 : 0)
    }

    private var band: some View {
        Rectangle()
            .fill(.clear)
            .frame(height: 4)
            .overlay(alignment: .top) { Rectangle().frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().frame(height: 1) }
            .opacity(0.8)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .scaleEffect(x: 0.7)
    }
}

/// A one-finger slide that only starts when it goes more sideways than up or down, so the page
/// still scrolls; the scroll view waits for it to give up first. Reports the finger's position in
/// the view it is on, from the start of the slide until the finger lifts.
private struct SidewaysSlide: UIGestureRecognizerRepresentable {
    let moved: (CGPoint) -> Void

    init(_ moved: @escaping (CGPoint) -> Void) { self.moved = moved }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
    }
}
