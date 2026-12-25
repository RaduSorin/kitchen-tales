import SwiftUI

/// The native navigation bar keeps the back gesture. Only the cooking action stays pinned.
struct RecipeDetailView: View {
    let recipeId: String
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var servings: Int?
    @State private var ticked: Set<Int> = []
    @State private var editing: Recipe?
    @State private var confirmDelete = LaunchOptions.screen == "recipe-delete"
    @State private var deleting = false
    @State private var tab: RecipeTab = .ingredients
    @State private var done: Set<Int> = []
    @State private var planning = false
    @State private var writing = false
    @State private var noteText = ""
    @State private var scrolled = false
    @State private var adding = false
    @State private var savingLog = false
    @State private var listFailed = false
    @State private var noteFailed = false
    @State private var pageWidth: CGFloat = 0

    var body: some View {
        if let recipe = store.recipe(recipeId) {
            content(recipe)
        } else {
            VStack(spacing: 16) {
                switch store.phase {
                case .idle, .loading:
                    ProgressView("Se încarcă rețeta…")
                case .failed(let reason):
                    EmptyStateView(symbol: "wifi.exclamationmark", title: "Nu am putut încărca rețeta", message: reason)
                    Button("Reîncearcă") { Task { await store.refresh() } }.buttonStyle(.ktPrimary)
                case .loaded:
                    EmptyStateView(symbol: "questionmark.folder", title: "Rețeta nu a fost găsită", message: "Poate a fost ștearsă.")
                }
            }
            .padding(FamilyLayout.gutter)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .paperGround()
        }
    }

    // Three steps, not one chain: Xcode 26.3 gives up on type-checking the whole page at once.
    private func content(_ r: Recipe) -> some View {
        let photo = r.hasPhoto && !size.isAccessibilitySize
        return page(r, photo: photo)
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
        .sheet(isPresented: $planning) {
            DayPickerSheet(recipe: r, servings: servings)
        }
        .onChange(of: r.ingredients) { ticked.removeAll(); listFailed = false }
        .onChange(of: r.steps) { done.removeAll() }
        .task {
            if servings == nil { servings = r.servings }
            if ["cook", "cook-ingredients"].contains(LaunchOptions.screen), kitchen.cooking == nil { kitchen.cook(r) }
            if LaunchOptions.screen == "recipe-steps" { tab = .steps }
            if LaunchOptions.screen == "recipe-notes" { tab = .notes }
        }
    }

