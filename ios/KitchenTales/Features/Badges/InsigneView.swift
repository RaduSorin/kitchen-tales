import SwiftUI

enum PinPage: Identifiable {
    case book(InsigneBook), recent, close, search

    var id: String { title }
    /// Only the two books grow from their covers.
    var zoomKey: String? {
        if case .book(let book) = self { return "book-" + book.rawValue }
        return nil
    }
    var isSearch: Bool {
        if case .search = self { return true }
        return false
    }
    var title: String {
        switch self {
        case .book(let book): book.title
        case .recent: "Obținute recent"
        case .close: "Aproape gata"
        case .search: "Caută insigne"
        }
    }
}

/// A badge and the pin its page grows from. The two travel together: a key kept apart is still the
/// old one when the page is made, and the page then grows from the middle of the screen.
private struct PinOpening: Identifiable {
    let badge: Badge
    let zoom: String
    var id: String { zoom }
}

struct InsigneView: View {
    var standalone = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.profileNight) private var night
    @Environment(BadgeStore.self) private var badges
    @Environment(\.dynamicTypeSize) private var size
    @State private var page: PinPage?
    @State private var open: PinOpening?
    @State private var focus: Badge?
    @State private var launched = false
    @State private var ringFilled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var palette: FamilyPalette { night ? .stories : .kitchen }

    var body: some View {
        let recent = badges.latest(BadgeCatalog.all, 3)
        let closest = PinStatus.closest(badges.state)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Insigne").font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                        Text("\(badges.count(BadgeCatalog.all)) din \(BadgeCatalog.all.count) obținute")
                            .font(.ktCallout).foregroundStyle(palette.muted)
                    }
                    Spacer()
                    ring
                }
                if !recent.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        FamilyHeading(title: PinPage.recent.title, palette: palette) { all(.recent) }
                        PinGrid(items: recent, zoom: "recent-") { show($0, from: "recent-") }
                    }
                } else {
                    Text("Scrie prima rețetă sau ascultă o poveste până la capăt pentru a primi o insignă.")
                        .font(.ktBody).foregroundStyle(palette.muted)
                }
                VStack(spacing: 16) {
                    cover(.passport)
                    cover(.album)
                }
                if !closest.isEmpty {
                    nearest(Array(closest.prefix(3)))
                }
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, FamilyLayout.gutter).padding(.bottom, 32)
            .frame(maxWidth: 650)
        }
        .paperGround(palette)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if standalone {
                ToolbarItem(placement: .cancellationAction) { Button("Închide") { dismiss() } }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Caută insigne", systemImage: "magnifyingglass") { page = .search }
            }
        }
        .tint(palette.accent)
        .fullScreenCover(item: $open, onDismiss: {
            if let focus { page = .book(focus.book) }
        }) { opening in
            BadgeSheet(badge: opening.badge) { focus = opening.badge }.recipeZoomPage(opening.zoom)
        }
        .fullScreenCover(item: $page, onDismiss: { focus = nil }) { selected in
            PinGallery(page: selected, initial: focus).recipeZoomPage(selected.zoomKey)
        }
        .recipeZoomSpace()
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.9)) { ringFilled = true }
            guard !launched else { return }
            launched = true
            if LaunchOptions.screen == "passport" { page = .book(.passport) }
            if LaunchOptions.screen == "album" { page = .book(.album) }
        }
    }

    private func show(_ badge: Badge, from prefix: String) {
        open = PinOpening(badge: badge, zoom: prefix + badge.id)
    }

    private var ring: some View {
        let earned = CGFloat(badges.count(BadgeCatalog.all)) / CGFloat(BadgeCatalog.all.count)
        return ZStack {
            Circle().stroke(palette.muted.opacity(0.18), lineWidth: 5)
            Circle().trim(from: 0, to: ringFilled ? earned : 0)
                .stroke(palette.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            Image(systemName: "rosette").font(.title).foregroundStyle(palette.accent)
        }
        .frame(width: 56, height: 56).accessibilityHidden(true)
    }

    private func nearest(_ items: [Badge]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FamilyHeading(title: PinPage.close.title, palette: palette) { all(.close) }
            VStack(spacing: 16) {
                ForEach(items) { badge in
                    Button { show(badge, from: "near-") } label: { nearestRow(badge) }
                        .buttonStyle(PressableStyle())
                }
            }
            .padding(16)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
    }

    private func nearestRow(_ badge: Badge) -> some View {
        let status = PinStatus(badge, badges.state)
        return HStack(spacing: 16) {
            EnamelPin(key: badge.id).pinZoomSource("near-" + badge.id).frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 8) {
                FamilyLayout.row(size) {
                    Text(badge.name).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                    Text(status.progress).font(.footnote.monospacedDigit()).foregroundStyle(palette.muted)
                }
                ProgressView(value: status.fraction).tint(palette.accent).accessibilityHidden(true)
            }
            RowChevron(palette: palette)
        }
        .multilineTextAlignment(.leading).contentShape(Rectangle())
    }

    private func all(_ route: PinPage) -> some View {
        Button { page = route } label: {
            HStack(spacing: 4) {
                Text("Toate")
                Image(systemName: "chevron.right").font(.footnote.bold())
            }
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Toate · " + route.title)
    }

    private func cover(_ book: InsigneBook) -> some View {
        let count = badges.count(book.items)
        return Button { page = .book(book) } label: {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(book.title).font(.ktTitle2)
                    Text("\(count) din \(book.items.count) obținute").font(.footnote.bold())
                    ProgressView(value: Double(count), total: Double(book.items.count))
                        .tint(FamilyPalette.coverGold).accessibilityHidden(true)
                }
                .frame(maxWidth: size.isAccessibilitySize ? .infinity : 150, alignment: .leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").familyCircle(book.palette, size: 32).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading).foregroundStyle(.white)
            .padding(16).frame(minHeight: 144)
            .background { PinCover(book: book) }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .recipeZoomSource("book-" + book.rawValue, cornerRadius: 24)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("insigne." + book.rawValue)
    }
}

struct PinGallery: View {
    let page: PinPage
    var initial: Badge? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(BadgeStore.self) private var badges
    @Environment(KidMode.self) private var kid
    @State private var filter = 0
    @State private var query = ""
    @State private var searching = false
    @State private var paperBook = false
    @State private var open: Badge?
    @State private var jump: Badge?
    @State private var nested: Badge?
    @State private var scrolled = false
    @State private var highlighted: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var book: InsigneBook? {
        if case .book(let value) = page { return value }
        return nil
    }
    private var palette: FamilyPalette { book?.palette ?? .kitchen }
    private var items: [Badge] {
        switch page {
        case .recent: badges.latest(BadgeCatalog.all, BadgeCatalog.all.count)
        case .close: PinStatus.closest(badges.state)
        case .search: PinStatus.search(BadgeCatalog.all, query: query, state: badges.state)
        case .book(let value):
            searching ? PinStatus.search(value.items, query: query, state: badges.state)
                      : value.items.filter { filter == 0 || badges.earned($0) == (filter == 1) }
        }
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    header
                    VStack(alignment: .leading, spacing: FamilyLayout.section) {
                        if searching || page.isSearch {
                            HStack {
                                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                                TextField("Caută insigne", text: $query).autocorrectionDisabled()
                                if !query.isEmpty {
                                    Button("Șterge", systemImage: "xmark.circle.fill") { query = "" }
                                        .labelStyle(.iconOnly).frame(width: 44, height: 44)
                                }
                            }
                            .padding(.horizontal, 16).frame(minHeight: 48)
                            .background(palette.secondarySurface, in: RoundedRectangle(cornerRadius: 16))
                        } else if book != nil {
                            FamilySections(palette: palette, items: [0, 1, 2], selection: filter,
                                           label: { ["Toate", "Obținute", "De obținut"][$0] }) { choice in
                                withAnimation(reduceMotion ? nil : .snappy) { filter = choice }
                            }
                        }
                        groups
                    }
                    .padding(16).padding(.bottom, 32)
                    .frame(maxWidth: 650, alignment: .topLeading)
                    .background { FamilyPaper(palette: palette).clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet)) }
                    .padding(.top, -24)
                }
                .foregroundStyle(palette.ink)
            }
            .scrollDismissesKeyboard(.immediately)
            .leadReachesTop()
            .modifier(ClearTopEdge(clear: !scrolled))
            .paperGround(palette)
            .tint(palette.accent)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 52
            } action: { _, value in scrolled = value }
            .overlay(alignment: .topLeading) {
                if scrolled {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").familyCircle(palette)
                            .softShadow()
                    }
                    .accessibilityLabel("Închide")
                    .padding(.leading, 16)
                }
            }
            .accessibilityAction(.escape) { dismiss() }
            .task(id: initial?.id) {
                if let initial { highlighted = initial.id }
            }
            .task(id: highlighted) {
                guard let highlighted else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                reader.scrollTo(highlighted, anchor: .center)
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { self.highlighted = nil }
            }
            .fullScreenCover(item: $open, onDismiss: {
                guard let target = jump else { return }
                if book == nil { nested = target }
                else {
                    searching = false
                    query = ""
                    filter = 0
                    highlighted = target.id
                }
                jump = nil
            }) { badge in
                BadgeSheet(badge: badge) { jump = badge }.recipeZoomPage("pin-" + badge.id)
            }
            .fullScreenCover(item: $nested) { badge in
                PinGallery(page: .book(badge.book), initial: badge)
            }
            .fullScreenCover(isPresented: $paperBook) {
                Group {
                    if book == .album { AlbumView() } else { PassportView() }
                }.environment(\.colorScheme, .dark)
            }
        }
        .recipeZoomSpace()
        .onChange(of: kid.locked) { if kid.locked { dismiss() } }
        .onChange(of: kid.active) { if kid.active && book != .album { dismiss() } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button("Închide", systemImage: "chevron.left") { dismiss() }
                    .frame(minWidth: 44, minHeight: 44)
                Spacer()
                if book != nil {
                    Button("Răsfoiește cartea", systemImage: "book") { paperBook = true }
                        .frame(width: 44, height: 44)
                    Button(searching ? "Închide căutarea" : "Caută insigne",
                           systemImage: searching ? "xmark" : "magnifyingglass") {
                        searching.toggle()
                        query = ""
                    }.frame(width: 44, height: 44)
                }
            }
            .labelStyle(.iconOnly).font(.title3.bold())
            .accessibilityHidden(scrolled)
            Text(page.title).font(.ktTitle).accessibilityAddTraits(.isHeader)
            if let book {
                Text("\(badges.count(book.items)) din \(book.items.count) obținute").font(.subheadline.bold())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.bottom, 44)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .bottomLeading)
        .background {
            if let book { PinCover(book: book).overlay { LeadShade() }.leadBackdrop() }
            else { palette.photoInk.leadBackdrop() }
        }
    }

    @ViewBuilder private var groups: some View {
        let list = items
        if list.isEmpty {
            Text("Nicio insignă aici deocamdată.").foregroundStyle(palette.muted)
        } else if let book {
            ForEach(book.groups, id: \.self) { group in
                let visible = list.filter { $0.group == group }
                if !visible.isEmpty {
                    FamilyHeading(title: group, palette: palette) {
                        Text(filter == 0 && !searching ? "\(badges.count(visible)) / \(visible.count)" : "\(visible.count)")
                            .monospacedDigit()
                    }
                    PinGrid(items: visible, highlighted: highlighted) { open = $0 }
                }
            }
        } else {
            PinGrid(items: list) { open = $0 }
        }
    }
}

