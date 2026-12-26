import Accessibility
import PDFKit
import SwiftUI

/// What goes into the notebook, fixed when the button is pressed.
struct CookbookRequest: Equatable {
    enum Which: Hashable { case all, favorites, categories }

    struct Options: Equatable {
        var which = Which.all
        var categories: Set<String> = []
        var evening = false
        var a4 = false
        var photos = true
    }

    let options: Options
    let authors: String
    let recipes: [Recipe]
    private let logs: [RecipeLog]

    init(options: Options, authors: String, recipes: [Recipe], logs: [RecipeLog]) {
        self.options = options
        self.authors = authors
        self.logs = logs
        let favorites = Set(logs.filter(\.favorite).map(\.recipeId))
        // Only this family's recipes: the book is "ours", not what other accounts shared.
        self.recipes = Self.own(recipes).filter { recipe in
            switch options.which {
            case .all: true
            case .favorites: favorites.contains(recipe.id)
            case .categories: options.categories.contains(Cookbook.category(recipe))
            }
        }
        .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    static func own(_ recipes: [Recipe]) -> [Recipe] { recipes.filter(\.mine) }

    var photoSources: [Recipe] {
        options.photos ? recipes.filter(\.hasPhoto) : []
    }

    /// The recipes with what the family remembers about them and their photos.
    func entries(photos: [String: Data]) -> [CookbookEntry] {
        let byRecipe = Dictionary(grouping: logs, by: \.recipeId)
        return recipes.map { recipe in
            let mine = byRecipe[recipe.id] ?? []
            return CookbookEntry(recipe: recipe, favorite: mine.contains(where: \.favorite),
                                 cooked: mine.reduce(0) { $0 + $1.cooked.count },
                                 notes: mine.flatMap(\.notes).sorted { $0.day < $1.day }, photo: photos[recipe.id])
        }
    }
}

/// Profil › Caietul de rețete: choose what goes in, make the PDF, then open it or share it.
struct CookbookSheet: View {
    private struct Made: Identifiable {
        let url: URL
        let detail: String
        let front: UIImage?
        let missing: Int
        var id: URL { url }
    }
    private enum Phase {
        case pick
        case making(done: Int, total: Int, title: String)
        case ready(Made)
        case failed(String)
    }

    @Environment(RecipeStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.profileNight) private var night
    @State private var options = CookbookRequest.Options()
    @State private var phase = Phase.pick
    @State private var work: Task<Void, Never>?
    @State private var reading: Made?
    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var request: CookbookRequest {
        CookbookRequest(options: options, authors: authors, recipes: store.recipes, logs: store.logs)
    }

