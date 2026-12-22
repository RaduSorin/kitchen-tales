import SwiftUI

/// Bibliotecă ("Revista"): the large title with + (new folder) and the view menu in the bar, a row
/// of filters (Foldere, Toate, Favorite, În curs, Descărcate), then the folders as covers or rows,
/// or the filtered stories. How they look (Pătrate, Listă, Raft, Cover Flow) is the same choice as
/// inside a folder. Searching is the Caută tab's job.
struct LibraryView: View {
    enum Filter: String, CaseIterable { case collections = "Foldere", all = "Toate", favorites = "Favorite", started = "În curs", offline = "Descărcate" }

    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var filter: Filter
    @State private var creating = LaunchOptions.screen == "folder-new"
    @State private var path = NavigationPath()
    @AppStorage("folder-look") private var look: FolderView.Look = .squares

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if store.showingCopy {
                        Label("Fără internet: se vede copia de pe telefon.", systemImage: "icloud.slash")
                            .font(.ktFootnote).foregroundStyle(Theme.muted)
                            .padding(.horizontal, 20)
                    }

                    if store.stories.isEmpty && store.folderRows.isEmpty {
                        EmptyStateView(symbol: "books.vertical", title: store.phase == .loading ? "Se încarcă…" : "Biblioteca e goală",
                                       message: "Cu + de pe prima pagină poți crea o poveste, o citești tu sau încarci un fișier audio.")
                            .padding(.top, 60)
                    } else if filter == .collections {
                        folderList
                    } else {
                        filtered
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .ktNightBackground()
            .refreshable { await store.refresh() }
            .navigationTitle("Bibliotecă")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Vizualizare", selection: $look) {
                            ForEach(FolderView.Look.allCases, id: \.self) { l in Label(l.rawValue, systemImage: l.symbol).tag(l) }
                        }
                    } label: { Image(systemName: look.symbol) }
                    .accessibilityLabel("Vizualizare: \(look.rawValue)")
                }
                if !kid.active {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { creating = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Folder nou")
                    }
                }
            }
            .navigationDestination(for: StoryFolder.self) { FolderView(folderName: $0.name) }
            .storyDetailDestination()
            .sheet(isPresented: $creating) { FolderSheet(folder: nil) }
        }
        .onAppear {
            // Screenshots: `-screen folder` opens the first folder.
            if ["folder", "folder-menu", "folder-edit", "folder-delete", "folder-share", "folder-shelf", "folder-list", "folder-flow"].contains(LaunchOptions.screen ?? ""), path.isEmpty, let first = store.folders.first(where: { $0.items.count > 1 }) ?? store.folders.first(where: { !$0.items.isEmpty }) {
                path.append(first)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases, id: \.self) { item in
                    FilterChip(title: item.rawValue, on: item == filter) {
                        withAnimation(.snappy) { filter = item }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.top, 4)
    }

    // MARK: Lists

    @ViewBuilder private var folderList: some View {
        if look == .squares {
            LazyVGrid(columns: StoryGrid.columns(typeSize), alignment: .leading, spacing: 22) {
                ForEach(store.folders) { folder in
                    link(folder) { FolderTile(folder: folder) }.buttonStyle(PressableStyle())
                }
            }
            .padding(.horizontal, 20)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(store.folders) { folder in
                    link(folder) { FolderRow(folder: folder, inset: 0) }.buttonStyle(.plain)
                    PageRule()
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func link<Face: View>(_ folder: StoryFolder, @ViewBuilder face: () -> Face) -> some View {
        NavigationLink(value: folder) { face() }
            .contextMenu { FolderActions(folder: folder) }
    }

    /// Toate, Favorite, În curs or Descărcate.
    @ViewBuilder private var filtered: some View {
        let list = Self.stories(filter, store.stories, saved: store.offline.saved)
        if list.isEmpty {
            Text(Self.emptyNote(filter))
                .font(.ktCallout).foregroundStyle(Theme.muted)
                .padding(.horizontal, 20).padding(.top, 24)
        } else {
            StoryCollection(stories: list, look: look, name: filter.rawValue, zoom: "library")
        }
    }

    static func stories(_ filter: Filter, _ all: [Story], saved: Set<String>) -> [Story] {
        switch filter {
        case .collections, .all: all
        case .favorites: all.filter(\.favorite)
        case .started: StoryProgress.started(all)
        case .offline: all.filter { saved.contains($0.id) }
        }
    }

    static func emptyNote(_ filter: Filter) -> String {
        switch filter {
        case .favorites: "Nicio poveste favorită. Apasă inima de pe o poveste și o găsești aici."
        case .started: "Nicio poveste începută. Cele oprite la jumătate apar aici."
        case .offline: "Nicio poveste descărcată. Din ⋯ sau ținând apăsat pe o poveste, alege „Descarcă”."
        case .collections, .all: "Biblioteca e goală."
        }
    }

}

/// A filter as a capsule: ink when chosen, outlined otherwise.
private struct FilterChip: View {
    let title: String
    let on: Bool
    let choose: () -> Void

    var body: some View {
        Button { Haptics.select(); choose() } label: {
            Text(title)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(on ? Theme.onAccent : Theme.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(Capsule().fill(on ? Theme.action : Theme.surface))
                .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.border))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A folder as a square of its first four covers (or one), with the name and what is in it.
private struct FolderTile: View {
    let folder: StoryFolder

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { covers }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
            Text(FolderRow.title(folder))
                .font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
                .lineLimit(2).multilineTextAlignment(.leading)
                .padding(.top, 8)
            Text(folder.subtitle + FolderRow.tags(folder))
                .font(.ktFootnote).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var covers: some View {
        let list = Self.covers(folder.items)
        if list.count == 4 {
            VStack(spacing: 2) {
                pair(list[0], list[1])
                pair(list[2], list[3])
            }
        } else if let only = list.first {
            StoryCover(story: only, cornerRadius: 0)
        } else {
            Theme.surface2.overlay { Text(folder.icon ?? "📁").font(.system(size: 44)) }
        }
    }

    private func pair(_ a: Story, _ b: Story) -> some View {
        HStack(spacing: 2) {
            StoryCover(story: a, cornerRadius: 0)
            StoryCover(story: b, cornerRadius: 0)
        }
    }

    /// Four covers when the folder has as many stories, the ones with a picture first; else one.
    static func covers(_ items: [Story]) -> [Story] {
        let sorted = items.filter { $0.coverKey != nil } + items.filter { $0.coverKey == nil }
        return Array(sorted.prefix(sorted.count >= 4 ? 4 : 1))
    }
}

/// Stories in the chosen look: the same in Bibliotecă's filters and in a folder.
private struct StoryCollection: View {
    let stories: [Story]
    let look: FolderView.Look
    /// The shelf remembers the chosen book under this name.
    let name: String
    /// The story's page grows from the squares (only on a stack's first page).
    var zoom: String?
    @Environment(KidMode.self) private var kid

    var body: some View {
        switch look {
        case .squares:
            StoryGrid(stories: stories, zoom: zoom)
        case .list:
            LazyVStack(spacing: 0) {
                ForEach(stories) { story in
                    StoryRow(story: story, queue: stories, showsDownload: !kid.active)
                    PageRule()
                }
            }
            .padding(.horizontal, 20)
        case .shelf:
            BookShelfView(stories: stories, folderName: name)
        case .coverFlow:
            CoverFlow(stories: stories)
        }
    }
}

/// Squares, two on a row: a tap opens the story's page, the small button in the corner plays it.
struct StoryGrid: View {
    let stories: [Story]
    var zoom: String?
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid
    @Environment(\.dynamicTypeSize) private var typeSize

    /// One column with the largest text, so the titles are read whole.
    static func columns(_ size: DynamicTypeSize) -> [GridItem] {
        let minimum: CGFloat = size.isAccessibilitySize ? 280 : 150
        return [GridItem(.adaptive(minimum: minimum), spacing: 16, alignment: .top)]
    }

    var body: some View {
        LazyVGrid(columns: Self.columns(typeSize), alignment: .leading, spacing: 22) {
            ForEach(stories) { story in tile(story) }
        }
        .padding(.horizontal, 20)
    }

    private func tile(_ story: Story) -> some View {
        StoryOpenLink(story: story, queue: stories, zoom: zoom.map { $0 + "-" + story.id }) {
            SquareTile(story: story)
        }
        .buttonStyle(PressableStyle())
        .storyContextMenu(story)
        .overlay(alignment: .top) {
            // In kid mode the whole cover already plays.
            if !kid.active {
                Color.clear.aspectRatio(1, contentMode: .fit)
                    .allowsHitTesting(false)
                    .overlay(alignment: .bottomTrailing) { CoverPlayButton(story: story) { start(story) } }
            }
        }
    }

    private func start(_ story: Story) {
        if player.current?.id == story.id { player.togglePlay(); return }
        Task { await player.play(story, queue: stories, store: store) }
    }
}

/// Long-press menu on a folder: play all, shuffle.
private struct FolderActions: View {
    let folder: StoryFolder
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        if let first = folder.items.first {
            Button { Task { await player.play(first, queue: folder.items, store: store) } } label: {
                Label("Ascultă tot", systemImage: "play.fill")
            }
            Button {
                let mixed = folder.items.shuffled()
                Task { await player.play(mixed[0], queue: mixed, store: store) }
            } label: { Label("Amestecă", systemImage: "shuffle") }
            let missing = folder.items.filter { !store.offline.saved.contains($0.id) }
            if !missing.isEmpty {
                Button { Task { await store.offline.download(missing, links: store.links) } } label: {
                    Label("Descarcă", systemImage: "arrow.down.circle")
                }
            } else {
                Button(role: .destructive) { store.offline.remove(folder.items.map(\.id)) } label: {
                    Label("Șterge de pe telefon", systemImage: "trash")
                }
            }
        }
    }
}

/// One story in a list: cover, title, folder and length, the heart; tap to listen.
struct StoryRow: View {
    let story: Story
    let queue: [Story]
    /// The web's Listă: a download button on each row.
    var showsDownload = false
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        HStack(spacing: 14) {
            StoryOpenLink(story: story, queue: queue) {
                HStack(spacing: 14) {
                    StoryCover(story: story, cornerRadius: 8)
                        .frame(width: 60, height: 60)
                        .overlay(alignment: .topLeading) { QueuePlaceBadge(id: story.id).offset(x: -4, y: -4) }
                        .overlay(alignment: .bottomTrailing) {
                            if player.current?.id == story.id {
                                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                                    .font(.caption2.bold()).foregroundStyle(Theme.Night.ink)
                                    .padding(4).background(Circle().fill(Theme.Night.moon)).padding(3)
                            }
                        }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(story.title).font(.ktBodyEmphasis).foregroundStyle(Theme.text).lineLimit(2)
                        HStack(spacing: 5) {
                            OfflineBadge(id: story.id)
                            Text(story.detailLine)
                                .font(.ktFootnote).foregroundStyle(Theme.Night.muted).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showsDownload { DownloadButton(story: story) }
            FavoriteButton(story: story)
        }
        .padding(.vertical, 8)
        .storyContextMenu(story)
    }
}

/// A folder's stories, shown as Pătrate, Listă, Raft or Cover Flow, with the folder's ⋯ menu.
struct FolderView: View {
    enum Look: String, CaseIterable {
        case squares = "Pătrate", list = "Listă", shelf = "Raft", coverFlow = "Cover Flow"
        var symbol: String {
            switch self {
            case .squares: "square.grid.2x2"
            case .list: "list.bullet"
            case .shelf: "books.vertical"
            case .coverFlow: "rectangle.stack"
            }
        }
    }

    let folderName: String
    @State private var name: String
    @State private var adding: AddMode?
    @State private var editing = LaunchOptions.screen == "folder-edit" || LaunchOptions.screen == "folder-delete"
    @State private var askShare = LaunchOptions.screen == "folder-share"
    @AppStorage("folder-look") private var look: Look = .squares
    @State private var search = ""
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KitchenModel.self) private var kitchen
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    init(folderName: String) {
        self.folderName = folderName
        _name = State(initialValue: folderName)
    }

    var body: some View {
        let folder = store.folders.first { $0.name == name }
        let all = folder?.items ?? []
        let q = search.trimmingCharacters(in: .whitespaces)
        let items = q.isEmpty ? all : all.filter { StoryStore.fold($0.title).contains(StoryStore.fold(q)) }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                subtitle(folder, all)
                if all.isEmpty {
                    Text("Niciun fișier încă.")
                        .font(.ktFootnote).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 20)
                } else if items.isEmpty {
                    Text("Nimic găsit pentru „\(q)”.")
                        .font(.ktCallout).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 20)
                } else {
                    playButtons(items)
                    StoryCollection(stories: items, look: look, name: name)
                }
            }
            // Room to scroll the last shelf above the floating tab bar.
            .padding(.bottom, 24)
            .animation(.snappy, value: look)
        }
        .scrollIndicators(.hidden)
        .ktNightBackground()
        .navigationTitle(Self.title(folder?.icon, name))
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $search, prompt: Self.searchPrompt(name))
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let folder, folder.mine, !folder.builtin, !kid.active {
                    Menu {
                        ForEach(AddMode.allCases) { mode in
                            Button { adding = mode } label: { Label(mode.title, systemImage: mode.symbol) }
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Adaugă o poveste în folder")
                }
                moreMenu(folder, all)
            }
        }
        .fullScreenCover(item: $adding) { mode in
            AddFlow(mode: mode, folder: name)
        }
        .sheet(isPresented: $editing) {
            if let folder {
                FolderSheet(folder: folder, onDeleted: { dismiss() }, onRenamed: { name = $0 })
            }
        }
        .confirmationDialog("Cine vede folderul?", isPresented: $askShare, titleVisibility: .visible) {
            if let folder { shareButtons(folder) }
        } message: {
            if let folder { Text(Self.shareText(folder)) }
        }
    }

    static func title(_ icon: String?, _ name: String) -> String {
        [icon, name].compactMap { $0 }.joined(separator: " ")
    }

    static func searchPrompt(_ name: String) -> String { "Caută în \(name)" }

    static func countLine(_ n: Int) -> String { n == 1 ? "1 poveste" : "\(n) povești" }

    /// Under the large title: "4 povești · 32 min" and a "Partajat" chip.
    private func subtitle(_ folder: StoryFolder?, _ items: [Story]) -> some View {
        HStack(spacing: 8) {
            Text(folder?.subtitle ?? Self.countLine(items.count))
                .font(.system(.subheadline))
                .foregroundStyle(Theme.muted)
            if let folder, folder.mine, folder.shared, !folder.builtin {
                Label("Partajat", systemImage: "person.2")
                    .font(.system(.caption, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.accentSoft))
            }
        }
        .padding(.horizontal, 20)
    }

    /// The whole folder in order, or mixed.
    private func playButtons(_ items: [Story]) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button { play(items) } label: { Label("Ascultă tot", systemImage: "play.fill").lineLimit(1) }
                .buttonStyle(.ktPrimaryWide)
            Button { play(items.shuffled()) } label: { Label("Amestecă", systemImage: "shuffle").lineLimit(1) }
                .buttonStyle(.ktSecondaryWide)
        }
        .padding(.horizontal, 20)
    }

    private func moreMenu(_ folder: StoryFolder?, _ items: [Story]) -> some View {
        let missing = items.filter { !store.offline.saved.contains($0.id) }
        return Menu {
            Section("Vizualizare") {
                ControlGroup {
                    ForEach(Look.allCases, id: \.self) { l in
                        Button { Haptics.select(); look = l } label: {
                            Label(l.rawValue, systemImage: l == look ? "checkmark.circle.fill" : l.symbol)
                        }
                    }
                }
            }
            if let folder, !kid.active {
                Section {
                    if folder.mine && !folder.builtin {
                        Button { askShare = true } label: { Label("Partajează folderul", systemImage: folder.shared ? "person.2.fill" : "person.2") }
                    }
                    if !items.isEmpty {
                        if missing.isEmpty {
                            Button { store.offline.remove(items.map(\.id)) } label: { Label("Șterge de pe telefon", systemImage: "iphone.slash") }
                        } else {
                            Button { Task { await store.offline.download(missing, links: store.links) } } label: {
                                Label("Descarcă toate (\(missing.count))", systemImage: "arrow.down.circle")
                            }
                        }
                    }
                    if folder.mine && !folder.builtin {
                        Button { editing = true } label: { Label("Redenumește", systemImage: "pencil") }
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("Mai multe")
    }

    @ViewBuilder private func shareButtons(_ folder: StoryFolder) -> some View {
        let total = folder.items.filter(\.mine).count
        let privateCount = total - folder.sharedCount
        if !folder.shared {
            Button("Partajează cu toate conturile" + (privateCount > 0 && folder.sharedCount > 0 ? " (încă \(Self.many(privateCount)))" : "")) {
                share(folder, true)
            }
        }
        if folder.sharedCount > 0 || (total == 0 && folder.rowShared) {
            Button("Doar în spațiul nostru") { share(folder, false) }
        }
        Button("Renunță", role: .cancel) {}
    }

    static func many(_ n: Int) -> String { n == 1 ? "o poveste" : "\(n) povești" }

    /// What the web's "Cine vede folderul?" says about the folder now.
    static func shareText(_ folder: StoryFolder) -> String {
        let total = folder.items.filter(\.mine).count
        let privateCount = total - folder.sharedCount
        let state: String
        if total == 0 {
            state = folder.rowShared ? "Folderul e partajat cu toate conturile." : "Folderul e doar în spațiul nostru."
        } else if folder.shared {
            state = "Toate cele \(many(total)) sunt partajate cu toate conturile."
        } else if folder.sharedCount > 0 {
            state = "\(folder.sharedCount) din \(total) povești sunt partajate cu toate conturile, \(privateCount == 1 ? "una e" : "\(privateCount) sunt") doar în spațiul nostru."
        } else {
            state = total == 1 ? "Povestea e doar în spațiul nostru." : "Toate cele \(total) povești sunt doar în spațiul nostru."
        }
        return state + "\n\nPartajarea se aplică folderului și fiecărei povești din el. Poveștile adăugate apoi în folder îi iau partajarea."
    }

    private func share(_ folder: StoryFolder, _ on: Bool) {
        Task {
            do {
                try await store.setFolderShared(folder, on, spaceName: mySpaceName(profile, auth))
                Haptics.success()
                kitchen.say(on ? "Folderul e partajat cu toate conturile" : "Folderul e acum doar în spațiul nostru")
            } catch {
                kitchen.say("Nu am putut schimba partajarea. Verifică internetul.")
            }
        }
    }

    private func play(_ queue: [Story]) {
        guard let first = queue.first else { return }
        Task { await player.play(first, queue: queue, store: store) }
        player.showsPlayer = true
    }
}

/// A story as a square cover with its title and length (or what is left) under it: its place in
/// the queue in one corner, a heart for a favourite in the other.
private struct SquareTile: View {
    let story: Story
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            StoryCover(story: story, cornerRadius: 8)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .topLeading) { QueuePlaceBadge(id: story.id).padding(8) }
                .overlay(alignment: .topTrailing) {
                    if story.favorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.Art.text)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(.black.opacity(0.45)))
                            .padding(7)
                            .accessibilityLabel("Favorită")
                    }
                }
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
            if let p = StoryProgress.of(story) {
                StoryProgressLine(value: p).padding(.top, 7)
            }
            Text(story.title)
                .font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
                .lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                .multilineTextAlignment(.leading)
                .padding(.top, 8)
            if let time = StoryProgress.left(story) ?? story.minutesLabel {
                Text(time).font(.system(.footnote)).foregroundStyle(Theme.muted)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Listă: save the story on the phone, or take it off (a spinner while it downloads).
private struct DownloadButton: View {
    let story: Story
    @Environment(StoryStore.self) private var store

    var body: some View {
        let saved = store.offline.saved.contains(story.id)
        Button {
            if saved { store.offline.remove([story.id]) } else { Task { await store.offline.download(story, links: store.links) } }
        } label: {
            Group {
                if store.offline.downloading.contains(story.id) {
                    ProgressView().controlSize(.small).tint(Theme.Night.moon)
                } else {
                    Image(systemName: saved ? "checkmark.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(saved ? Theme.Night.moon : Theme.text.opacity(0.8))
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(saved ? "Șterge de pe telefon" : "Descarcă")
    }
}

/// Covers in a row that turn as they move away from the middle, like Cover Flow on the iPod (flat
/// with Reduce Motion). A tap opens the story's page; the button under the title plays it.
struct CoverFlow: View {
    let stories: [Story]
    @State private var centered: String?
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true
    private let side: CGFloat = 220

    var body: some View {
        VStack(spacing: 18) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: -40) {
                    ForEach(stories) { story in
                        CoverFlowItem(story: story, queue: stories, side: side).id(story.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $centered)
            .onChange(of: centered) { old, _ in if old != nil, shelfClick { Haptics.select() } }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .scrollIndicators(.hidden)
            .frame(height: side + 30)
            caption
        }
        .padding(.top, 20)
    }

    @ViewBuilder private var caption: some View {
        let id = centered ?? stories.first?.id
        if let story = stories.first(where: { $0.id == id }) {
            CoverCaption(story: story, queue: stories)
                .padding(.horizontal, 24)
                .animation(.snappy, value: centered)
        }
    }
}

private struct CoverFlowItem: View {
    let story: Story
    let queue: [Story]
    let side: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let flat = reduceMotion
        StoryOpenLink(story: story, queue: queue) {
            StoryCover(story: story, cornerRadius: 8)
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(story.title)
        .storyContextMenu(story)
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content.coverFlowTurn(phase.value, flat: flat)
        }
    }
}

private extension VisualEffect {
    /// -1 (left) ... 0 (middle) ... 1 (right): turned, smaller and dimmer away from the middle.
    func coverFlowTurn(_ value: Double, flat: Bool) -> some VisualEffect {
        let distance: Double = abs(value)
        let angle: Angle = .degrees(flat ? 0 : value * -55)
        return self
            .rotation3DEffect(angle, axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(1 - distance * 0.18)
            .opacity(1 - distance * 0.25)
    }
}

private struct CoverCaption: View {
    let story: Story
    let queue: [Story]
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        let playing = player.current?.id == story.id && player.isPlaying
        let word = StoryPlayWord.of(story, playing: playing)
        VStack(spacing: 4) {
            Text(story.title)
                .font(.ktStoryTitle)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(story.detailLine)
                .font(.ktFootnote)
                .foregroundStyle(Theme.muted)
            Button(action: play) { Label(word, systemImage: playing ? "pause.fill" : "play.fill") }
                .buttonStyle(.ktPrimary)
                .accessibilityLabel("\(word) „\(story.title)”")
                .padding(.top, 10)
        }
    }

    private func play() {
        if player.current?.id == story.id { player.togglePlay(); return }
        Task { await player.play(story, queue: queue, store: store) }
    }
}

/// Kid mode's Favorite: every story with a heart, as a grid of covers.
struct FavoritesView: View {
    @Environment(StoryStore.self) private var store
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        NavigationStack {
            ScrollView {
                let favorites = store.favorites
                let child = profile.settings.childName
                Text(Self.subtitle(child))
                    .font(.system(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
                if favorites.isEmpty {
                    EmptyStateView(symbol: "heart", title: "Nicio poveste favorită",
                                   message: "Apasă inima de pe o poveste și o găsești aici.")
                        .padding(.top, 60)
                } else {
                    StoryGrid(stories: favorites, zoom: "favorite").padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
            .ktNightBackground()
            .refreshable { await store.refresh() }
            .navigationTitle("Favorite")
            .navigationBarTitleDisplayMode(.large)
            .storyDetailDestination()
        }
    }

    static func subtitle(_ child: String) -> String {
        child.isEmpty ? "Poveștile preferate" : "Poveștile preferate ale lui \(child)"
    }
}

/// A small arrow next to a story saved on the phone (a spinner while it downloads).
struct OfflineBadge: View {
    let id: String
    @Environment(StoryStore.self) private var store

    var body: some View {
        if store.offline.downloading.contains(id) {
            ProgressView().controlSize(.mini).tint(Theme.Night.moon)
        } else if store.offline.saved.contains(id) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.caption)
                .foregroundStyle(Theme.Night.moon)
                .accessibilityLabel("Salvată pe telefon")
        }
    }
}

