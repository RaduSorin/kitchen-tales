import SwiftUI

struct LibraryView: View {
    enum Filter: String, CaseIterable {
        case all = "Toate", collections = "Dosare", started = "În curs", offline = "Pe telefon"
    }
    enum Order: String, CaseIterable {
        case library = "Ordinea bibliotecii", title = "Titlu", shortest = "Cele mai scurte"
    }

    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @State private var query = ""
    @State private var filter: Filter = LaunchOptions.screen == "folder-new" ? .collections : .all
    @State private var order = Order.library
    @State private var creating = LaunchOptions.screen == "folder-new"
    @Binding var path: NavigationPath
    @State private var didOpenDemoFolder = false
    @AppStorage("folder-look") private var look: FolderView.Look = .squares
    @Environment(\.dynamicTypeSize) private var size

    private var searching: Bool { !StoryStore.fold(query).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                filters
                let inFolders = filter == .collections
                let state = inFolders ? store.folderState : store.storyState
                FamilyLoadNotice(state: state, subject: inFolders ? "dosarele" : "poveștile", palette: .stories) {
                    await store.refresh()
                }
                .padding(.horizontal, FamilyLayout.gutter)
                if !state.canDisplay {
                    EmptyView()
                } else if inFolders {
                    folderList
                } else if store.stories.isEmpty {
                    EmptyStateView(symbol: "books.vertical", title: "Biblioteca e goală",
                                   message: kid.active ? "Nu sunt povești disponibile acum." : "Adaugă o poveste cu butonul + din Povești.",
                                   palette: .stories)
                } else {
                    filtered
                }
            }
            .padding(.bottom, FamilyLayout.section)
        }
        .scrollDismissesKeyboard(.immediately)
        .storyPaper()
        .refreshable { await store.refresh() }
        .navigationTitle("Bibliotecă")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: filter == .collections ? "Caută un dosar" : Self.prompt(store.stories.count))
        .autocorrectionDisabled()
        .toolbar {
            if filter != .collections {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Vizualizare", selection: $look) {
                            ForEach(FolderView.Look.allCases, id: \.self) { l in Label(l.rawValue, systemImage: l.symbol).tag(l) }
                        }
                    } label: { Image(systemName: look.symbol) }
                    .accessibilityLabel("Vizualizare, \(look.rawValue)")
                }
            }
            if !kid.active {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: createFolder) { Image(systemName: "folder.badge.plus") }
                        .accessibilityLabel("Dosar nou")
                }
            }
        }
        .sheet(isPresented: $creating) { if !kid.active { FolderSheet(folder: nil) } }
        .onAppear {
            // Screenshots: `-screen folder` opens the first folder.
            if ["folder", "folder-menu", "folder-edit", "folder-delete", "folder-share", "folder-shelf", "folder-list", "folder-flow"].contains(LaunchOptions.screen ?? ""), !didOpenDemoFolder, let first = store.folders.first(where: { $0.items.count > 1 }) ?? store.folders.first(where: { !$0.items.isEmpty }) {
                didOpenDemoFolder = true
                path.append(first)
            }
        }
    }

    private func createFolder() {
        query = ""
        filter = .collections
        creating = true
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases, id: \.self) { f in
                    FamilyFilter(palette: .stories, title: f.rawValue, selected: filter == f) {
                        filter = f
                    }
                }
            }
            .padding(.horizontal, FamilyLayout.gutter)
        }
        .scrollIndicators(.hidden)
    }

    static func prompt(_ n: Int) -> String {
        n == 1 ? "Caută într-o poveste" : "Caută în \(n) povești"
    }

    private var folderList: some View {
        let q = StoryStore.fold(query)
        let folders = store.folders.filter { q.isEmpty || StoryStore.fold($0.name).contains(q) }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Dosare").font(.ktTitle2).accessibilityAddTraits(.isHeader)
            if folders.isEmpty {
                if searching { noMatches }
                else { Text("Niciun dosar încă.").font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted) }
            }
            VStack(spacing: 0) {
                ForEach(folders) { folder in
                    if folder.id != folders.first?.id { NotebookDivider(inset: 72, palette: .stories) }
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("library.folder." + folder.name)
                        .contextMenu { FolderActions(folder: folder) }
                }
            }
            .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            if !kid.active {
                Button(action: createFolder) {
                    Label("Dosar nou", systemImage: "folder.badge.plus")
                        .font(.headline).frame(minHeight: 52)
                }
            }
        }
        .foregroundStyle(FamilyPalette.stories.ink)
        .padding(.horizontal, FamilyLayout.gutter)
    }

    private var noMatches: some View {
        Text("Niciun rezultat pentru „\(query.trimmingCharacters(in: .whitespacesAndNewlines))”.")
            .font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted).padding(.vertical, 16)
    }

    @ViewBuilder private var filtered: some View {
        let matches = Self.stories(filter, store.search(query), saved: store.offline.saved)
        let list = Self.sorted(matches, by: order)
        FamilyLayout.row(size) {
            Text(searching ? "Rezultate" : filter == .all ? "Pe raft" : filter.rawValue)
                .font(.ktTitle2).foregroundStyle(FamilyPalette.stories.ink)
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            if list.count > 1 {
                Menu {
                    Picker("Sortează", selection: $order) {
                        ForEach(Order.allCases, id: \.self) { sort in Text(sort.rawValue).tag(sort) }
                    }
                } label: {
                    HStack { Text("Sortează"); Image(systemName: "chevron.down").font(.footnote) }
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
                .accessibilityLabel("Sortează")
                .accessibilityValue(order.rawValue)
            }
        }
        .padding(.horizontal, FamilyLayout.gutter)
        if list.isEmpty {
            if searching {
                noMatches.padding(.horizontal, FamilyLayout.gutter)
            } else {
                Text(kid.active && filter == .offline ? "Nu sunt povești pe telefon." : Self.emptyNote(filter))
                    .font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                    .padding(.horizontal, FamilyLayout.gutter)
            }
        } else {
            LibraryStories(items: list, look: look, shelfName: "library." + filter.rawValue)
        }
    }

    static func sorted(_ stories: [Story], by order: Order) -> [Story] {
        switch order {
        case .library: return stories
        case .title:
            return stories.sorted {
                $0.title.compare($1.title, options: [.caseInsensitive, .numeric], locale: Locale(identifier: "ro_RO")) == .orderedAscending
            }
        case .shortest:
            func length(_ story: Story) -> Double {
                guard let duration = story.durationSec, duration > 0 else { return .infinity }
                return duration
            }
            return stories.sorted { length($0) < length($1) }
        }
    }

    static func stories(_ filter: Filter, _ all: [Story], saved: Set<String>) -> [Story] {
        switch filter {
        case .collections, .all: all
        case .started: StoryProgress.started(all)
        case .offline: all.filter { saved.contains($0.id) }
        }
    }

    static func emptyNote(_ filter: Filter) -> String {
        switch filter {
        case .started: "Nicio poveste începută. Cele oprite la jumătate apar aici."
        case .offline: "Nicio poveste pe telefon. Din ⋯ sau ținând apăsat pe o poveste, alege „Descarcă”."
        case .collections, .all: "Biblioteca e goală."
        }
    }
}