    var body: some View {
        NavigationStack {
            List {
                switch phase {
                case .pick:
                    pick
                case .making(let done, let total, let title):
                    making(done: done, total: total, title: title)
                case .ready(let made):
                    ready(made)
                case .failed(let message):
                    failed(message)
                }
            }
            .ktProfileList(night: night)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot }
            .navigationTitle("Caietul de rețete")
            .toolbarBackground(palette.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Închide") { stop(); dismiss() }
                }
            }
            .onDisappear { work?.cancel() }
        }
        .tint(palette.accent)
        .presentationDragIndicator(.visible)
        .fullScreenCover(item: $reading) { made in
            CookbookReader(url: made.url, palette: palette)
        }
    }

    // MARK: Choosing

    @ViewBuilder private var pick: some View {
        Section {
            Text("Un PDF cu rețetele voastre, de păstrat, trimis sau tipărit.")
                .font(.ktCallout).foregroundStyle(palette.muted)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            if store.recipeState != .ready {
                notice(store.recipeState, subject: "rețetele")
            } else if options.which == .favorites && store.logState != .ready {
                notice(store.logState, subject: "favoritele")
            }
        }
        Section {
            group("Ce intră") {
                FamilySections(palette: palette, items: [CookbookRequest.Which.all, .favorites, .categories],
                               selection: options.which, label: whichLabel) { options.which = $0 }
                if options.which == .categories { categories }
            }
            group("Stil") { styles }
            group("Mărime") {
                FamilySections(palette: palette, items: [false, true], selection: options.a4,
                               label: { $0 ? "A4" : "A5" }) { options.a4 = $0 }
                hint(options.a4 ? "Recomandat la tipărit." : "Recomandat pe telefon.")
            }
            group("Poze") {
                FamilySections(palette: palette, items: [true, false], selection: options.photos,
                               label: { $0 ? "Cu poze" : "Fără poze" }) { options.photos = $0 }
                if !options.photos { hint("Mai mic, bun de tipărit.") }
            }
        }
        .profileRows(night)
    }

    /// The button stays in sight while the choices scroll under it.
    @ViewBuilder private var foot: some View {
        if case .pick = phase {
            let selection = request
            VStack(spacing: 8) {
                Button("Creează PDF-ul") { make(selection) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
                    .disabled(selection.recipes.isEmpty)
                Text(Self.estimate(selection))
                    .font(.ktFootnote).foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .padding(.top, 24).padding(.bottom, 8)
            .background { FamilyFade(palette: palette) }
        }
    }

    private func notice(_ state: LibraryPhase.Display, subject: String) -> some View {
        FamilyLoadNotice(state: state, subject: subject, palette: palette) { await store.refresh() }
            .listRowBackground(Color.clear)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.ktBodyEmphasis).foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.vertical, 4)
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.ktFootnote).foregroundStyle(palette.muted)
    }

    private func whichLabel(_ which: CookbookRequest.Which) -> String {
        switch which {
        case .all: "Toate · \(CookbookRequest.own(store.recipes).count)"
        case .favorites: "Favorite · \(favoriteCount)"
        case .categories: "Categorii"
        }
    }

    private var favoriteCount: Int {
        let favorites = Set(store.logs.filter(\.favorite).map(\.recipeId))
        return CookbookRequest.own(store.recipes).filter { favorites.contains($0.id) }.count
    }

    private var categories: some View {
        let names = Set(CookbookRequest.own(store.recipes).map(Cookbook.category)).sorted(by: Cookbook.before)
        return FlowLayout(spacing: 8) {
            ForEach(names, id: \.self) { name in
                FamilyFilter(palette: palette, title: name, selected: options.categories.contains(name)) {
                    Haptics.select()
                    options.categories.formSymmetricDifference([name])
                }
            }
        }
    }

    private var styles: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            style("Clasic", evening: false)
            style("Seară", evening: true)
        }
    }

    private func style(_ name: String, evening: Bool) -> some View {
        let selected = options.evening == evening
        return Button {
            Haptics.select()
            options.evening = evening
        } label: {
            VStack(spacing: 8) {
                CookbookStyleArt(evening: evening)
                Text(name).font(.subheadline.weight(selected ? .bold : .regular)).foregroundStyle(palette.ink)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(palette.secondarySurface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.card)
                    .strokeBorder(selected ? palette.accent : .clear, lineWidth: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// "24 de rețete · aproximativ 31 de pagini · 5 MB", or what is missing.
    private static func estimate(_ selection: CookbookRequest) -> String {
        let recipes = selection.recipes
        if recipes.isEmpty {
            switch selection.options.which {
            case .all: return "Adaugă o rețetă pentru a crea caietul."
            case .favorites: return "Nu ai rețete favorite. Alege „Toate” pentru a crea caietul."
            case .categories: return "Alege cel puțin o categorie."
            }
        }
        let guess = Cookbook.estimate(recipes, photos: selection.options.photos, a4: selection.options.a4)
        let pages = guess.pages.ro("pagină", "pagini")
        let count = recipes.count.ro("rețetă", "rețete")
        return "\(count) · aproximativ \(pages) · \(megabytes(guess.megabytes))"
    }

    private static func megabytes(_ value: Double) -> String {
        let digits = value < 10 && value != value.rounded() ? 1 : 0
        return String(format: "%.\(digits)f", value).replacingOccurrences(of: ".", with: ",") + " MB"
    }

    // MARK: Making and after

    private func making(done: Int, total: Int, title: String) -> some View {
        Section {
            VStack(spacing: 16) {
                CookbookMini(evening: options.evening)
                Text("Pregătesc caietul…").font(.ktTitle2).foregroundStyle(palette.ink)
                ProgressView(value: Double(done), total: Double(max(1, total)))
                Text(Self.progress(done, total, title))
                    .font(.ktFootnote).foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            Button("Oprește") { stop() }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private static func progress(_ done: Int, _ total: Int, _ title: String) -> String {
        if done >= total { return "Așez paginile…" }
        return "Poza \(done + 1) din \(total) · \(title)"
    }

    private func ready(_ made: Made) -> some View {
        Section {
            VStack(spacing: 16) {
                Button { reading = made } label: { front(made) }
                    .buttonStyle(PressableStyle())
                    .accessibilityHidden(true) // the same as "Deschide caietul" below
                VStack(spacing: 4) {
                    Text("Caietul e gata").font(.ktTitle2).foregroundStyle(palette.ink)
                    Text(made.detail).font(.ktFootnote).foregroundStyle(palette.muted)
                    if made.missing > 0 {
                        Text("Poze care nu s-au încărcat: \(made.missing)")
                            .font(.ktFootnote).foregroundStyle(palette.muted)
                    }
                }
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            Button { reading = made } label: { Label("Deschide caietul", systemImage: "book") }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
            ShareLink(item: made.url) { Label("Partajează", systemImage: "square.and.arrow.up") }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
            Button("Fă alt caiet") { phase = .pick }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    /// The book's real first page.
    @ViewBuilder private func front(_ made: Made) -> some View {
        if let image = made.front {
            Image(uiImage: image).resizable().scaledToFit()
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .softShadow()
        } else {
            CookbookMini(evening: options.evening)
        }
    }

    private func failed(_ message: String) -> some View {
        Section {
            Text(message).font(.ktCallout).foregroundStyle(Theme.danger)
            Button("Înapoi") { phase = .pick }
                .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var authors: String {
        let me = auth.account?.displayName ?? ""
        let others = profile.members.filter { $0.sameSpace && $0.email.lowercased() != auth.account?.email?.lowercased() }.map(\.name)
        let names = ([me] + others).filter { !$0.isEmpty }
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " și " + last
    }

    private func stop() {
        work?.cancel()
        work = nil
        phase = .pick
    }

    private func make(_ selection: CookbookRequest) {
        guard !selection.recipes.isEmpty else { return }
        work?.cancel()
        let sources = selection.photoSources
        phase = .making(done: 0, total: sources.count, title: sources.first?.title ?? "")
        work = Task {
            var photos: [String: Data] = [:]
            for (i, recipe) in sources.enumerated() {
                phase = .making(done: i, total: sources.count, title: recipe.title)
                let data = await photo(recipe)
                guard !Task.isCancelled else { return }
                photos[recipe.id] = data
            }
            phase = .making(done: sources.count, total: sources.count, title: "")
            let book = Cookbook(entries: selection.entries(photos: photos), authors: selection.authors,
                                evening: selection.options.evening, a4: selection.options.a4)
            do {
                let made = try await Self.write(book, missing: sources.count - photos.count)
                guard !Task.isCancelled else { return }
                phase = .ready(made)
                trackBadge(.cookbook(a4: selection.options.a4, recipes: selection.recipes.count))
                Haptics.success()
                AccessibilityNotification.Announcement("Caietul e gata.").post()
            } catch {
                guard !Task.isCancelled else { return }
                let message = "Nu am reușit să fac PDF-ul. Încearcă din nou, eventual fără poze."
                phase = .failed(message)
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private static func write(_ book: Cookbook, missing: Int) async throws -> Made {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Rețetele noastre.pdf")
        let pages = try await Task.detached(priority: .userInitiated) { try book.write(to: url) }.value
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let weight = megabytes(max(0.1, (Double(bytes) / 100_000).rounded() / 10))
        let detail = [pages.ro("pagină", "pagini"), book.a4 ? "A4" : "A5", weight].joined(separator: " · ")
        let front = PDFDocument(url: url)?.page(at: 0)?.thumbnail(of: CGSize(width: 600, height: 850), for: .mediaBox)
        return Made(url: url, detail: detail, front: front, missing: missing)
    }

    /// The recipe's photo ready for the PDF: the copy on the phone, else from the server.
    private func photo(_ recipe: Recipe) async -> Data? {
        var picture = recipe.demoPhoto.flatMap { DemoPhotos.image($0) }
        if picture == nil, let key = recipe.photoKey {
            picture = CoverImages.shared.image(key)
            if picture == nil { picture = await CoverImages.shared.saved(key) }
            if picture == nil {
                guard let links = store.links, let url = await links.url(for: key, ref: recipe.fileRef), !Task.isCancelled,
                      let reply = try? await URLSession.shared.data(from: url) else { return nil }
                let data = reply.0
                return await Task.detached(priority: .userInitiated) { Cookbook.photo(data) }.value
            }
        }
        guard let picture else { return nil }
        return await Task.detached(priority: .userInitiated) {
            picture.jpegData(compressionQuality: 0.95).flatMap { Cookbook.photo($0) }
        }.value
    }
}

/// A tiny page in each style's colours: a photo band and a few lines, as on the web.
private struct CookbookStyleArt: View {
    let evening: Bool

    var body: some View {
        let page = Color(hex: evening ? 0x14110F : 0xFBF7EF)
        let line = Color(hex: evening ? 0x4A423A : 0xD9C9A8)
        let gold = Color(hex: evening ? 0xF2C879 : 0xA8792A)
        let ink = Color(hex: evening ? 0xF4EFE6 : 0x2A231D)
        VStack(alignment: .leading, spacing: 0) {
            CookbookMini.photo
                .overlay(alignment: .bottom) {
                    if evening {
                        LinearGradient(colors: [page.opacity(0), page], startPoint: .top, endPoint: .bottom).frame(height: 18)
                    }
                }
                .frame(height: 34)
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(gold).frame(width: 32, height: 3)
                Capsule().fill(ink).frame(width: 74, height: 6)
                Capsule().fill(line).frame(width: 50, height: 3)
                Capsule().fill(line).frame(width: 60, height: 3)
            }
            .padding(10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(page)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}

/// The little book shown while the pages are made.
private struct CookbookMini: View {
    let evening: Bool

    static var photo: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xB8743A), Color(hex: 0xD9A54D), Color(hex: 0x6F8A4A)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        VStack(spacing: 8) {
            Text("Rețetele noastre").font(.custom(AppFont.displaySemibold, fixedSize: 12))
                .foregroundStyle(Color(hex: evening ? 0xF4EFE6 : 0x2A231D))
            Self.photo.frame(height: 78).clipShape(RoundedRectangle(cornerRadius: 2))
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: 120, height: 170)
        .background(Color(hex: evening ? 0x14110F : 0xFBF7EF), in: RoundedRectangle(cornerRadius: 4))
        .softShadow()
        .accessibilityHidden(true)
    }
}

/// The finished notebook, read inside the app. Its contents page links to the recipes.
private struct CookbookReader: View {
    let url: URL
    let palette: FamilyPalette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CookbookPages(url: url, ground: UIColor(palette.paper))
                // Inside the safe area: PDFKit counts the bottom inset at the top too, and a tap in the
                // contents would stop with the recipe's photo partly under the bar.
                .background(palette.paper)
                .navigationTitle("Rețetele noastre")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(palette.paper, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Gata") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: url) { Label("Partajează", systemImage: "square.and.arrow.up") }
                    }
                }
        }
        .tint(palette.accent)
    }
}

private struct CookbookPages: UIViewRepresentable {
    let url: URL
    let ground: UIColor

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.autoScales = true
        view.backgroundColor = ground
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
