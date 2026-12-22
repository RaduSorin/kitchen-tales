import SwiftUI

/// A recipe ("Revista"): the photo from edge to edge, the category and the serif title on the page,
/// who it came from and how often it was cooked in italics, time, servings and calories between two
/// rules, then a segmented control for Ingrediente, Pași and Note. Gătește, Planifică and Pune în
/// listă stay at the bottom, under the thumb.
struct RecipeDetailView: View {
    let recipeId: String
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var servings: Int?
    @State private var ticked: Set<Int> = []
    @State private var editing: Recipe?
    @State private var confirmDelete = LaunchOptions.screen == "recipe-delete"
    @State private var deleting = false
    @State private var tab: RecipeTab = .ingredients
    @State private var done: Set<Int> = []
    @State private var writing = false
    @State private var noteText = ""
    /// The page has scrolled past the title: the bar shows it.
    @State private var scrolled = false
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let r = store.recipe(recipeId) {
            content(r)
        } else {
            EmptyStateView(symbol: "questionmark.folder", title: "Rețeta nu a fost găsită", message: "Poate a fost ștearsă.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ktKitchenBackground()
        }
    }

    private func content(_ r: Recipe) -> some View {
        let photo = r.hasPhoto
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if photo { RecipePagePhoto(recipe: r) }
                VStack(alignment: .leading, spacing: 20) {
                    header(r, photo: photo)
                    RecipeFigures(minutes: r.minutes, servings: servings ?? r.servings, kcal: store.facts(r).nutrition?.kcal)
                    RecipeClashNotice(recipe: r)
                    Picker("Secțiune", selection: $tab) {
                        ForEach(RecipeTab.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch tab {
                    case .ingredients: ingredients(r)
                    case .steps: steps(r)
                    case .notes: notes(r)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, photo ? 22 : 8)
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: photo ? .top : [])
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > (photo ? 330 : 70) } action: { _, now in scrolled = now }
        .scrollIndicators(.hidden)
        .ktKitchenBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RecipeBar(recipe: r, servings: servings, ticked: ticked, list: { addToList(r) })
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(r.title).font(.ktTitle3).foregroundStyle(Theme.text).lineLimit(1)
                    .opacity(scrolled ? 1 : 0)
                    .accessibilityHidden(!scrolled)
            }
            ToolbarItemGroup(placement: .topBarTrailing) { barButtons(r, onArt: photo && !scrolled) }
        }
        .barOverArt(photo && !scrolled)
        .keyboardDoneButton()
        .hidesAppTabBar()
        .confirmationDialog("Ștergi rețeta? Nu se mai poate recupera.", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Da, șterge", role: .destructive) { remove(r) }
            Button("Nu", role: .cancel) {}
        }
        .fullScreenCover(item: $editing) { r in
            RecipeEditorScreen(recipe: r, server: store.server) { saved in
                editing = nil
                if let saved { servings = saved.servings }
            }
        }
        .task {
            if servings == nil { servings = r.servings }
            if ["cook", "cook-ingredients"].contains(LaunchOptions.screen), kitchen.cooking == nil { kitchen.cook(r) }
            if LaunchOptions.screen == "recipe-steps" { tab = .steps }
            if LaunchOptions.screen == "recipe-notes" { tab = .notes }
        }
    }

    // MARK: Bar and actions

    /// The heart, Trimite and ⋯ in the navigation bar (glass on iOS 26).
    @ViewBuilder private func barButtons(_ r: Recipe, onArt: Bool) -> some View {
        let favorite = store.isFavorite(r.id)
        Button {
            Haptics.select()
            Task { await store.toggleFavorite(r.id) }
            kitchen.say(favorite ? "Scoasă din favorite" : "Pusă la favorite")
        } label: {
            Image(systemName: favorite ? "heart.fill" : "heart")
                .contentTransition(.symbolEffect(.replace))
        }
        .barTint(onArt: onArt)
        .accessibilityLabel(favorite ? "Scoate din favorite" : "Pune la favorite")
        ShareLink(item: RecipeShare.text(r)) { Image(systemName: "square.and.arrow.up") }
            .barTint(onArt: onArt)
            .accessibilityLabel("Trimite")
        moreMenu(r)
            .barTint(onArt: onArt)
    }

    // MARK: Header and tabs

    private func header(_ r: Recipe, photo: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !r.category.isEmpty {
                Text(r.category.uppercased(with: Locale(identifier: "ro")))
                    .font(.ktLabel).tracking(1.4)
                    .foregroundStyle(Theme.accent)
            }
            Text(r.title)
                .font(.ktLargeTitle)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let note = r.pageNote {
                Text(note)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let about = Self.about(r, cooked: store.log(r.id)?.cooked ?? []) {
                Text(about)
                    .font(.system(.body, design: .serif).italic())
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !photo && r.mine {
                Button { editing = r } label: {
                    Label("Adaugă o poză sau fă una cu AI", systemImage: "camera")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Pune în listă", or "Pune 4 în listă" when some ingredients are marked as already home.
    static func listLabel(left: Int, ticked: Bool) -> String {
        ticked && left > 0 ? "Pune \(left) în listă" : "Pune în listă"
    }

    /// "de la Ana · gătită de 12 ori, ultima dată ieri"; nil when there is nothing to say.
    static func about(_ r: Recipe, cooked: [String]) -> String? {
        var parts: [String] = []
        if !r.mine { parts.append("de la \(r.spaceName ?? "alt cont")") } else if r.shared { parts.append("partajată cu toate conturile") }
        if let last = cooked.max() {
            let since = RecipeText.since(last)
            parts.append(cooked.count == 1 ? "gătită o dată, \(since)" : "gătită de \(TodayIdeas.count(cooked.count, "", "ori")), ultima dată \(since)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The web's ⋯ of a recipe: who sees it, Editează, favorite, send, source, and Șterge apart.
    private func moreMenu(_ r: Recipe) -> some View {
        Menu {
            if r.mine {
                Section(r.shared ? "Rețeta · partajată" : "Rețeta · doar la noi") {
                    Button { share(r, !r.shared) } label: {
                        Label(r.shared ? "Oprește partajarea" : "Partajează cu toate conturile", systemImage: r.shared ? "person.2.slash" : "person.2")
                    }
                    Button { editing = r } label: { Label("Editează rețeta", systemImage: "pencil") }
                }
            } else {
                Section("De la \(r.spaceName ?? "alt cont"). O poți găti, planifica și pune pe listă, dar nu o poți modifica.") {}
            }
            if let source = r.sourceUrl, let url = URL(string: source) {
                Section { Link(destination: url) { Label("Deschide sursa", systemImage: "safari") } }
            }
            if r.mine {
                Section {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Șterge rețeta", systemImage: "trash") }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .disabled(deleting)
        .accessibilityLabel("Mai multe")
    }

    private func share(_ r: Recipe, _ on: Bool) {
        Task {
            if await store.setShared(r.id, on, spaceName: mySpaceName(profile, auth)) {
                Haptics.success()
                kitchen.say(on ? "Rețeta e partajată cu toate conturile" : "Rețeta e acum doar la noi")
            } else {
                kitchen.say("Nu am putut schimba partajarea. Verifică internetul.")
            }
        }
    }

    private func remove(_ r: Recipe) {
        deleting = true
        Task {
            do {
                try await store.delete(r.id)
                Haptics.success()
                dismiss()
                kitchen.say("Am șters rețeta")
            } catch {
                Haptics.warning()
                kitchen.say("Nu am putut șterge rețeta. Verifică internetul.")
            }
            deleting = false
        }
    }

    private func addToList(_ r: Recipe) {
        // Ticked ingredients are the ones already in the kitchen: they stay off the list (like the web).
        let have = Set(r.ingredients.enumerated().filter { ticked.contains($0.offset) }
            .map { $0.element.trimmingCharacters(in: .whitespaces) })
        kitchen.putOnList(r, servings: servings, store: store, skip: { have.contains($0) })
    }

    // MARK: The three tabs

    private func ingredients(_ r: Recipe) -> some View {
        let factor = r.servings.flatMap { base in servings.map { Double($0) / Double(base) } } ?? 1
        return VStack(alignment: .leading, spacing: 0) {
            if r.ingredients.isEmpty {
                Text("Rețeta nu are ingrediente.").font(.ktCallout).foregroundStyle(Theme.muted)
            } else {
                if let base = r.servings, let s = servings {
                    ServingsStepper(servings: s) { n in
                        servings = n
                        if n >= 2 * base { trackBadge(.servings) }
                    }
                }
                Text("Atinge ce ai deja acasă, ca să nu ajungă în listă.")
                    .font(.ktFootnote).foregroundStyle(Theme.muted)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                ForEach(Array(r.ingredients.enumerated()), id: \.offset) { i, line in
                    ingredient(line, index: i, factor: factor)
                    PageRule()
                }
            }
            RecipeFactsView(recipe: r).padding(.top, 24)
        }
    }

    @ViewBuilder private func ingredient(_ line: String, index i: Int, factor: Double) -> some View {
        if RecipeText.isHeading(line) {
            Text(line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ":", with: ""))
                .font(.ktTitle3)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 22).padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
        } else {
            IngredientRow(text: RecipeText.scaleIngredient(line, factor: factor), ticked: ticked.contains(i)) {
                Haptics.select()
                if ticked.contains(i) { ticked.remove(i) } else { ticked.insert(i) }
            }
        }
    }

    @ViewBuilder private func steps(_ r: Recipe) -> some View {
        if r.steps.isEmpty {
            Text("Rețeta nu are încă pași.").font(.ktCallout).foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(r.steps.enumerated()), id: \.offset) { i, step in
                    let isDone = done.contains(i)
                    Button {
                        Haptics.select()
                        if isDone { done.remove(i) } else { done.insert(i) }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)")
                                .font(.ktTitle2).monospacedDigit()
                                .foregroundStyle(isDone ? Theme.muted : Theme.accent)
                                .strikethrough(isDone, color: Theme.muted)
                                .frame(minWidth: 30, alignment: .leading)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(step).font(.ktBody).foregroundStyle(isDone ? Theme.muted : Theme.text)
                                    .lineSpacing(3)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let key = r.stepPhoto(i) {
                                    RecipePhoto(recipe: r, key: key, cornerRadius: 8).frame(height: 190)
                                }
                            }
                            .padding(.top, 4)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isDone ? .isSelected : [])
                    PageRule()
                }
            }
        }
    }

    private func notes(_ r: Recipe) -> some View {
        let family = Array((store.log(r.id)?.notes ?? []).reversed())
        return VStack(alignment: .leading, spacing: 12) {
            if let text = r.notes {
                Text(text).font(.ktBody).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Text("Notele noastre").font(.ktTitle2).foregroundStyle(Theme.text)
                Spacer()
                if !writing {
                    Button("Adaugă o notă") { writing = true }
                        .font(.system(.subheadline, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                        .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
            if writing {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("ex. mai puțină sare, copilului i-a plăcut", text: $noteText, axis: .vertical)
                        .lineLimit(2...6)
                        .font(.ktBody)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border))
                    HStack(spacing: 8) {
                        Button("Salvează") {
                            let text = noteText
                            noteText = ""; writing = false
                            Task { await store.addNote(r.id, text: text) }
                        }
                        .buttonStyle(.ktPrimary)
                        .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("Renunță") { writing = false; noteText = "" }.buttonStyle(.ktSecondary)
                    }
                }
            }
            if family.isEmpty && !writing {
                Text("Ce ați schimba data viitoare? Scrieți aici după ce o gătiți.").font(.ktCallout).foregroundStyle(Theme.muted)
            }
            ForEach(Array(family.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.text).font(.system(.title3, design: .serif).italic()).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text([note.by, RecipeText.since(note.day)].compactMap { $0 }.joined(separator: " · "))
                        Spacer()
                        Button { Task { await store.removeNote(r.id, note) } } label: {
                            Text("Șterge").frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                        }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Șterge nota")
                    }
                    .font(.ktFootnote).foregroundStyle(Theme.muted)
                    PageRule()
                }
                .padding(.top, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let source = r.sourceUrl, let url = URL(string: source) {
                Link("Sursa originală", destination: url).font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
            }
        }
    }
}

enum RecipeTab: Hashable, CaseIterable {
    case ingredients, steps, notes
    var label: String {
        switch self {
        case .ingredients: "Ingrediente"
        case .steps: "Pași"
        case .notes: "Note"
        }
    }
}

/// "Când o gătești?": today and the next 13 days, marking days that already have the recipe.
struct DayPickerSheet: View {
    let recipe: Recipe
    var servings: Int?
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(0..<14, id: \.self) { i in
                    let day = Calendar.current.date(byAdding: .day, value: i, to: Calendar.current.startOfDay(for: Date()))!
                    let key = RecipeText.dayKey(day)
                    let planned = store.plan.contains { $0.day == key && $0.recipeId == recipe.id }
                    Button { plan(day, index: i) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(name(day, i)).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                            Text(day.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ro"))))
                                .font(.ktFootnote).foregroundStyle(Theme.muted)
                            Spacer()
                            if planned { Text("deja în plan").font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.accent) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Când o gătești?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Închide") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func name(_ day: Date, _ i: Int) -> String {
        if i == 0 { return "Azi" }
        if i == 1 { return "Mâine" }
        return day.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "ro"))).capitalized(with: Locale(identifier: "ro"))
    }

    private func plan(_ day: Date, index i: Int) {
        Task {
            if await store.planRecipe(recipe, on: day, servings: servings) {
                Haptics.success()
                kitchen.say(i == 0 ? "Adăugată azi." : i == 1 ? "Adăugată mâine." : "Adăugată \(name(day, i).lowercased()).")
                dismiss()
            } else {
                Haptics.warning()
                kitchen.say("Nu am putut pune în plan. Verifică internetul.")
            }
        }
    }
}

/// "− 4 porții +"
struct ServingsStepper: View {
    let servings: Int
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            button("minus", label: "Mai puține porții", enabled: servings > 1) { change(servings - 1) }
            Text(RecipeText.portions(servings))
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
                .contentTransition(.numericText())
                .frame(minWidth: 84)
            button("plus", label: "Mai multe porții", enabled: servings < 50) { change(servings + 1) }
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 44)
        .background(Capsule().fill(Theme.surface2))
        .accessibilityElement(children: .contain)
    }

    private func button(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            withAnimation(.snappy) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(enabled ? Theme.text : Theme.muted.opacity(0.4))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// An ingredient; a tap marks it with a small house, "already home" (a tick means "bought" in
/// Listă), and it stays off the shopping list.
struct IngredientRow: View {
    let text: String
    let ticked: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Text(text)
                    .font(.ktBody)
                    .foregroundStyle(ticked ? Theme.muted : Theme.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if ticked {
                    Text("acasă").font(.ktFootnote).foregroundStyle(Theme.accent)
                }
                Image(systemName: ticked ? "house.fill" : "house")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(ticked ? Theme.accent : Theme.muted.opacity(0.7))
                    .frame(width: 24)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityValue(ticked ? "ai acasă" : "")
        .accessibilityAddTraits(ticked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { toggle() }
    }
}

/// The photo at the top of the page: a shadow under the bar's icons, and it stretches when pulled.
private struct RecipePagePhoto: View {
    let recipe: Recipe

    var body: some View {
        RecipePhoto(recipe: recipe, cornerRadius: 0)
            .frame(maxWidth: .infinity)
            .frame(height: 380)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.45), .black.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 150)
            }
            .visualEffect { content, proxy in
                let pull: CGFloat = max(0, proxy.frame(in: .scrollView).minY)
                let full: CGFloat = max(1, proxy.size.height)
                return content.scaleEffect(1 + pull / full, anchor: .bottom)
            }
    }
}

/// Time, servings and calories side by side between an ink rule and a hairline.
private struct RecipeFigures: View {
    let minutes: Int?
    let servings: Int?
    let kcal: Double?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let cells = Self.cells(minutes: minutes, servings: servings, kcal: kcal)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 0))
        if !cells.isEmpty {
            VStack(spacing: 0) {
                Rectangle().fill(Theme.text).frame(height: 1).accessibilityHidden(true)
                layout {
                    ForEach(cells, id: \.name) { cell in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cell.name.uppercased(with: Locale(identifier: "ro")))
                                .font(.ktLabel).tracking(1)
                                .foregroundStyle(Theme.muted)
                            Text(cell.value)
                                .font(.system(.title3, design: .serif))
                                .foregroundStyle(Theme.text)
                                .contentTransition(.numericText())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 12)
                PageRule()
            }
        }
    }

    struct Cell {
        let name: String
        let value: String
    }

    static func cells(minutes: Int?, servings: Int?, kcal: Double?) -> [Cell] {
        var out: [Cell] = []
        if let minutes { out.append(Cell(name: "Timp", value: RecipeText.formatMinutes(minutes))) }
        if let servings { out.append(Cell(name: "Porții", value: String(servings))) }
        if let kcal { out.append(Cell(name: "Kcal / porție", value: String(Int(kcal.rounded())))) }
        return out
    }
}