/// Profil: one row for the medals, both books' counts and the newest three; opens "Insigne".
struct InsigneRow: View {
    @Environment(\.profileNight) private var night
    @Environment(BadgeStore.self) private var badges
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let palette: FamilyPalette = night ? .stories : .kitchen
        let latest = badges.latest(BadgeCatalog.all, 3)
        let waiting = BadgeCatalog.stickers.contains(where: badges.waiting)
        HStack(spacing: 16) {
            Image(systemName: "star")
                .foregroundStyle(palette.accent)
                .frame(width: 44, height: 44)
                .background(palette.accent.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Insigne").font(.headline).foregroundStyle(palette.ink)
                    if waiting {
                        Circle().fill(Theme.danger).frame(width: 7, height: 7)
                    }
                }
                Text("Album și pașaport culinar").font(.subheadline).foregroundStyle(palette.muted)
                DetailLine(text: countLine).font(.ktFootnote).foregroundStyle(palette.muted).monospacedDigit()
            }
            Spacer(minLength: 4)
            // With the largest text the words need the whole row: the stamps step aside.
            if !typeSize.isAccessibilitySize {
                HStack(spacing: -8) {
                    ForEach(latest) { b in
                        EnamelPin(key: b.id)
                            .frame(width: 34, height: 34)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Self.hint(waiting))
    }

    private var countLine: String {
        let stamps = badges.count(BadgeCatalog.stamps)
        let stickers = badges.count(BadgeCatalog.stickers)
        return "\(stamps) din \(BadgeCatalog.stamps.count) la rețete · \(stickers) din \(BadgeCatalog.stickers.count) la povești"
    }

    static func hint(_ waiting: Bool) -> String {
        waiting ? "Ai o insignă nouă" : ""
    }
}
