import SwiftUI

/// "Insigne": the two medal books side by side on the page, each with its count; "Aproape gata"
/// with the medals closest to being earned, as rings; "Recente" with the newest. A book opens full
/// screen, growing out of its cover. Reached from Profil.
struct InsigneView: View {
    @Environment(BadgeStore.self) private var badges
    @Namespace private var shelf
    @State private var book: InsigneBook?
    @State private var open: Badge?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.countLine(badges.count(BadgeCatalog.all)))
                    .font(.system(.body, design: .serif).italic())
                    .foregroundStyle(Theme.muted)
                books
                    .padding(.top, 22)
                nearly
                recent
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .ktBackground()
        .navigationTitle("Insigne")
        .navigationBarTitleDisplayMode(.large)
        .fullScreenCover(item: $book) { b in
            Group {
                switch b {
                case .passport: PassportView()
                case .album: AlbumView()
                }
            }
            .navigationTransition(.zoom(sourceID: b, in: shelf))
        }
        .sheet(item: $open) { BadgeSheet(badge: $0) }
        .task {
            // Screenshots open a book straight away.
            if LaunchOptions.screen == "passport" { book = .passport }
            if LaunchOptions.screen == "album" { book = .album }
        }
    }

    static func countLine(_ have: Int) -> String { "\(have) din \(BadgeCatalog.all.count) adunate" }

    // MARK: The books

    private var books: some View {
        HStack(alignment: .top, spacing: 22) {
            bookTile(.passport)
            bookTile(.album)
        }
    }

    private func bookTile(_ b: InsigneBook) -> some View {
        let waiting = b == .album && BadgeCatalog.stickers.contains(where: badges.waiting)
        return Button {
            book = b
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                cover(b)
                    .aspectRatio(282 / 470 * 1.18, contentMode: .fit)
                    .shadow(color: .black.opacity(0.22), radius: 12, x: 2, y: 8)
                    .matchedTransitionSource(id: b, in: shelf)
                VStack(alignment: .leading, spacing: 6) {
                    Text(b.title).font(.ktTitle3).foregroundStyle(Theme.text)
                    bookCount(b)
                    if waiting {
                        Text("Ai un abțibild de lipit").font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.accent)
                    }
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func cover(_ b: InsigneBook) -> some View {
        switch b {
        case .passport: PassportShelfCover()
        case .album: AlbumShelfCover()
        }
    }

    private func bookCount(_ b: InsigneBook) -> some View {
        let list = b == .passport ? BadgeCatalog.stamps : BadgeCatalog.stickers
        let have = badges.count(list)
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(have) din \(list.count) \(b.things)")
                .font(.ktFootnote).monospacedDigit()
                .foregroundStyle(Theme.muted)
            BadgeBar(value: Double(have) / Double(max(list.count, 1)), height: 4)
        }
    }

    // MARK: Nearly there

    private struct NearRow: Identifiable {
        let badge: Badge
        let fraction: Double
        let have: Int
        let need: Int
        var id: String { badge.id }
    }

    /// The medals with the most done toward them, not yet earned (no secrets, no single steps).
    private var closest: [NearRow] {
        let rows: [NearRow] = BadgeCatalog.all.compactMap { b in
            guard !badges.earned(b), !b.secret, b.id != "an" else { return nil }
            let p = BadgeEngine.progress(b, badges.state)
            guard p.need > 1, p.have > 0 else { return nil }
            return NearRow(badge: b, fraction: Double(p.have) / Double(p.need), have: p.have, need: p.need)
        }
        return Array(rows.sorted { $0.fraction > $1.fraction }.prefix(4))
    }

    @ViewBuilder
    private var nearly: some View {
        let rows = closest
        if !rows.isEmpty {
            sectionTitle("Aproape gata")
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    PageRule()
                    nearRow(row.badge, fraction: row.fraction, have: row.have, need: row.need)
                }
            }
        }
    }

    private func nearRow(_ b: Badge, fraction: Double, have: Int, need: Int) -> some View {
        Button { open = b } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Theme.border, lineWidth: 4)
                    Circle().trim(from: 0, to: fraction)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    BadgeArt(badge: b, earned: nil, plain: b.kind == .stamp)
                        .padding(10)
                        .opacity(0.85)
                }
                .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text(b.name)
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(b.how)
                        .font(.system(.footnote))
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Text("\(have) din \(need)")
                    .font(.system(.footnote, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .fixedSize()
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Recent

    @ViewBuilder
    private var recent: some View {
        let list = badges.latest(BadgeCatalog.all, 8)
        if !list.isEmpty {
            sectionTitle("Recente")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(list) { b in
                        Button { open = b } label: {
                            VStack(spacing: 6) {
                                BadgeArt(badge: b, earned: badges.earnedDate(b), plain: b.kind == .stamp)
                                    .frame(width: 64, height: 64)
                                Text(b.name)
                                    .font(.system(.caption, weight: .semibold))
                                    .foregroundStyle(Theme.text)
                                    .multilineTextAlignment(.center)
                                Text(Self.shortDay(badges.earnedDate(b)))
                                    .font(.system(.caption2))
                                    .foregroundStyle(Theme.muted)
                            }
                            .frame(width: 86)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.setLocalizedDateFormatFromTemplate("d MMM")
        return f
    }()

    private static func shortDay(_ d: Date?) -> String {
        guard let d else { return "" }
        return dayFormat.string(from: d).replacingOccurrences(of: ".", with: "")
    }

    private func sectionTitle(_ s: String) -> some View {
        SectionHeading(title: s)
            .padding(.top, 32)
            .padding(.bottom, 12)
    }
}

/// The two books.
enum InsigneBook: String, Identifiable, Hashable {
    case passport, album
    var id: String { rawValue }

    var title: String { self == .passport ? "Pașaportul culinar" : "Albumul meu" }
    var things: String { self == .passport ? "timbre" : "abțibilduri" }
}

/// The passport's cover: leather, gold foil emblem and title.
private struct PassportShelfCover: View {
    var body: some View {
        GeometryReader { geo in
            let u = geo.size.width / 100
            ZStack {
                RoundedRectangle(cornerRadius: 4 * u, style: .continuous).fill(PassportView.leather)
                RoundedRectangle(cornerRadius: 4 * u, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                VStack(spacing: 5 * u) {
                    Image.badgeArt("emblem").resizable().renderingMode(.template).scaledToFit()
                        .frame(width: 40 * u).foregroundStyle(PassportView.foil)
                    Text("PAȘAPORT\nCULINAR")
                        .font(.custom(AppFont.displaySemibold, fixedSize: 8.5 * u)).tracking(1.6 * u)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(PassportView.foil)
                }
                // The spine's crease.
                HStack {
                    Rectangle().fill(.black.opacity(0.25)).frame(width: 1.2 * u).padding(.leading, 6 * u)
                    Spacer()
                }
            }
        }
    }
}

/// The album's cover: cardboard cover, wire on the left, a paper label.
private struct AlbumShelfCover: View {
    var body: some View {
        GeometryReader { geo in
            let u = geo.size.width / 100
            ZStack(alignment: .leading) {
                CardboardTexture(color: AlbumView.coverPaper, seed: 1)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 1.5 * u, bottomLeadingRadius: 1.5 * u, bottomTrailingRadius: 5 * u, topTrailingRadius: 5 * u))
                PunchedHoles()
                VStack(spacing: 1.5 * u) {
                    Text("Albumul meu").font(.custom(AppFont.storyDisplay, fixedSize: 10 * u))
                    Text("abțibilduri").font(.custom(AppFont.hand, fixedSize: 8 * u))
                }
                .foregroundStyle(Color(hex: 0x3A2613))
                .padding(.vertical, 5 * u)
                .frame(width: 66 * u)
                .background(RoundedRectangle(cornerRadius: 1 * u).fill(Color(hex: 0xF1E6CF)))
                .overlay(alignment: .top) {
                    TapeStrip(color: Color(hex: 0xF5B453), seed: 4).frame(width: 22 * u, height: 7 * u).rotationEffect(.degrees(-4)).offset(y: -4 * u)
                }
                .rotationEffect(.degrees(-3))
                .offset(x: 20 * u)
            }
        }
    }
}

/// Profil: one row for the medals, both books' counts and the newest three; opens "Insigne".
struct InsigneRow: View {
    @Environment(BadgeStore.self) private var badges
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let latest = badges.latest(BadgeCatalog.all, 3)
        let waiting = BadgeCatalog.stickers.contains(where: badges.waiting)
        HStack(spacing: 14) {
            Image(systemName: "rosette")
                .font(.system(.body, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Insigne").font(.system(.body)).foregroundStyle(Theme.text)
                    if waiting {
                        Circle().fill(Theme.danger).frame(width: 7, height: 7)
                    }
                }
                Text(countLine)
                    .font(.system(.footnote))
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
            }
            Spacer(minLength: 4)
            // With the largest text the words need the whole row: the stamps step aside.
            if !typeSize.isAccessibilitySize {
                HStack(spacing: -10) {
                    ForEach(latest) { b in
                        BadgeArt(badge: b, earned: badges.earnedDate(b), plain: true)
                            .frame(width: 40, height: 40)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Self.hint(waiting))
    }

    private var countLine: String {
        let stamps = badges.count(BadgeCatalog.stamps)
        let stickers = badges.count(BadgeCatalog.stickers)
        return "\(stamps) din \(BadgeCatalog.stamps.count) timbre · \(stickers) din \(BadgeCatalog.stickers.count) abțibilduri"
    }

    static func hint(_ waiting: Bool) -> String {
        waiting ? "Ai un abțibild de lipit" : ""
    }
}
