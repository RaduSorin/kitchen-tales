import SwiftUI
import UIKit

/// A recipe's photo (or one of its step photos), loaded through the files Lambda like the web and
/// then kept on the phone, so the next start shows it at once. While a photo is on its way the card
/// is a calm, empty one; the drawing (`RecipeLabel`) is only for a recipe without a photo, or when
/// the photo cannot be loaded.
struct RecipePhoto: View {
    let recipe: Recipe
    var key: String?
    var cornerRadius: CGFloat = 14
    @Environment(RecipeStore.self) private var store
    @State private var image: UIImage?
    /// The key `image` belongs to.
    @State private var shownKey: String?
    @State private var failed = false

    init(recipe: Recipe, key: String? = nil, cornerRadius: CGFloat = 14) {
        let wanted = key ?? recipe.photoKey
        self.recipe = recipe
        self.key = wanted
        self.cornerRadius = cornerRadius
        let kept = wanted.flatMap { CoverImages.shared.image($0) }
        _image = State(initialValue: kept)
        _shownKey = State(initialValue: kept == nil ? nil : wanted)
    }

    var body: some View {
        // The clear base takes the size it is given, so a wide photo is cropped, never widens the layout.
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .transition(.opacity)
                } else if Self.waits(key: key, demo: recipe.demoPhoto, failed: failed) {
                    PhotoPlaceholder().transition(.opacity)
                } else {
                    RecipeLabel(category: recipe.category)
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: key ?? recipe.demoPhoto) { await load() }
        .accessibilityHidden(true)
    }

    private func load() async {
        if key == recipe.photoKey, let demo = recipe.demoPhoto {
            image = DemoPhotos.image(demo)
            failed = image == nil
            return
        }
        guard let key, !key.isEmpty else { image = nil; shownKey = nil; return }
        if image != nil, shownKey == key { return }
        if let hit = CoverImages.shared.image(key) { show(hit, key); return }
        image = nil
        failed = false
        if let saved = await CoverImages.shared.saved(key) {
            if !Task.isCancelled { show(saved, key) }
            return
        }
        // One more try a moment later, as for story covers: with a page of photos asking at once, a
        // link can fail.
        for attempt in 0..<2 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(1.5)) }
            guard !Task.isCancelled else { return }
            if let links = store.links, let url = await links.url(for: key, ref: recipe.fileRef),
               let loaded = try? await URLSession.shared.data(from: url), let picture = UIImage(data: loaded.0) {
                CoverImages.shared.keep(picture, key, data: loaded.0)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.25)) { show(picture, key) }
                return
            }
        }
        if !Task.isCancelled { failed = true }
    }

    private func show(_ picture: UIImage, _ key: String) {
        image = picture
        shownKey = key
        failed = false
    }

    /// Whether a photo is still expected, so the empty card shows instead of the drawing.
    nonisolated static func waits(key: String?, demo: String?, failed: Bool) -> Bool {
        !failed && (demo != nil || !(key ?? "").isEmpty)
    }
}

/// The empty card shown while a photo loads: paper tones that breathe slowly (still with Reduce Motion).
struct PhotoPlaceholder: View {
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if still {
            Theme.surface2
        } else {
            Theme.surface2.phaseAnimator([1.0, 0.55]) { card, strength in
                card.opacity(strength)
            } animation: { _ in .easeInOut(duration: 0.9) }
            .background(Theme.surface)
        }
    }
}

/// The dish photos bundled for screenshots (Resources/Demo).
@MainActor enum DemoPhotos {
    private static var loaded: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage? {
        if let hit = loaded[name] { return hit }
        guard let url = Bundle.main.url(forResource: "demo-\(name)", withExtension: "jpg"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        loaded[name] = image
        return image
    }

    /// A bundled story cover for a `demo:` key (screenshots only).
    static func cover(_ key: String) -> UIImage? {
        key.hasPrefix("demo:") ? image(String(key.dropFirst(5))) : nil
    }
}

/// A recipe without a photo: a warm card with the line drawing of its category (a bowl, a pan, a
/// loaf or a glass). The name is always written next to it, so the card does not repeat it.
struct RecipeLabel: View {
    let category: String

    enum Kind: Equatable { case bowl, pan, bread, glass }

    /// The drawing for a category, from words in its name (the user names categories freely).
    nonisolated static func kind(_ category: String) -> Kind {
        let c = category.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "ro"))
        if ["ciorb", "sup", "bors", "zeam"].contains(where: { c.contains($0) }) { return .bowl }
        if ["patiser", "desert", "dulc", "prajitur", "tort", "paine", "cozonac", "aluat", "biscu"].contains(where: { c.contains($0) }) { return .bread }
        if ["bautur", "smoothie", "suc", "cocktail", "limonad", "ceai", "cafea"].contains(where: { c.contains($0) }) { return .glass }
        return .pan
    }

    /// Warm tints (light centre, darker edge) for the light and the dark look.
    private static let centre = Color(light: 0xF8E7D3, dark: 0x3D261A)
    private static let edge = Color(light: 0xEBD2B6, dark: 0x2B1B13)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let s = min(w, h) * (w < 90 ? 0.62 : 0.5)
            ZStack {
                RadialGradient(colors: [Self.centre, Self.edge], center: UnitPoint(x: 0.5, y: 0.4),
                               startRadius: 0, endRadius: max(w, h) * 0.8)
                RecipeLabelDrawing(kind: Self.kind(category)).frame(width: s, height: s)
            }
            .frame(width: w, height: h)
        }
    }
}

