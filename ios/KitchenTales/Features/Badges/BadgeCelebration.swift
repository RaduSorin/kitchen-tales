import SwiftUI

/// The queue belongs to the store. A replay never consumes another pending award.
struct BadgeCelebration: View {
    @Environment(BadgeStore.self) private var badges
    @Environment(KidMode.self) private var kid
    @State private var collection: Badge?
    @State private var demoClosed = false

    private var shown: Badge? {
        guard !kid.locked, collection == nil else { return nil }
        if LaunchOptions.demoAccount != nil {
            guard !demoClosed else { return nil }
            switch LaunchOptions.screen {
            case "badge-stamp" where !kid.active: return BadgeCatalog.byId["c10"]
            case "badge-sticker": return BadgeCatalog.byId["k-cloud"]
            default: return nil
            }
        }
        return Self.next(in: badges.pending, child: kid.active)
    }

    static func next(in queue: [Badge], child: Bool) -> Badge? {
        queue.first { !child || $0.kind == .sticker }
    }

    var body: some View {
        ZStack {
            if let badge = shown {
                PinMoment(badge: badge, replay: false) { visit in
                    if visit { collection = badge }
                    if LaunchOptions.demoAccount != nil { demoClosed = true }
                    else { badges.markSeen(badge.id) }
                }
                .id(badge.id)
                .accessibilityAddTraits(.isModal)
            }
        }
        .fullScreenCover(item: $collection) { badge in
            PinGallery(page: .book(badge.book), initial: badge)
        }
        .onChange(of: kid.locked) { if kid.locked { collection = nil } }
    }
}

struct PinMoment: View {
    let badge: Badge
    let replay: Bool
    let finish: (Bool) -> Void
    @Environment(BadgeStore.self) private var badges
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        Spacer()
                        Button { finish(false) } label: {
                            Image(systemName: "xmark").font(.headline)
                                .frame(width: 44, height: 44).background(.white.opacity(0.18), in: Circle())
                        }
                        .accessibilityLabel("Închide")
                    }
                    Spacer(minLength: 4)
                    Label(replay ? "Insignă obținută" : "Insignă nouă", systemImage: "sparkles")
                        .textCase(.uppercase).tracking(1.4).font(.footnote.bold())
                        .foregroundStyle(FamilyPalette.coverGold)
                    PinDisplay(key: badge.id, award: true)
                        .scaleEffect(reduceMotion || landed ? 1 : 0.65)
                        .rotationEffect(.degrees(reduceMotion || landed ? 0 : -14))
                        .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.32), value: landed)
                    Text(badge.name).font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                    Text(badge.how).font(.ktBody).fixedSize(horizontal: false, vertical: true)
                    if let day = badges.earnedDate(badge) {
                        PinDate(date: day).foregroundStyle(FamilyPalette.coverGold)
                    }
                    Spacer(minLength: 22)
                    Button { finish(true) } label: {
                        Text(badge.book.action).font(.headline)
                            .foregroundStyle(FamilyPalette.stories.photoInk)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(FamilyPalette.coverGold, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                    }
                    Button("Gata") { finish(false) }.font(.headline).frame(minWidth: 60, minHeight: 44)
                }
                .padding(16)
                .frame(maxWidth: 510, minHeight: bounds.size.height)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            }
        }
        .background {
            PinCover(book: badge.book)
                .overlay(LinearGradient(colors: [.black.opacity(0.46), badge.book.palette.photoInk.opacity(0.94)],
                                        startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .buttonStyle(PressableStyle())
        .accessibilityAction(.escape) { finish(false) }
        .onAppear {
            if !landed && !replay { Haptics.success() }
            landed = true
        }
    }
}

struct AlbumButton: View {
    @Environment(BadgeStore.self) private var badges
    @Environment(KidMode.self) private var kid
    @State private var open = false

    var body: some View {
        let latest = badges.latest(BadgeCatalog.stickers, 1).first
        let waiting = BadgeCatalog.stickers.contains(where: badges.waiting)
        Button { open = true } label: {
            EnamelPin(key: latest?.id ?? "k-star", medallion: true)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if waiting { Circle().fill(Theme.danger).frame(width: 10, height: 10) }
                }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Insigne")
        .accessibilityValue(waiting ? "Insignă nouă" : "")
        .fullScreenCover(isPresented: $open) {
            if kid.active {
                PinGallery(page: .book(.album))
            } else {
                NavigationStack { InsigneView(standalone: true) }
                    .environment(\.profileNight, true)
            }
        }
        .onChange(of: kid.locked) { if kid.locked { open = false } }
    }
}