/// Shared views for the full library, filtered results, favorites and folder contents.
private struct LibraryStories: View {
    let items: [Story]
    let look: FolderView.Look
    let shelfName: String
    @Environment(\.dynamicTypeSize) private var size
    @Environment(KidMode.self) private var kid

    var body: some View {
        switch look {
        case .squares:
            LazyVGrid(columns: FamilyLayout.columns(size), alignment: .leading, spacing: 24) {
                ForEach(items) { story in
                    StoryOpenLink(story: story, queue: items) { SquareTile(story: story) }
                        .buttonStyle(PressableStyle())
                        .storyContextMenu(story)
                }
            }
            .padding(.horizontal, FamilyLayout.gutter)
        case .list:
            LazyVStack(spacing: 0) {
                ForEach(items) { story in
                    StoryRow(story: story, queue: items, showsDownload: !kid.active)
                    Divider()
                }
            }
            .padding(.horizontal, FamilyLayout.gutter)
        case .shelf:
            BookShelfView(stories: items, folderName: shelfName)
        case .coverFlow:
            CoverFlow(stories: items)
        }
    }
}

/// Long-press menu on a folder: play all, shuffle.
private struct FolderActions: View {
    let folder: StoryFolder
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid

    var body: some View {
        if let first = folder.items.first {
            Button { Task { await player.play(first, queue: folder.items, store: store) } } label: {
                Label("Redă tot", systemImage: "play.fill")
            }
            Button {
                let mixed = folder.items.shuffled()
                Task { await player.play(mixed[0], queue: mixed, store: store) }
            } label: { Label("Amestecă", systemImage: "shuffle") }
            if !kid.active {
                let missing = folder.items.filter { !store.offline.saved.contains($0.id) }
                if !missing.isEmpty {
                    Button { Task { await store.offline.download(missing, links: store.links) } } label: {
                        Label("Descarcă", systemImage: "arrow.down.circle")
                    }
                } else {
                    Button(role: .destructive) { store.offline.remove(folder.items.map(\.id)) } label: {
                        Label("Șterge de pe dispozitiv", systemImage: "trash")
                    }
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
    @Environment(KidMode.self) private var kid
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        FamilyLayout.row(size) {
            StoryOpenLink(story: story, queue: queue) {
                HStack(spacing: 16) {
                    StoryCover(story: story, cornerRadius: 12)
                        .frame(width: 60, height: 60)
                        .overlay(alignment: .topLeading) { QueuePlaceBadge(id: story.id).offset(x: -4, y: -4) }
                        .overlay(alignment: .bottomTrailing) {
                            if player.current?.id == story.id {
                                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                                    .font(.footnote.bold()).foregroundStyle(FamilyPalette.stories.onAccent)
                                    .padding(4).background(Circle().fill(FamilyPalette.stories.accent)).padding(4)
                            }
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(story.title).font(.ktBodyEmphasis).foregroundStyle(FamilyPalette.stories.ink)
                        HStack(spacing: 4) {
                            OfflineBadge(id: story.id)
                            Text(story.detailLine)
                                .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !kid.active {
                HStack(spacing: 4) {
                    if showsDownload { DownloadButton(story: story) }
                    FavoriteButton(story: story)
                }
            }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss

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
                FamilyLoadNotice(state: store.folderState, subject: "dosarele", palette: .stories) { await store.refresh() }
                    .padding(.horizontal, FamilyLayout.gutter)
                subtitle(folder, all)
                if all.isEmpty && store.folderState != .ready {
                    EmptyView()
                } else if all.isEmpty {
                    Text("Niciun fișier încă.")
                        .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                        .padding(.horizontal, 16)
                } else if items.isEmpty {
                    Text("Nimic găsit pentru „\(q)”.")
                        .font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                        .padding(.horizontal, 16)
                } else {
                    playButtons(items)
                    LibraryStories(items: items, look: look, shelfName: name)
                }
            }
            // Room to scroll the last shelf above the floating tab bar.
            .padding(.bottom, 24)
            .animation(reduceMotion ? nil : .snappy, value: look)
        }
        .scrollIndicators(.hidden)
        .storyPaper()
        .navigationTitle(Self.title(folder?.icon, name))
        .navigationBarTitleDisplayMode(.inline)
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
                    .accessibilityLabel("Adaugă o poveste în dosar")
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
        .confirmationDialog("Cine vede dosarul?", isPresented: $askShare, titleVisibility: .visible) {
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

    /// Under the large title: "4 povești" in handwriting and a "Partajat" chip.
    private func subtitle(_ folder: StoryFolder?, _ items: [Story]) -> some View {
        HStack(spacing: 8) {
            Text(Self.countLine(items.count))
                .font(.ktCallout)
                .foregroundStyle(FamilyPalette.stories.muted)
            if let folder, folder.mine, folder.shared, !folder.builtin {
                Label("Partajat", systemImage: "person.2")
                    .font(.system(.footnote, weight: .bold))
                    .foregroundStyle(FamilyPalette.stories.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(FamilyPalette.stories.accent.opacity(0.15)))
            }
        }
        .padding(.horizontal, 16)
    }

    /// The whole folder in order, or mixed.
    private func playButtons(_ items: [Story]) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button { play(items) } label: { Label("Ascultă tot", systemImage: "play.fill") }
                .buttonStyle(StoryActionStyle())
            Button { play(items.shuffled()) } label: { Label("Amestecă", systemImage: "shuffle") }
                .buttonStyle(StoryActionStyle(primary: false))
        }
        .padding(.horizontal, 16)
    }

    private func play(_ items: [Story]) {
        guard let first = items.first else { return }
        Task { await player.play(first, queue: items, store: store) }
        player.showsPlayer = true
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
                        Button { askShare = true } label: { Label("Partajează dosarul", systemImage: folder.shared ? "person.2.fill" : "person.2") }
                    }
                    if !items.isEmpty {
                        if missing.isEmpty {
                            Button { store.offline.remove(items.map(\.id)) } label: { Label("Șterge de pe dispozitiv", systemImage: "iphone.slash") }
                        } else {
                            Button { Task { await store.offline.download(missing, links: store.links) } } label: {
                                Label("Descarcă (\(missing.count))", systemImage: "arrow.down.circle")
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

    /// What the web says under "Cine vede dosarul?" for the folder now.
    static func shareText(_ folder: StoryFolder) -> String {
        let total = folder.items.filter(\.mine).count
        let privateCount = total - folder.sharedCount
        let state: String
        if total == 0 {
            state = folder.rowShared ? "Dosarul e partajat cu toate conturile." : "Dosarul e doar în spațiul nostru."
        } else if folder.shared {
            state = "Toate cele \(many(total)) sunt partajate cu toate conturile."
        } else if folder.sharedCount > 0 {
            state = "\(folder.sharedCount) din \(total) povești sunt partajate cu toate conturile, \(privateCount == 1 ? "una e" : "\(privateCount) sunt") doar în spațiul nostru."
        } else {
            state = total == 1 ? "Povestea e doar în spațiul nostru." : "Toate cele \(total) povești sunt doar în spațiul nostru."
        }
        return state + "\n\nPartajarea se aplică dosarului și fiecărei povești din el. Poveștile adăugate apoi în dosar îi iau partajarea."
    }

    private func share(_ folder: StoryFolder, _ on: Bool) {
        Task {
            do {
                try await store.setFolderShared(folder, on, spaceName: mySpaceName(profile, auth))
                Haptics.success()
                kitchen.say(on ? "Dosarul e partajat cu toate conturile" : "Dosarul e acum doar în spațiul nostru")
            } catch {
                kitchen.say("Nu am putut schimba partajarea. Verifică internetul.")
            }
        }
    }

}

private struct SquareTile: View {
    let story: Story

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear.aspectRatio(1.28, contentMode: .fit)
                .overlay { StoryCover(story: story, cornerRadius: 16) }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(alignment: .topLeading) { QueuePlaceBadge(id: story.id).padding(8) }
                .overlay(alignment: .topTrailing) {
                    if story.favorite {
                        Image(systemName: "heart.fill").font(.system(size: 14))
                            .foregroundStyle(FamilyPalette.stories.accent)
                            .padding(8).background(FamilyPalette.stories.surface, in: Circle()).padding(8)
                            .accessibilityLabel("Favorită")
                    }
                }
            if let progress = StoryProgress.of(story) { StoryProgressLine(value: progress) }
            Text(story.title).font(.headline).foregroundStyle(FamilyPalette.stories.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 4) {
                OfflineBadge(id: story.id)
                if let time = StoryProgress.left(story) ?? story.minutesLabel {
                    Label(time, systemImage: "clock")
                }
            }
            .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
        }
        .multilineTextAlignment(.leading)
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
                    ProgressView().controlSize(.small).tint(FamilyPalette.stories.accent)
                } else {
                    Image(systemName: saved ? "checkmark.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(saved ? FamilyPalette.stories.accent : FamilyPalette.stories.ink.opacity(0.8))
                }
            }
            .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(store.offline.downloading.contains(story.id))
        .accessibilityLabel(saved ? "Șterge de pe telefon" : "Descarcă")
        .accessibilityValue(story.title)
    }
}

/// Covers in a row that turn as they move away from the middle, like Cover Flow on the iPod.
struct CoverFlow: View {
    let stories: [Story]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var centered: String?
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true
    private let side: CGFloat = 220

    var body: some View {
        VStack(spacing: 16) {
            GeometryReader { bounds in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: reduceMotion ? FamilyLayout.gap : -40) {
                        ForEach(stories) { story in
                            CoverFlowItem(story: story, queue: stories, side: side).id(story.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $centered, anchor: .center)
                .onChange(of: centered) { old, _ in if old != nil, shelfClick { Haptics.select() } }
                .contentMargins(.horizontal, Self.inset(width: bounds.size.width, side: side), for: .scrollContent)
                .scrollIndicators(.hidden)
            }
            .frame(height: side + 30)
            caption
        }
        .padding(.top, 24)
    }

    static func inset(width: CGFloat, side: CGFloat) -> CGFloat {
        max(0, (width - side) / 2)
    }

    @ViewBuilder private var caption: some View {
        if let story = stories.first(where: { $0.id == centered }) ?? stories.first {
            CoverCaption(story: story)
                .padding(.horizontal, 16)
                .animation(reduceMotion ? nil : .snappy, value: centered)
        }
    }
}

private struct CoverFlowItem: View {
    let story: Story
    let queue: [Story]
    let side: CGFloat
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let flat = reduceMotion
        Button(action: play) {
            StoryCover(story: story, cornerRadius: 12)
                .frame(width: side, height: side)
                .softShadow()
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Ascultă " + story.title)
        .accessibilityIdentifier("flow.cover." + story.id)
        .storyContextMenu(story)
        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
            content.coverFlowTurn(phase.value, flat: flat)
        }
    }

    private func play() {
        Task { await player.play(story, queue: queue, store: store); player.showsPlayer = true }
    }
}

private extension VisualEffect {
    /// -1 (left) ... 0 (middle) ... 1 (right): turned (not with Reduce Motion), smaller and
    /// dimmer away from the middle.
    func coverFlowTurn(_ value: Double, flat: Bool) -> some VisualEffect {
        let distance: Double = flat ? 0 : abs(value)
        let angle: Angle = .degrees(flat ? 0 : value * -55)
        return self
            .rotation3DEffect(angle, axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(1 - distance * 0.18)
            .opacity(1 - distance * 0.25)
    }
}

private struct CoverCaption: View {
    let story: Story

    var body: some View {
        VStack(spacing: 4) {
            Text(story.title)
                .font(.ktStoryTitle)
                .foregroundStyle(FamilyPalette.stories.ink)
                .multilineTextAlignment(.center)
            Text(story.detailLine)
                .font(.ktFootnote)
                .foregroundStyle(FamilyPalette.stories.muted)
        }
    }
}

/// Favorite: every story with a heart, as a grid of covers.
struct FavoritesView: View {
    @Environment(KidMode.self) private var kid
    @Environment(StoryStore.self) private var store
    @State private var query = ""
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        Group {
            ScrollView {
                let favorites = store.favorites
                let matches = favorites.filter {
                    RecipeText.matches($0.title + " " + StoryLibrary.folderOf($0), query: query)
                }
                let child = profile.settings.childName
                Text(Self.subtitle(child))
                    .font(.ktCallout)
                    .foregroundStyle(FamilyPalette.stories.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                FamilyLoadNotice(state: store.favoriteState, subject: "favoritele", palette: .stories) { await store.refresh() }
                    .padding(.horizontal, FamilyLayout.gutter)
                if !store.favoriteState.canDisplay {
                    EmptyView()
                } else if favorites.isEmpty {
                    EmptyStateView(symbol: "heart", title: "Nicio poveste favorită",
                                   message: kid.active ? "Aici apar poveștile preferate." : "Apasă inima de pe o poveste și o găsești aici.", palette: .stories)
                        .padding(.top, 60)
                } else if matches.isEmpty {
                    EmptyStateView(symbol: "magnifyingglass", title: "Niciun rezultat",
                                   message: "Încearcă alt titlu sau alt dosar.", palette: .stories)
                    Button("Arată toate favoritele") { query = "" }
                        .frame(minHeight: FamilyLayout.target)
                } else {
                    LibraryStories(items: matches, look: .squares, shelfName: "favorites")
                        .padding(.bottom, 24)
                }
            }
            .scrollIndicators(.hidden)
            .storyPaper()
            .refreshable { await store.refresh() }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Titlu sau dosar")
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Favorite")
            .navigationBarTitleDisplayMode(.inline)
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
            ProgressView().controlSize(.mini).tint(FamilyPalette.stories.accent)
        } else if store.offline.saved.contains(id) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.footnote)
                .foregroundStyle(FamilyPalette.stories.accent)
                .accessibilityLabel("Salvată pe telefon")
        }
    }
}