/// Always in reach at the bottom: Gătește pas cu pas, Planifică and Pune în listă.
private struct RecipeBar: View {
    let recipe: Recipe
    let servings: Int?
    let ticked: Set<Int>
    let list: () -> Void
    @Environment(KitchenModel.self) private var kitchen
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 6))
        VStack(spacing: 12) {
            miniPlayer
            layout {
                if !recipe.steps.isEmpty { cookButton }
                HStack(spacing: 6) {
                    small("Planifică", symbol: "calendar.badge.plus", label: "Planifică") { kitchen.plan(recipe, servings: servings) }
                    if !recipe.ingredients.isEmpty {
                        small("În listă", symbol: "cart.badge.plus", label: listLabel, action: list)
                    }
                }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, large ? 20 : 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background {
            Theme.background
                .overlay(alignment: .top) { PageRule() }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    /// Before iOS 26.1 the mini player already sits above this bar (`miniPlayerInset`).
    @ViewBuilder private var miniPlayer: some View {
        if #available(iOS 26.1, *), player.current != nil { MiniPlayer() }
    }

    private var cookButton: some View {
        let word = CookProgress.step(recipe.id) == nil ? "Gătește pas cu pas" : "Continuă să gătești"
        return Button { kitchen.cook(recipe, servings: servings) } label: {
            Text(word).lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
        }
        .buttonStyle(.ktPrimaryWide)
    }

    private var listLabel: String {
        let left = recipe.ingredients.enumerated().filter { !RecipeText.isHeading($0.element) && !ticked.contains($0.offset) }.count
        return RecipeDetailView.listLabel(left: left, ticked: !ticked.isEmpty)
    }

    /// An icon with its word under it.
    private func small(_ title: String, symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium)).frame(height: 24)
                Text(title).font(.system(.caption, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(Theme.text)
            .frame(minWidth: 72, minHeight: 50)
            .frame(maxWidth: typeSize.isAccessibilitySize || recipe.steps.isEmpty ? .infinity : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

extension Recipe {
    /// The family note under the title (and on cook mode's sticky note): the first line of the notes, or who it came from.
    var stickyNote: String? {
        let first = (notes ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        if let first { return first.count > 70 ? String(first.prefix(68)) + "…" : first }
        if !mine, let name = spaceName { return "de la \(name)" }
        return nil
    }

    /// The line under the title: the first thought of the notes, whole. See `firstThought`.
    var pageNote: String? { Self.firstThought(notes) }

    /// The first sentence of the first line; a very long one stops after a whole word.
    nonisolated static func firstThought(_ notes: String?, limit: Int = 140) -> String? {
        let lines = (notes ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = lines.first(where: { !$0.isEmpty }) else { return nil }
        guard first.count > limit else { return first }
        let start = String(first.prefix(limit))
        if let stop = start.range(of: ". ", options: .backwards) {
            return String(start[..<stop.lowerBound]) + "."
        }
        return start.split(separator: " ").dropLast().joined(separator: " ") + "…"
    }
}
