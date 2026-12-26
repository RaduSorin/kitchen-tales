import Accessibility
import SwiftUI

/// Editing looks like the finished recipe: the photo edge to edge, the name written right under it,
/// then the four parts. The save button floats at the bottom.
struct RecipeEditorView: View {
    @Bindable var draft: RecipeDraft
    let onClose: (Recipe?) -> Void
    @Environment(RecipeStore.self) private var store
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @State private var leaving = false
    @State private var pickingPhoto = false
    @State private var pickingStepPhoto = false
    @State private var stepForPhoto: UUID?
    @State private var newCategory = false
    @State private var categoryText = ""
    @FocusState private var focus: Field?
    /// The page moved past the photo: the bar gets its ground and the name.
    @State private var scrolled = false
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Field: Hashable { case title, minutes, source, ingredients, notes }

    // In steps, not one chain: Xcode 26.3 gives up on type-checking the whole page at once.
    var body: some View {
        barred
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
        .keyboardDoneButton()
        .recipePhotoSource(isPresented: $pickingPhoto, title: photoLabel) { images in
            if let image = images.first { draft.pickPhoto(image) }
        }
        .recipePhotoSource(isPresented: $pickingStepPhoto, title: "Poza pasului") { images in
            if let image = images.first, let id = stepForPhoto, let i = draft.steps.firstIndex(where: { $0.id == id }) {
                draft.steps[i].photo = image
            }
        }
        .alert("Renunți la modificări?", isPresented: $leaving) {
            Button("Continuă editarea", role: .cancel) {}
            Button("Renunță la modificări", role: .destructive) { close() }
        } message: {
            Text("Ce ai schimbat la rețetă nu e salvat. Dacă pleci acum, se pierde.")
        }
        .alert("Categorie", isPresented: $newCategory) {
            TextField("Categorie", text: $categoryText)
            Button("Renunță", role: .cancel) {}
            Button("Gata") { draft.recipe.category = categoryText.trimmingCharacters(in: .whitespaces) }
        }
    }