    private func page(_ r: Recipe, photo: Bool) -> some View {
        let clearBar = photo && !scrolled
        return scroll(r, photo: photo)
        .modifier(ClearTopEdge(clear: clearBar))
        .scrollDismissesKeyboard(.interactively)
        .paperGround()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !r.steps.isEmpty && !(tab == .notes && writing) {
                cookBar(r).hiddenWhileTyping()
            }
        }
        .navigationTitle(scrolled ? r.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) { barButtons(r) }
        }
        .toolbarBackground(clearBar ? .hidden : .visible, for: .navigationBar)
        .toolbarColorScheme(clearBar ? .dark : nil, for: .navigationBar)
        .tint(clearBar ? Color.white : Theme.accent)
        .keyboardDoneButton()
        .hidesAppTabBar()
    }

    private func scroll(_ r: Recipe, photo: Bool) -> some View {
        let edges: Edge.Set = photo ? .top : []
        let tall = min(DishCard<EmptyView>.height(pageWidth), 520)
        let limit: CGFloat = photo ? max(50, tall - 130) : 50
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if photo {
                    RecipePhoto(recipe: r, cornerRadius: 0)
                        .frame(maxWidth: .infinity)
                        .frame(height: tall)
                        .overlay {
                            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .center)
                        }
                    details(r).familyPanel(.kitchen)
                } else {
                    details(r).padding(FamilyLayout.gutter).padding(.bottom, 16)
                }
            }
        }
        .ignoresSafeArea(edges: edges)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y + $0.contentInsets.top > limit
        } action: { _, now in scrolled = now }
    }

    private func details(_ r: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            header(r)
            FamilyLoadNotice(state: store.recipeState, subject: "rețetele") { await store.refresh() }
            sections
            switch tab {
            case .ingredients: ingredients(r)
            case .steps: steps(r)
            case .notes: notes(r)
            }
        }
        .tint(Theme.accent)
    }

    @ViewBuilder private func barButtons(_ r: Recipe) -> some View {
        let favorite = store.isFavorite(r.id)
        Button {
            savingLog = true
            Task {
                defer { savingLog = false }
                if await store.toggleFavorite(r.id) {
                    Haptics.select()
                    kitchen.say(favorite ? "Scoasă din favorite" : "Pusă la favorite")
                } else {
                    kitchen.say("Nu am putut actualiza favoritele.")
                }
            }
        } label: {
            Image(systemName: favorite ? "heart.fill" : "heart")
        }
        .disabled(savingLog)
        .accessibilityLabel(favorite ? "Scoate din favorite" : "Pune la favorite")
        moreMenu(r)
    }

    private func cookBar(_ r: Recipe) -> some View {
        Button { kitchen.cook(r, servings: servings) } label: {
            Label(cookLabel(r), systemImage: "frying.pan")
                .font(.ktButton)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Theme.onAccent)
                .background(Theme.accent, in: Capsule())
                .softShadow()
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("recipe.cook")
        .padding(.horizontal, FamilyLayout.gutter).padding(.vertical, 8)
        // The page fades out under the floating button instead of stopping at a bar.
        .background {
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .center)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var sections: some View {
        FamilySections(items: RecipeTab.allCases, selection: tab, label: { $0.label }) { tab = $0 }
    }

    private func header(_ r: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(r.title)
                .font(.ktTitle)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let time = RecipeTile.time(r) {
                HStack(spacing: 8) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    Text(time)
                }
                .font(.ktBodyEmphasis)
                .foregroundStyle(Theme.text)
            }
            RecipeAllergenLine(recipe: r)
            if !r.mine, let from = Self.from(r) {
                Text(from).font(.ktFootnote).foregroundStyle(Theme.muted)
            }
            if !r.hasPhoto && r.mine {
                Button { editing = r } label: {
                    Label("Adaugă o poză sau fă una cu AI", systemImage: "camera")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Right above the amounts it changes.
    @ViewBuilder private func portionsRow(_ r: Recipe) -> some View {
        if let base = r.servings, base > 0 {
            ServingsStepper(servings: servings ?? base) { value in
                servings = value
                listFailed = false
                if value >= 2 * base { trackBadge(.servings) }
            }
            .disabled(adding)
        }
    }

    /// "Gătită de 3 ori · acum 2 săptămâni", or nil when it was never cooked.
    static func cookedLine(_ cooked: [String], now: Date = Date()) -> String? {
        guard let last = cooked.max() else { return nil }
        let times = cooked.count == 1 ? "o dată" : "de " + cooked.count.ro("dată", "ori")
        return "Gătită \(times) · \(RecipeText.since(last, now: now))"
    }

    static func listLabel(left: Int) -> String {
        left == 0 ? "Ai toate ingredientele" : "Pune în listă (\(left))"
    }

    static func portions(_ n: Int) -> String { n == 1 ? "1 porție" : "\(n) porții" }

    static func from(_ r: Recipe) -> String? {
        if !r.mine { return "de la \(r.spaceName ?? "alt cont")" }
        return r.shared ? "din caietul nostru · partajată" : nil
    }

    private func cookLabel(_ r: Recipe) -> String {
        CookProgress.step(r.id) == nil ? "Începe să gătești" : "Continuă să gătești"
    }

    /// Only the owner can edit, publish or delete the recipe.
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
            Section {
                ShareLink(item: RecipeShare.text(r)) { Label("Trimite", systemImage: "square.and.arrow.up") }
                Button { planning = true } label: { Label("Pune în săptămână", systemImage: "calendar.badge.plus") }
                if let source = r.sourceUrl, let url = URL(string: source) {
                    Link(destination: url) { Label("Deschide sursa", systemImage: "safari") }
                }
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
        guard !adding else { return }
        let selection = ticked
        let count = servings
        adding = true
        listFailed = false
        Task {
            defer { adding = false }
            guard let added = await store.addToShopping(r, servings: count, excluding: selection) else {
                Haptics.warning()
                listFailed = true
                return
            }
            Haptics.success()
            let message = added == 0 ? "Sunt deja în listă" : added == 1 ? "Am pus un ingredient în listă" : "Am pus \(added) ingrediente în listă"
            kitchen.say(message)
        }
    }

    private func ingredients(_ r: Recipe) -> some View {
        let factor = RecipeText.servingFactor(base: r.servings, selected: servings)
        let left = RecipeText.shoppingIngredients(r.ingredients, excluding: ticked).count
        return VStack(alignment: .leading, spacing: 16) {
            RecipeDietNotice(recipe: r)
            portionsRow(r)
            if RecipeText.shoppingIngredients(r.ingredients).isEmpty {
                Text("Rețeta nu are ingrediente.").font(.ktCallout).foregroundStyle(Theme.muted)
            } else {
                ingredientRows(r, factor: factor).recipeSheet().disabled(adding)
                Text("Bifează ce ai deja acasă")
                    .font(.ktFootnote).foregroundStyle(Theme.muted)
                if listFailed {
                    Label("Nu am putut actualiza lista. Selecția ta s-a păstrat.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(Theme.danger)
                }
                Button { addToList(r) } label: {
                    if adding {
                        ProgressView("Se adaugă…")
                    } else {
                        Label(listFailed ? "Reîncearcă" : Self.listLabel(left: left),
                              systemImage: left == 0 ? "checkmark" : "basket")
                            .multilineTextAlignment(.center)
                    }
                }
                .buttonStyle(.ktSecondaryWide)
                .disabled(left == 0 || adding)
                .accessibilityIdentifier("recipe.shopping")
            }
            RecipeFactsView(recipe: r, servings: servings)
        }
    }

    private func ingredientRows(_ r: Recipe, factor: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(r.ingredients.enumerated()), id: \.offset) { i, raw in
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if RecipeText.isHeading(line) {
                    Text(String(line.dropLast())).font(.headline).foregroundStyle(Theme.text)
                        .padding(.top, 16).padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                } else if !line.isEmpty {
                    if i > 0, !RecipeText.isHeading(r.ingredients[i - 1]) { NotebookDivider(inset: 40) }
                    IngredientRow(text: RecipeText.scaleIngredient(line, factor: factor), ticked: ticked.contains(i)) {
                        Haptics.select()
                        listFailed = false
                        if ticked.contains(i) { ticked.remove(i) } else { ticked.insert(i) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func steps(_ r: Recipe) -> some View {
        if r.steps.isEmpty {
            Text("Rețeta nu are încă pași.").font(.ktCallout).foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(r.steps.enumerated()), id: \.offset) { i, step in
                    let isDone = done.contains(i)
                    Button {
                        Haptics.select()
                        if isDone { done.remove(i) } else { done.insert(i) }
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1)")
                                .font(.ktTitle3).monospacedDigit()
                                .foregroundStyle(isDone ? Theme.muted : Theme.accent)
                                .strikethrough(isDone, color: Theme.muted)
                                .frame(minWidth: 28, alignment: .leading)
                            VStack(alignment: .leading, spacing: 8) {
                                Text(step).font(.ktBody).foregroundStyle(isDone ? Theme.muted : Theme.text)
                                    .lineSpacing(4)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let key = r.stepPhoto(i) {
                                    RecipePhoto(recipe: r, key: key, cornerRadius: 12).frame(height: 180)
                                }
                            }
                            .padding(.top, 4)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8).padding(.horizontal, 4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pasul \(i + 1). \(step)")
                    .accessibilityAddTraits(isDone ? .isSelected : [])
                }
            }
            .recipeSheet()
        }
    }

    private func notes(_ r: Recipe) -> some View {
        let family = Array((store.log(r.id)?.notes ?? []).reversed())
        return VStack(alignment: .leading, spacing: 16) {
            if store.phase == .loaded {
                FamilyLoadNotice(state: store.logState, subject: "istoricul și notele familiei") { await store.refresh() }
                    .disabled(savingLog)
            }
            if let line = Self.cookedLine(store.log(r.id)?.cooked ?? []) {
                Label(line, systemImage: "frying.pan").font(.ktCallout).foregroundStyle(Theme.muted)
            }
            if let text = r.notes, !text.isEmpty {
                Text(text).font(.ktBody).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            FamilyLayout.row(size) {
                Text("Notele noastre").font(.ktTitle2).foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !writing {
                    Button("Adaugă o notă") { writing = true }
                        .font(.headline).frame(minHeight: 44)
                        .disabled(savingLog)
                }
            }
            if writing {
                noteEditor(r)
            } else if family.isEmpty && store.logState == .ready {
                Text("Ce ați schimba data viitoare?").font(.ktCallout).foregroundStyle(Theme.muted)
            }
            ForEach(Array(family.enumerated()), id: \.offset) { _, note in
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.text).font(.ktBody).foregroundStyle(Theme.text)
                    FamilyLayout.row(size) {
                        Text([note.by, RecipeText.since(note.day)].compactMap { $0 }.joined(separator: " · "))
                            .font(.ktFootnote).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Șterge", role: .destructive) {
                            savingLog = true
                            Task {
                                defer { savingLog = false }
                                if !(await store.removeNote(r.id, note)) { kitchen.say("Nu am putut șterge nota.") }
                            }
                        }
                        .disabled(savingLog)
                        .frame(minHeight: 44)
                        .accessibilityLabel("Șterge nota")
                        .accessibilityValue(note.text)
                    }
                }
                .ktCard()
            }
            if let source = r.sourceUrl, let url = URL(string: source) {
                Link("Sursa originală", destination: url).font(.ktBodyEmphasis).frame(minHeight: 44)
            }
        }
    }

    private func noteEditor(_ r: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notă pentru data viitoare").font(.headline)
            TextField("De exemplu, mai puțină sare", text: $noteText, axis: .vertical)
                .accessibilityLabel("Notă pentru data viitoare")
                .lineLimit(2...6)
                .font(.ktBody)
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.border))
            if noteFailed {
                Text("Nu am putut salva nota. Încearcă din nou.").foregroundStyle(Theme.danger)
            }
            FamilyLayout.row(size) {
                Button("Salvează") {
                    savingLog = true
                    noteFailed = false
                    Task {
                        defer { savingLog = false }
                        if await store.addNote(r.id, text: noteText) {
                            noteText = ""
                            writing = false
                        } else {
                            noteFailed = true
                        }
                    }
                }
                .buttonStyle(.ktPrimary)
                .disabled(noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Renunță") {
                    writing = false
                    noteText = ""
                    noteFailed = false
                }
                .buttonStyle(.ktSecondary)
            }
        }
        .disabled(savingLog)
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

/// The web's chef hat on "Începe să gătești" (24-point grid).
struct ChefHat: Shape {
    func path(in rect: CGRect) -> Path {
        let k = rect.width / 24
        var p = Path()
        p.move(to: CGPoint(x: 7, y: 14.5))
        p.addCurve(to: CGPoint(x: 3.34, y: 10.77), control1: CGPoint(x: 5.03, y: 14.34), control2: CGPoint(x: 3.46, y: 12.74))
        p.addCurve(to: CGPoint(x: 6.5, y: 6.6), control1: CGPoint(x: 3.21, y: 8.79), control2: CGPoint(x: 4.57, y: 7.01))
        p.addCurve(to: CGPoint(x: 12, y: 1.1), control1: CGPoint(x: 6.5, y: 3.58), control2: CGPoint(x: 8.98, y: 1.1))
        p.addCurve(to: CGPoint(x: 17.5, y: 6.6), control1: CGPoint(x: 15.02, y: 1.1), control2: CGPoint(x: 17.5, y: 3.58))
        p.addCurve(to: CGPoint(x: 20.66, y: 10.77), control1: CGPoint(x: 19.43, y: 7.01), control2: CGPoint(x: 20.79, y: 8.79))
        p.addCurve(to: CGPoint(x: 17, y: 14.5), control1: CGPoint(x: 20.54, y: 12.74), control2: CGPoint(x: 18.97, y: 14.34))
        p.addLine(to: CGPoint(x: 17, y: 19))
        p.addLine(to: CGPoint(x: 7, y: 19))
        p.closeSubpath()
        p.move(to: CGPoint(x: 7, y: 16.5))
        p.addLine(to: CGPoint(x: 17, y: 16.5))
        return p.applying(CGAffineTransform(scaleX: k, y: k).translatedBy(x: rect.minX / k, y: rect.minY / k))
    }
}

/// A small press, like the web's `:active { transform: scale(.97) }`.
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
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

/// A small rounded label: "1 h 30", "Ciorbe și supe", "Partajată".
struct Pill: View {
    let text: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.footnote.weight(.semibold)) }
            Text(text)
        }
        .font(.system(.footnote, weight: .semibold))
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(Capsule().fill(Theme.ink.opacity(0.12)))
    }
}

