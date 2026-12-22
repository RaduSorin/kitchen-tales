import SwiftUI

/// The recipe editor, full screen like the web page: "Rețetă nouă · De unde vine rețeta?" and
/// its four ways in, then the editor. `onClose` gets the saved recipe (nil: left without saving).
struct RecipeEditorScreen: View {
    @State private var draft: RecipeDraft
    let onClose: (Recipe?) -> Void

    init(recipe: Recipe?, server: RecipeServer?, startMode: RecipeDraft.Mode? = nil, onClose: @escaping (Recipe?) -> Void) {
        _draft = State(initialValue: RecipeDraft(recipe: recipe, server: server, startMode: startMode))
        self.onClose = onClose
    }

    var body: some View {
        Group {
            if draft.mode == .edit {
                RecipeEditorView(draft: draft, onClose: onClose)
                    .transition(.opacity)
            } else {
                NewRecipeWaysView(draft: draft, onClose: onClose)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: draft.mode == .edit)
        .interactiveDismissDisabled(draft.dirty)
        .task { DemoEditor.prepare(draft) }
    }
}

/// The pages before the editor: the ways in, "Din link sau text", "Din poză" and "Cu AI".
struct NewRecipeWaysView: View {
    @Bindable var draft: RecipeDraft
    let onClose: (Recipe?) -> Void
    @Environment(ProfileStore.self) private var profile
    @State private var pickingPages = false
    @State private var showsPrefs = false
    @FocusState private var focused: Bool