    private var barred: some View {
        let clearBar = hasPhoto && !scrolled
        let title = draft.isNew ? "Rețetă nouă" : "Editează rețeta"
        return page
        .modifier(ClearTopEdge(clear: clearBar))
        .paperGround()
        .navigationTitle(scrolled || !hasPhoto ? title : "")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditorBackButton(action: back) }
            ToolbarItem(placement: .topBarTrailing) { photoMenu }
        }
        .toolbarBackground(scrolled ? .visible : .hidden, for: .navigationBar)
        .toolbarColorScheme(clearBar ? .dark : nil, for: .navigationBar)
        .tint(clearBar ? Color.white : Theme.accent)
        .disabled(draft.saving)
    }

    private var page: some View {
        let limit: CGFloat = EditorPicture.height(photo: hasPhoto) - 130
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    written(proxy).familyPanel(.kitchen)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .ignoresSafeArea(edges: .top)
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y + $0.contentInsets.top > limit
            } action: { _, now in scrolled = now }
        }
    }

    private func written(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            head
            tabs
            switch draft.tab {
            case .details: details
            case .ingredients: ingredients
            case .steps: stepsPanel(proxy)
            case .notes: notes
            }
        }
        .tint(Theme.accent)
    }

    private var bottom: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !draft.error.isEmpty {
                Text(draft.error).font(.ktCallout).foregroundStyle(Theme.danger)
                    .padding(.horizontal, FamilyLayout.gutter)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.background)
            }
            if let gone = draft.removed { StepUndoBar(draft: draft, gone: gone) }
            footer.hiddenWhileTyping()
        }
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.9), value: draft.removed)
        .disabled(draft.saving)
    }

    private var hasPhoto: Bool { draft.photo != nil || draft.recipe.hasPhoto }
    private var photoLabel: String { hasPhoto ? "Schimbă poza" : "Adaugă o poză" }

    private func back() {
        if draft.dirty { leaving = true } else { close() }
    }

    private func close() {
        draft.discard()
        onClose(nil)
    }

    // MARK: Photo and name

    private var photoMenu: some View {
        Menu {
            Button { pickingPhoto = true } label: { Label(photoLabel, systemImage: "photo") }
            if draft.recipe.title.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Scrie numele rețetei și îți putem desena și o poză cu AI.")
            } else {
                Button { draft.makeAiPhoto() } label: { Label(hasPhoto ? "Altă poză AI" : "Poză AI", systemImage: "sparkles") }
                    .disabled(draft.aiBusy)
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("Opțiuni pentru poză")
    }

    private var hero: some View {
        Button { pickingPhoto = true } label: {
            picture
                .frame(maxWidth: .infinity)
                .frame(height: EditorPicture.height(photo: hasPhoto))
                .clipped()
                .overlay {
                    if hasPhoto { LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .center) }
                }
                .overlay(alignment: .bottomTrailing) {
                    pictureBadge
                        .padding(.trailing, FamilyLayout.gutter)
                        .padding(.bottom, FamilyLayout.overlap + 16)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.9), value: hasPhoto)
        .accessibilityLabel(photoLabel)
    }

    @ViewBuilder private var picture: some View {
        if let image = draft.photo {
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
        } else if let key = draft.recipe.photoKey {
            if let original = draft.original, key == original.photoKey {
                RecipePhoto(recipe: original, cornerRadius: 0)
            } else {
                StoredPhoto(key: key)
            }
        } else if let demo = draft.recipe.demoPhoto, let image = DemoPhotos.image(demo) {
            Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
        } else {
            RecipeLabel(category: draft.recipe.category)
        }
    }

    private var pictureBadge: some View {
        HStack(spacing: 8) {
            if draft.aiBusy {
                ProgressView().tint(Theme.accent).controlSize(.small)
                Text("Generez o poză…")
            } else {
                Image(systemName: "camera")
                Text(photoLabel)
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .background(.regularMaterial, in: Capsule())
    }

    /// The name, written where the finished recipe shows it.
    private var head: some View {
        let title = Binding(get: { draft.recipe.title }, set: { draft.recipe.title = Self.oneLine($0) })
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Numele rețetei", text: title, prompt: Text("Numele rețetei").foregroundStyle(Theme.muted), axis: .vertical)
                .font(.ktTitle)
                .accessibilityLabel("Numele rețetei")
                .onChange(of: draft.recipe.title) {
                    if draft.error == RecipeDraft.missingTitle { draft.error = "" }
                }
                .foregroundStyle(Theme.text)
                .focused($focus, equals: .title)
                .submitLabel(.done)
                .onSubmit { focus = nil }
                .frame(minHeight: 44)
            if let found = draft.found {
                Text(found).font(.ktCallout).foregroundStyle(Theme.accent)
            }
        }
    }

    /// Return in the name is not a new line.
    private static func oneLine(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s*\n\s*"#, with: " ", options: .regularExpression)
    }

    private var tabs: some View {
        FamilySections(items: RecipeDraft.Tab.allCases, selection: draft.tab, label: { $0.rawValue }) { item in
            focus = nil
            draft.typingStep = nil
            draft.tab = item
        }
    }

    private var details: some View {
        VStack(spacing: 0) {
            Menu {
                ForEach(categoryChoices, id: \.self) { c in
                    Button { draft.recipe.category = c } label: {
                        if c == draft.recipe.category { Label(c, systemImage: "checkmark") } else { Text(c) }
                    }
                }
                Divider()
                Button("Altă categorie…") { categoryText = draft.recipe.category; newCategory = true }
                if !draft.recipe.category.isEmpty {
                    Button("Fără categorie", role: .destructive) { draft.recipe.category = "" }
                }
            } label: {
                row("Categorie") {
                    Text(draft.recipe.category.isEmpty ? "alege" : draft.recipe.category)
                        .foregroundStyle(draft.recipe.category.isEmpty ? Theme.muted : Theme.text)
                        .fontWeight(draft.recipe.category.isEmpty ? .regular : .semibold)
                    chevron
                }
            }
            rowDivider
            row("Porții") {
                Text(draft.recipe.servings.map(String.init) ?? "–").fontWeight(.semibold).foregroundStyle(Theme.text).monospacedDigit()
                    .padding(.trailing, 8)
                smallStep("minus", "Mai puține porții", enabled: (draft.recipe.servings ?? 0) > 1) {
                    draft.recipe.servings = max(1, (draft.recipe.servings ?? 1) - 1)
                }
                smallStep("plus", "Mai multe porții", enabled: true, gold: true) {
                    draft.recipe.servings = (draft.recipe.servings ?? 0) + 1
                }
            }
            rowDivider
            row("Timp") {
                TextField("–", text: Binding(get: { draft.recipe.minutes.map(String.init) ?? "" },
                                             set: { draft.recipe.minutes = Int($0.filter(\.isNumber)).flatMap { $0 > 0 ? $0 : nil } }))
                    .keyboardType(.numberPad)
                    .accessibilityLabel("Durată în minute")
                    .multilineTextAlignment(.trailing)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.text)
                    .focused($focus, equals: .minutes)
                    .fixedSize()
                Text("min").fontWeight(.semibold).foregroundStyle(Theme.text)
                chevron
            }
            .contentShape(Rectangle())
            .onTapGesture { focus = .minutes }
            rowDivider
            row("Link sursă") {
                TextField("adaugă", text: Binding(get: { draft.recipe.sourceUrl ?? "" }, set: { draft.recipe.sourceUrl = $0.isEmpty ? nil : $0 }))
                    .keyboardType(.URL)
                    .accessibilityLabel("Link sursă")
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing)
                    .foregroundStyle(Theme.text)
                    .focused($focus, equals: .source)
                chevron
            }
            .contentShape(Rectangle())
            .onTapGesture { focus = .source }
        }
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface))
    }

    private var categoryChoices: [String] {
        var all = EditorText.categories
        for c in store.categoryNames where c != "Fără categorie" && !all.contains(c) { all.append(c) }
        if !draft.recipe.category.isEmpty && !all.contains(draft.recipe.category) { all.append(draft.recipe.category) }
        return all
    }

    private func row<Content: View>(_ label: String, @ViewBuilder _ value: () -> Content) -> some View {
        FamilyLayout.row(size) {
            Text(label).foregroundStyle(Theme.text)
            Spacer(minLength: 0)
            HStack(spacing: 8) { value() }
        }
        .padding(.vertical, 4)
        .font(.ktBody)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
    }

    private var rowDivider: some View { Rectangle().fill(Theme.border).frame(height: 0.5) }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted.opacity(0.7))
    }

    private func smallStep(_ symbol: String, _ label: String, enabled: Bool, gold: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold))
                .foregroundStyle(enabled ? (gold ? Theme.accent : Theme.text) : Theme.muted.opacity(0.4))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: Ingrediente

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 16) {
            MicField(label: "Ingrediente", text: $draft.ingredients, placeholder: "500 g carne tocată",
                     minHeight: CGFloat(max(10, EditorText.lines(draft.ingredients).count + 2)) * 24,
                     hint: "Spune câte un ingredient, cu o mică pauză între ele.",
                     asLines: EditorText.spokenIngredientLines, gold: false)
            EditorTip(title: "Cum scriu ingredientele?",
                      text: "Câte unul pe rând, cu cantitatea la început (de exemplu „500 g carne tocată”), ca să se poată recalcula porțiile.")
        }
    }

    // MARK: Note

    private var notes: some View {
        MicField(label: "Note", text: Binding(get: { draft.recipe.notes ?? "" }, set: { draft.recipe.notes = $0 }),
                 placeholder: "Ce vrei să ții minte despre rețetă", minHeight: 200, gold: false)
    }

    // MARK: Pași

    private func stepsPanel(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            StepList(draft: draft) { id in
                stepForPhoto = id
                pickingStepPhoto = true
            }
            FamilyLayout.row(size) {
                Button {
                    let id = draft.addStep()
                    focus = nil
                    draft.typingStep = id
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                } label: {
                    Label("Adaugă un pas", systemImage: "plus")
                        .font(.ktButton).foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                }
                .buttonStyle(.plain)
                StepDictateButton(draft: draft)
            }
            EditorTip(title: "Cum merg pașii?",
                      text: "Dacă scrii un timp („10 minute”), apare un cronometru când gătești. Poza unui pas apare pe tot ecranul. Atinge un ingredient evidențiat ca să-l schimbi sau selectează alt cuvânt ca să-l legi. Atinge un pas ca să-i vezi uneltele: poză, dictează, pas după și șterge. Trage de ⠿ ca să muți un pas.")
        }
    }

    // MARK: Salvează

    private var footer: some View {
        Button(draft.saving ? "Se salvează…" : "Salvează rețeta") {
            focus = nil
            draft.typingStep = nil
            Task {
                let name = profile.settings.spaceName ?? auth.account?.displayName
                if let saved = await draft.save(store: store, spaceName: name) {
                    onClose(saved)
                } else if draft.recipe.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    focus = .title
                }
            }
        }
        .buttonStyle(EditorBigButtonStyle())
        .disabled(draft.saving)
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.vertical, 8)
        .background { FamilyFade() }
    }
}

