import SwiftUI
import UIKit

/// Coordinates are in source pixels and keyed by stable catalog ID, never by display order.
@MainActor
enum PinAtlas {
    static let frames: [String: [Int]] = {
        guard let url = Bundle.main.url(forResource: "c3-pins", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let frames = try? JSONDecoder().decode([String: [Int]].self, from: data) else { return [:] }
        return frames
    }()

    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ key: String) -> UIImage? {
        if let hit = cache.object(forKey: key as NSString) { return hit }
        guard let f = frames[key], f.count == 5,
              let source = UIImage(named: "c3-pins-\(f[0])")?.cgImage else { return nil }
        let rect = CGRect(x: CGFloat(f[1]), y: CGFloat(f[2]), width: CGFloat(f[3]), height: CGFloat(f[4]))
        guard !rect.isEmpty, CGRect(x: 0, y: 0, width: CGFloat(source.width), height: CGFloat(source.height)).contains(rect),
              let crop = source.cropping(to: rect) else { return nil }
        let image = UIImage(cgImage: crop)
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

enum InsigneBook: String, Identifiable {
    case passport, album
    var id: String { rawValue }
    var title: String { self == .album ? "Album de povești" : "Pașaport culinar" }
    var palette: FamilyPalette { self == .album ? .stories : .kitchen }
    var items: [Badge] { self == .album ? BadgeCatalog.stickers : BadgeCatalog.stamps }
    var groups: [String] { self == .album ? BadgeCatalog.stickerGroups : BadgeCatalog.stampGroups }
    var cover: String { self == .album ? "cover-s" : "cover-k" }
    var gift: String { self == .album ? "gift-s" : "gift-k" }
    var action: String { self == .album ? "Vezi în album" : "Vezi în pașaport" }
}

extension Badge {
    var book: InsigneBook { kind == .stamp ? .passport : .album }
}

/// Do not expose a surprise through search, artwork, counters or accessibility labels.
struct PinStatus {
    let badge: Badge
    let earned: Bool
    let have: Int
    let need: Int
    var hidden: Bool { badge.secret && !earned }
    var name: String { hidden ? "Surpriză" : badge.name }
    var picture: String { hidden ? badge.book.gift : badge.id }
    var fraction: Double { Double(have) / Double(max(1, need)) }
    var counting: Bool { !hidden && !earned && have > 0 && need > 1 }
    var progress: String { "\(have) din \(need)" }
    /// Full colour means earned: everything still to get is grey, a wrapped surprise included.
    var saturation: Double { earned ? 1 : counting ? 0.62 : 0.12 }
    var opacity: Double { earned || counting ? 1 : 0.42 }
    var label: String {
        if hidden { return "Insignă secretă" }
        if earned { return "Obținută" }
        return counting ? progress : "De obținut"
    }

    init(_ badge: Badge, _ state: BadgeState) {
        self.badge = badge
        earned = state.earned[badge.id] != nil
        let p = BadgeEngine.progress(badge, state)
        have = max(0, p.have)
        need = p.need
    }

    static func closest(_ state: BadgeState) -> [Badge] {
        let all: [PinStatus] = BadgeCatalog.all.map { PinStatus($0, state) }
        let counting: [PinStatus] = all.filter { $0.counting && $0.have < $0.need }
        let ordered: [PinStatus] = counting.sorted { $0.fraction > $1.fraction }
        return ordered.map(\.badge)
    }

    static func search(_ items: [Badge], query: String, state: BadgeState) -> [Badge] {
        let q = StoryStore.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return items.filter { b in
            !PinStatus(b, state).hidden && (q.isEmpty || StoryStore.fold(b.name + " " + b.group).contains(q))
        }
    }
}

struct EnamelPin: View {
    let key: String
    var medallion = false
    var saturation = 1.0
    var opacity = 1.0
    @Environment(\.colorScheme) private var scheme

    /// On paper the picture blends straight into the page, so nothing may group it first: its white
    /// square would show. On the ivory disk it is flattened and cut round before it is dimmed.
    var body: some View {
        Group {
            if medallion || scheme == .dark {
                ZStack {
                    Circle().fill(FamilyPalette.coverIvory)
                        .overlay(Circle().strokeBorder(FamilyPalette.coverGold, lineWidth: medallion ? 4 : 1))
                    art(saturation: 1).scaleEffect(0.78).blendMode(.multiply)
                }
                .compositingGroup().clipShape(Circle())
                .saturation(saturation).opacity(opacity)
            } else {
                // Not every picture is square: it stays in the middle of a square place.
                Color.clear.overlay { art(saturation: saturation).opacity(opacity).blendMode(.multiply) }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func art(saturation: Double) -> some View {
        if let image = PinAtlas.image(key) {
            Image(uiImage: image).resizable().scaledToFit()
                .contrast(1.055).saturation(saturation)
                // Clamps the white background to 1: contrast pushes it higher, which lightens the paper.
                .drawingGroup()
        } else {
            Image(systemName: "rosette").resizable().scaledToFit().foregroundStyle(Theme.accent)
        }
    }
}

extension View {
    /// A tapped pin's page grows from here. The mark sits behind the pin, because the pin blends into
    /// the paper and nothing may group it.
    func pinZoomSource(_ key: String) -> some View {
        // Not quite clear: a view that draws nothing may not count as a place to grow from.
        background { Color.white.opacity(0.01).recipeZoomSource(key, cornerRadius: 42) }
    }
}

struct PinCover: View {
    let book: InsigneBook

    var body: some View {
        book.palette.photoInk.overlay {
            if let image = PinAtlas.image(book.cover) {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .overlay {
            LinearGradient(colors: [.black.opacity(0.65), .black.opacity(0.38), .clear],
                           startPoint: .leading, endPoint: .trailing)
        }
        .clipped().accessibilityHidden(true)
    }
}

struct PinGrid: View {
    let items: [Badge]
    var highlighted: String? = nil
    /// Before the badge's id in the key its page grows from: the same badge can be on a screen twice.
    var zoom = "pin-"
    let select: (Badge) -> Void
    @Environment(BadgeStore.self) private var badges
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let count = size.isAccessibilitySize ? 1 : size >= .xxLarge ? 2 : 3
        PinRows(count: count) {
            ForEach(items) { badge in
                let status = PinStatus(badge, badges.state)
                let palette = badge.book.palette
                Button { select(badge) } label: {
                    VStack(spacing: 8) {
                        EnamelPin(key: status.picture,
                                  saturation: status.saturation, opacity: status.opacity)
                            .pinZoomSource(zoom + badge.id)
                            .frame(maxWidth: 84)
                        Text(status.name).font(.subheadline.bold()).foregroundStyle(palette.ink)
                        if status.counting {
                            ProgressView(value: status.fraction).tint(palette.accent).frame(maxWidth: 82)
                            Text(status.progress).font(.footnote.monospacedDigit()).foregroundStyle(palette.muted)
                        } else if !status.earned {
                            Label(status.hidden ? "Secretă" : "De obținut", systemImage: "lock")
                                .font(.footnote).foregroundStyle(palette.muted)
                        } else if badges.waiting(badge) {
                            Text("Nouă").font(.footnote.bold()).foregroundStyle(palette.accent)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .background {
                    if badge.id == highlighted {
                        RoundedRectangle(cornerRadius: Theme.Radius.card)
                            .fill(palette.accent.opacity(0.10))
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(palette.accent, lineWidth: 1.5))
                            .padding(-4)
                    }
                }
                .accessibilityLabel(status.name)
                .accessibilityValue(status.label)
                .accessibilityIdentifier(status.hidden ? "pin.secret" : "pin." + badge.id)
                .id(badge.id)
            }
        }
    }
}

/// Equal columns, each row as tall as its tallest pin. Not a `LazyVGrid`: that one guesses its height
/// from the first rows, and on the book pages the wrong guess moved the filters above it.
private struct PinRows: Layout {
    let count: Int
    private let gap: CGFloat = 8
    private let rowGap: CGFloat = 24

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = rowHeights(subviews, column: column(width))
        let gaps = rowGap * CGFloat(max(0, heights.count - 1))
        return CGSize(width: width, height: heights.reduce(0, +) + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let column = column(bounds.width)
        var y = bounds.minY
        for (row, height) in rowHeights(subviews, column: column).enumerated() {
            let first = row * count
            for index in first..<min(first + count, subviews.count) {
                let x = bounds.minX + CGFloat(index - first) * (column + gap)
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                                      proposal: ProposedViewSize(width: column, height: nil))
            }
            y += height + rowGap
        }
    }

    private func column(_ width: CGFloat) -> CGFloat {
        max(0, (width - gap * CGFloat(count - 1)) / CGFloat(count))
    }

    private func rowHeights(_ subviews: Subviews, column: CGFloat) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: count).map { first in
            let row = subviews[first..<min(first + count, subviews.count)]
            let proposal = ProposedViewSize(width: column, height: nil)
            return row.map { $0.sizeThatFits(proposal).height }.max() ?? 0
        }
    }
}