/// The small gold line drawing of a recipe label: bowl, pan, loaf or glass.
struct RecipeLabelDrawing: View {
    let kind: RecipeLabel.Kind

    var body: some View {
        Canvas { ctx, size in
            let u = size.width / 100
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * u, y: y * u) }
            var path = Path()
            switch kind {
            case .bowl:
                path.move(to: p(18, 46)); path.addLine(to: p(82, 46))
                path.addCurve(to: p(18, 46), control1: p(80, 78), control2: p(20, 78))
                path.move(to: p(38, 76)); path.addLine(to: p(62, 76))
                for x in [38.0, 50.0, 62.0] {
                    path.move(to: p(x, 38)); path.addCurve(to: p(x + 3, 22), control1: p(x - 4, 32), control2: p(x + 6, 28))
                }
            case .pan:
                path.addEllipse(in: CGRect(origin: p(14, 32), size: CGSize(width: 50 * u, height: 50 * u)))
                path.addEllipse(in: CGRect(origin: p(22, 40), size: CGSize(width: 34 * u, height: 34 * u)))
                path.move(to: p(63, 52)); path.addLine(to: p(90, 42))
            case .bread:
                path.move(to: p(16, 72)); path.addLine(to: p(16, 54))
                path.addCurve(to: p(84, 54), control1: p(16, 26), control2: p(84, 26))
                path.addLine(to: p(84, 72)); path.closeSubpath()
                for x in [36.0, 50.0, 64.0] { path.move(to: p(x - 4, 52)); path.addLine(to: p(x + 4, 42)) }
            case .glass:
                path.move(to: p(30, 22)); path.addLine(to: p(70, 22)); path.addLine(to: p(63, 84)); path.addLine(to: p(37, 84)); path.closeSubpath()
                path.move(to: p(33, 42)); path.addLine(to: p(67, 42))
                path.move(to: p(58, 10)); path.addLine(to: p(52, 42))
            }
            ctx.stroke(path, with: .color(Theme.accent), style: StrokeStyle(lineWidth: max(1.2, 2.4 * u), lineCap: .round, lineJoin: .round))
        }
    }
}

/// The old placeholder (PlatePlaceholder.tsx): a small gold steaming plate on a dark card
/// tinted in a warm colour picked from the title; outside its square the card has the tint's
/// dark edge colour, so it fills a thumbnail, a wide card or a hero the same way.
struct PlateDrawing: View {
    let seed: String

    static let tints: [(UInt32, UInt32)] = [(0xA05A3C, 0x24160E), (0x5A7846, 0x151A11), (0x8C3C50, 0x200F15),
                                            (0xA07832, 0x22180B), (0x46647E, 0x10161D), (0x7A4E8C, 0x19111E)]

    /// The web's string hash: h = h * 31 + code point, in 32 bits, then its absolute value.
    nonisolated static func index(_ seed: String) -> Int {
        var h: Int32 = 0
        for c in seed.unicodeScalars { h = h &* 31 &+ Int32(bitPattern: c.value) }
        return Int(h.magnitude % UInt32(tints.count))
    }

    var body: some View {
        let (tint, edge) = Self.tints[Self.index(seed)]
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Color(hex: edge)
                RadialGradient(colors: [Color(hex: tint).opacity(0.85), Color(hex: edge)], center: .center, startRadius: 0, endRadius: s * 0.5)
                    .frame(width: s, height: s)
                    .offset(y: -s * 0.04)
                Canvas { ctx, size in
                    let u = size.width / 100
                    let style = StrokeStyle(lineWidth: 1.6 * u, lineCap: .round)
                    ctx.stroke(Path(ellipseIn: CGRect(x: 35 * u, y: 40 * u, width: 30 * u, height: 30 * u)), with: .color(Theme.accent), style: style)
                    ctx.stroke(Path(ellipseIn: CGRect(x: 40.2 * u, y: 45.2 * u, width: 19.6 * u, height: 19.6 * u)),
                               with: .color(Theme.accent.opacity(0.6)), style: style)
                    var steam = Path()
                    for x in [43.0, 50.0, 57.0] {
                        steam.move(to: CGPoint(x: x * u, y: 38.5 * u))
                        steam.addCurve(to: CGPoint(x: (x + 2.8) * u, y: 32.9 * u),
                                       control1: CGPoint(x: x * u, y: 35.7 * u), control2: CGPoint(x: (x + 2.8) * u, y: 35.7 * u))
                    }
                    ctx.stroke(steam, with: .color(Theme.accent.opacity(0.8)), style: style)
                }
                .frame(width: s, height: s)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

extension View {
    /// The recipes background: the notebook paper.
    func ktKitchenBackground() -> some View {
        paperBackground()
    }
}