/// "Am șters pasul 2 · Anulează": five seconds to bring a deleted step back.
private struct StepUndoBar: View {
    let draft: RecipeDraft
    let gone: RecipeDraft.RemovedStep

    var body: some View {
        HStack(spacing: 16) {
            Text("Am șters pasul \(gone.index + 1)").font(.ktCallout).foregroundStyle(Theme.text)
            Spacer(minLength: 0)
            Button("Anulează") { Haptics.select(); withAnimation(.snappy) { draft.restoreStep() } }
                .font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .background(.regularMaterial, in: Capsule())
        .softShadow()
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.vertical, 8)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
        .task(id: gone) {
            AccessibilityNotification.Announcement("Am șters pasul \(gone.index + 1)").post()
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, draft.removed == gone { draft.removed = nil }
        }
    }
}

/// "Cum scriu ingredientele?": a small (i) line that opens to the tip.
struct EditorTip: View {
    let title: String
    let text: String
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                Label(title, systemImage: "info.circle")
                    .font(.ktFootnote).foregroundStyle(Theme.muted)
            }
            .buttonStyle(.plain)
            if open {
                Text(text).font(.ktFootnote).foregroundStyle(Theme.text.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// "Dictează un pas": fills the last empty step or starts a new one, live.
private struct StepDictateButton: View {
    let draft: RecipeDraft
    @State private var dictation = Dictation()
    @State private var target: UUID?

    var body: some View {
        Button {
            if dictation.busy { dictation.stop(); return }
            let id = draft.stepForDictation()
            target = id
            Task { await dictation.start { phrases, partial in
                let said = (phrases + [partial]).filter { !$0.isEmpty }.joined(separator: " ")
                if !said.isEmpty { draft.setStepText(id, said) }
            } }
        } label: {
            HStack(spacing: 8) {
                if dictation.state == .on {
                    RoundedRectangle(cornerRadius: 3).fill(Theme.onAccent).frame(width: 12, height: 12)
                    Text(MicButton.clock(dictation.seconds)).monospacedDigit()
                } else {
                    Image(systemName: "mic")
                }
            }
            .font(.ktButton)
            .foregroundStyle(dictation.busy ? Theme.onAccent : Theme.accent)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(dictation.busy ? Theme.danger : Theme.accent.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dictation.busy ? "Oprește dictarea" : "Dictează un pas")
        .onDisappear { dictation.stop() }
    }
}