    /// Back sits in the system bar: with the keyboard up the page scrolls, and a button on the page
    /// would slide under the clock.
    var body: some View {
        NavigationStack {
            page
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: back) { Image(systemName: "chevron.left") }
                            .accessibilityLabel(draft.mode == .choose ? "Renunță" : "Alte variante")
                    }
                }
        }
    }

    private func back() {
        if draft.mode == .choose { onClose(nil) } else {
            withAnimation(.snappy) { draft.mode = .choose; draft.pages = []; draft.error = "" }
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageQuestion(kicker: "Rețetă nouă", title: title)
                    .padding(.bottom, 20)
                if !draft.importing.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView().tint(Theme.accent)
                        Text(draft.importing).font(.ktCallout).foregroundStyle(Theme.text)
                    }
                    .padding(.top, 12)
                } else {
                    switch draft.mode {
                    case .paste: pastePanel
                    case .photo: photoPanel
                    case .ai: if draft.aiKind == .fridge, let ideas = draft.ideas, !ideas.isEmpty { ideasPanel(ideas) } else { aiPanel }
                    default: ways
                    }
                }
                if !draft.error.isEmpty {
                    Text(draft.error).font(.ktCallout).foregroundStyle(Theme.danger).padding(.top, 14)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .ktKitchenBackground()
        .recipePhotoSource(isPresented: $pickingPages, title: "Pozele rețetei", max: EditorText.maxPages - draft.pages.count) { images in
            draft.addPages(images)
        }
        .sheet(isPresented: $showsPrefs) {
            NavigationStack {
                KitchenPrefsView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gata") { showsPrefs = false } } }
            }
        }
    }

    private var title: String {
        switch draft.mode {
        case .paste: "Din link sau text"
        case .photo: "Din poză"
        case .ai: "Cu AI"
        default: "De unde vine rețeta?"
        }
    }

    // MARK: The ways in (the imports most used first)

    private var ways: some View {
        VStack(alignment: .leading, spacing: 0) {
            pasteLink
            PageRule().padding(.top, 20)
            way(.link, "Din link sau text", "Scrii, lipești sau dictezi rețeta") { draft.mode = .paste }
            PageRule()
            way(.cam, "Din poză", "Din carte, din caiet sau un bilet, chiar pe mai multe pagini") { pickingPages = true }
            PageRule()
            way(.gen, "Cu AI", "Spui ce ai chef sau ce ai în frigider") { draft.mode = .ai }
            PageRule()
            way(.pen, "Scriu eu", "Titlu, ingrediente și pași") { draft.mode = .edit }
        }
    }

    /// The shortest way: a link copied from a site or a video goes in with one tap. The system's
    /// paste button reads the clipboard without the "permite lipirea" question.
    private var pasteLink: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ai copiat un link? Lipește-l și citim noi rețeta de pe site sau din videoclipul de pe TikTok, Instagram ori YouTube.")
                .font(.system(.body, design: .serif).italic())
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            PasteButton(payloadType: String.self) { found in
                if let first = found.first { pasted(first) }
            }
            .labelStyle(.titleAndIcon)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(Theme.action)
        }
    }

    /// A link starts the import right away; any other text opens on its page, to be checked first.
    private func pasted(_ text: String) {
        draft.paste = text
        draft.dictated = false
        withAnimation(.snappy) { draft.mode = .paste }
        if EditorText.asLink(text) != nil { draft.importText() }
    }

    private func way(_ art: AddArt.Kind, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            PageLinkRow(title: title, detail: detail) { AddArt(kind: art) }
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Din link sau text

    private var pastePanel: some View {
        let link = EditorText.asLink(draft.paste)
        let site = link.flatMap(EditorText.videoSite)
        return panel {
            Text("Un link sau textul rețetei").font(.ktTitle3).foregroundStyle(Theme.text)
            MicField(text: $draft.paste,
                     placeholder: "Lipește un link de pe un site, YouTube, TikTok sau Instagram.\n\nSau lipește, scrie ori dictează rețeta: ingredientele, cât și cum le gătești.",
                     minHeight: link != nil ? 90 : 180, onDictated: { draft.dictated = true }, focused: $focused)
            hint(site.map { "Videoclip de pe \($0): citim descrierea și, unde se poate, ce se spune în video." }
                 ?? (link != nil ? "Citim rețeta de pe pagină, cu poza ei."
                     : "Un link de pe un site sau dintr-un videoclip, o notiță copiată sau o rețetă dictată liber. Le aranjăm noi."))
            Button(link != nil ? "Importă" : "Completează rețeta") { focused = false; draft.importText() }
                .buttonStyle(.ktPrimaryWide)
                .disabled(draft.paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .padding(.top, 4)
        }
        .onAppear { if LaunchOptions.screen == nil { focused = true } }
    }

    // MARK: Din poză

    private var photoPanel: some View {
        panel {
            Text("Pozele rețetei, în ordine").font(.ktTitle3).foregroundStyle(Theme.text)
            if !draft.pages.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(Array(draft.pages.enumerated()), id: \.offset) { i, page in
                            Image(uiImage: page).resizable().scaledToFill()
                                .frame(width: 84, height: 112)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(alignment: .bottomLeading) {
                                    Text("\(i + 1)").font(.system(.caption, weight: .bold)).foregroundStyle(Theme.onAccent)
                                        .frame(width: 22, height: 22).background(Circle().fill(Theme.accent)).padding(6)
                                }
                                .overlay(alignment: .topTrailing) {
                                    Button { draft.pages.remove(at: i) } label: {
                                        Image(systemName: "xmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                                            .frame(width: 24, height: 24).background(Circle().fill(.black.opacity(0.6)))
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .offset(x: 5, y: -5)
                                    .accessibilityLabel("Scoate pagina \(i + 1)")
                                }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if draft.pages.count < EditorText.maxPages {
                Button { pickingPages = true } label: {
                    Label(draft.pages.isEmpty ? "Alege o poză" : "Încă o pagină", systemImage: "plus")
                }
                .buttonStyle(.ktSecondaryWide)
            }
            hint("Dacă rețeta e pe două pagini sau pe fața și spatele unui bilet, adaugă toate pozele: le citim împreună, ca o singură rețetă. Cel mult \(EditorText.maxPages).")
            Button("Citește rețeta") { draft.importPhotos() }
                .buttonStyle(.ktPrimaryWide)
                .disabled(draft.pages.isEmpty)
        }
    }

    // MARK: Cu AI

    private var aiPanel: some View {
        panel {
            Picker("Pornesc de la", selection: $draft.aiKind) {
                Text("Am chef de…").tag(RecipeDraft.AiKind.craving)
                Text("Am în frigider…").tag(RecipeDraft.AiKind.fridge)
            }
            .pickerStyle(.segmented)
            if draft.aiKind == .craving {
                MicField(text: $draft.idea, placeholder: "De exemplu: o ciorbă de pui rapidă, ceva cu dovlecei și brânză, un desert fără zahăr pentru copii",
                         minHeight: 104, focused: $focused)
            } else {
                MicField(text: $draft.fridge, placeholder: "De exemplu: piept de pui, 2 dovlecei, smântână, ouă, o ceapă, orez",
                         minHeight: 104, focused: $focused)
                hint("Sarea, piperul, uleiul, zahărul și făina le considerăm deja în casă.")
            }
            genOptions
            if draft.aiKind == .craving {
                Button("Scrie rețeta") { focused = false; draft.generate(tools: tools, diet: diet) }
                    .buttonStyle(.ktPrimaryWide)
                    .disabled(draft.idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                Button("Propune rețete") { focused = false; draft.suggest(tools: tools, diet: diet) }
                    .buttonStyle(.ktPrimaryWide)
                    .disabled(draft.fridge.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var kitchenTools: [String] { profile.settings.kitchenTools }
    private var tools: [String] { draft.tools(kitchenTools) }
    private var diet: String? { EditorText.hasDiet(profile.settings.diet) ? EditorText.dietText(profile.settings.diet) : nil }

    /// What the family doesn't eat, always in sight where recipes are written.
    @ViewBuilder private var dietRow: some View {
        let d = profile.settings.diet
        if EditorText.hasDiet(d) {
            Button { showsPrefs = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "shield").font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.accent)
                    Text(EditorText.dietRow(d)).font(.ktFootnote).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text("Schimbă").font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.accent)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var genOptions: some View {
        dietRow
        HStack {
            Text("Porții").font(.ktBody).foregroundStyle(Theme.text)
            Spacer()
            EditorStepper(value: draft.genServings, min: 1, max: 20) { draft.genServings = $0 }
        }
        Text("Aparate folosite").font(.ktTitle3).foregroundStyle(Theme.text).padding(.top, 6)
        if !kitchenTools.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(kitchenTools, id: \.self) { t in
                    PageChip(title: t, on: !draft.skipTools.contains(t)) { toggle(t) }
                }
            }
        }
        toolsNote
    }

    private func toggle(_ tool: String) {
        if draft.skipTools.contains(tool) { draft.skipTools.removeAll { $0 == tool } } else { draft.skipTools.append(tool) }
    }

    private var toolsNote: some View {
        VStack(alignment: .leading, spacing: 0) {
            hint(kitchenTools.isEmpty ? "Doar aragaz și cuptor." : "Atinge un aparat ca să nu fie folosit la această rețetă.")
            Button(kitchenTools.isEmpty ? "Adaugă aparatele tale" : "Schimbă lista") { showsPrefs = true }
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
    }

    // MARK: Ideile din frigider

    private func ideasPanel(_ ideas: [RecipeIdea]) -> some View {
        panel {
            Text("Alege ce gătești").font(.ktTitle2).foregroundStyle(Theme.text)
            dietRow
            ForEach(ideas) { x in
                PageRule()
                Button { draft.pick(x, tools: tools, diet: diet) } label: { idea(x) }
                    .buttonStyle(PressableStyle())
            }
            Button("Schimbă ingredientele") { draft.ideas = nil }.buttonStyle(.ktSecondaryWide)
            Button("Alte idei") { draft.suggest(tools: tools, diet: diet) }.buttonStyle(.ktSecondaryWide)
        }
    }

    private func idea(_ x: RecipeIdea) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(x.title).font(.system(.title3, design: .serif, weight: .semibold)).foregroundStyle(Theme.text)
            if let d = x.description { Text(d).font(.ktCallout).foregroundStyle(Theme.text.opacity(0.85)) }
            let meta = ([x.minutes.map(RecipeText.formatMinutes)].compactMap { $0 } + x.tools).joined(separator: " · ")
            if !meta.isEmpty { Text(meta).font(.ktFootnote).foregroundStyle(Theme.muted) }
            if !x.missing.isEmpty { Text("Îți mai trebuie: \(x.missing.joined(separator: ", "))").font(.ktFootnote).foregroundStyle(Theme.accent) }
            if diet != nil || x.kcal != nil {
                HStack(spacing: 6) {
                    if diet != nil { tag("potrivit pentru familie") }
                    if let k = x.kcal { tag("\(k) kcal / porție") }
                }
            }
            if !x.swaps.isEmpty { Text("În loc: \(x.swaps.joined(separator: "; "))").font(.ktFootnote).foregroundStyle(Theme.muted) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func tag(_ text: String) -> some View {
        Text(text).font(.system(.caption, weight: .semibold)).foregroundStyle(Theme.accent)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Theme.accent.opacity(0.14)))
    }

    // MARK: Parts

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) { content() }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.ktFootnote).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
    }
}

/// `-screen editor-…` screenshots: the editor opened on one page, with made-up content.
@MainActor enum DemoEditor {
    private static var done = false

    /// The launch screens that open the editor on a saved recipe.
    static let editingScreens: Set<String> = ["editor-edit", "editor-ingredients", "editor-steps"]

    static func prepare(_ draft: RecipeDraft) {
        guard !done, let screen = LaunchOptions.screen, screen.hasPrefix("editor-") else { return }
        done = true
        switch screen {
        case "editor-paste": draft.mode = .paste
        case "editor-ai": draft.mode = .ai
        case "editor-ideas":
            draft.mode = .ai
            draft.aiKind = .fridge
            draft.fridge = "piept de pui, 2 dovlecei, smântână, ouă, o ceapă"
            draft.ideas = [
                RecipeIdea(title: "Pui cu dovlecei la cuptor", description: "Bucăți de pui și dovlecei rumeniți, cu smântână și usturoi.",
                           tools: ["Cuptor"], missing: ["usturoi"], minutes: 45, kcal: 420),
                RecipeIdea(title: "Omletă cu dovlecel și ceapă", description: "Rapidă, pufoasă, bună la micul dejun sau seara.",
                           tools: ["Aragaz"], minutes: 15, kcal: 310, swaps: ["smântână în loc de lapte"]),
            ]
        case "editor-ingredients": draft.tab = .ingredients
        case "editor-steps":
            draft.tab = .steps
            draft.openStep = draft.steps.dropFirst().first?.id
        default: break
        }
    }
}