private extension View {
    /// The light sheet under the ingredients and the steps, so the drawn paper stays off the text.
    func recipeSheet() -> some View {
        self.padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
            .softShadow()
    }
}

/// "4 porții" on the left and − + on the right, above the ingredients.
struct ServingsStepper: View {
    let servings: Int
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(RecipeDetailView.portions(servings))
                .font(.ktTitle3).foregroundStyle(Theme.text)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(servings)))
                .animation(.snappy(duration: 0.25), value: servings)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                button("minus", label: "Mai puține porții", enabled: servings > 1) { change(servings - 1) }
                Rectangle().fill(Theme.border).frame(width: 1, height: 24).accessibilityHidden(true)
                button("plus", label: "Mai multe porții", enabled: servings < 50) { change(servings + 1) }
            }
            .background(Theme.surface2, in: Capsule())
        }
    }

    private func button(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityValue(RecipeDetailView.portions(servings))
    }
}

/// A single accessible line, even when the amount wraps below the name.
struct IngredientLabel: View {
    let text: String
    var ticked = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let parts = RecipeText.ingredientColumns(text)
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                              : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        layout {
            Text(parts.name)
                .font(.ktBody)
                .strikethrough(ticked)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let amount = parts.amount {
                Text(amount)
                    .font(.ktBodyEmphasis)
                    .monospacedDigit()
                    .multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(ticked ? Theme.muted : Theme.text)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

struct IngredientRow: View {
    let text: String
    let ticked: Bool
    var hint = "Bifează dacă ai deja acest ingredient acasă."
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 16) {
                Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(ticked ? Theme.accent : Theme.muted)
                    .frame(width: 24)
                IngredientLabel(text: text, ticked: ticked)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityAddTraits(ticked ? .isSelected : [])
        .accessibilityHint(hint)
    }
}

extension Recipe {
    /// The family note for the sticky note: the first line of the notes, or who it came from.
    var stickyNote: String? {
        let first = (notes ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        if let first { return first.count > 70 ? String(first.prefix(68)) + "…" : first }
        if !mine, let name = spaceName { return "de la \(name)" }
        return nil
    }
}

/// iOS 26 lays a paper-coloured haze over the top of a scroll view. Over the photo it lightens the
/// dark gradient, so the clock turned black on a dark picture; without it iOS picks white.
struct ClearTopEdge: ViewModifier {
    let clear: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(clear, for: .top)
        } else {
            content
        }
    }
}
