import SwiftUI

struct PrefsView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(\.profileNight) private var night
    @Environment(\.dynamicTypeSize) private var size
    @State private var addingTool = false
    @State private var newTool = ""
    @FocusState private var writingTool: Bool
    @State private var editingRule: DietRule?
    @State private var preview = VoicePreview()
    @State private var makingCookbook = false

    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var choices: AnyLayout {
        size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                 : AnyLayout(FlowLayout(spacing: 8))
    }

    var body: some View {
        ProfilePage(title: "Preferințe") {
            tools
            diet
            VoicePreferences(preview: preview)
            Section {
                Button { preview.stop(); makingCookbook = true } label: {
                    FamilyShortcut(palette: palette, icon: "book.closed", title: "Caietul de rețete",
                                   subtitle: "Toate rețetele sau doar favoritele, într-un PDF A5 sau A4.")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("Caietul de rețete")
            }
            .profileRows(night)
        }
        .scrollDismissesKeyboard(.interactively)
        .task { await profile.loadVoices() }
        .onDisappear { preview.stop() }
        .sheet(item: $editingRule) { rule in DietRuleSheet(rule: rule) }
        .sheet(isPresented: $makingCookbook) { CookbookSheet() }
    }

    private var tools: some View {
        let selected = profile.settings.kitchenTools
        return Section {
            choices {
                ForEach(KitchenTools.choices(including: selected), id: \.self) { tool in
                    FamilyFilter(palette: palette, title: tool, selected: selected.contains(tool)) {
                        toggleTool(tool)
                    }
                    .accessibilityLabel(tool)
                }
                if !addingTool {
                    Button { startTool() } label: {
                        Label("Alt aparat", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: FamilyLayout.target)
                            .padding(.horizontal, 16)
                            .foregroundStyle(palette.accent)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("prefs.addTool")
                }
            }
            .padding(.vertical, 8)
            if addingTool { toolField }
        } header: {
            heading("Bucătăria mea", icon: "frying.pan")
        } footer: {
            Text("Alege aparatele pe care le ai. Aragazul, cuptorul și oalele sunt deja incluse.")
                .foregroundStyle(palette.muted)
        }
        .profileRows(night)
    }

    /// Another appliance is written in the list itself, under the ones to choose from.
    private var toolField: some View {
        HStack(spacing: 8) {
            TextField("De exemplu, wok electric", text: $newTool)
                .font(.ktBody).foregroundStyle(palette.ink)
                .submitLabel(.done)
                .focused($writingTool)
                .onSubmit(addTool)
                .frame(minHeight: FamilyLayout.target)
                .accessibilityLabel("Alt aparat")
                .accessibilityIdentifier("prefs.tool")
            Button(newTool.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Renunță" : "Adaugă", action: addTool)
                .font(.headline).foregroundStyle(palette.accent)
                .buttonStyle(.borderless)
                .frame(minHeight: FamilyLayout.target)
        }
    }

    private var diet: some View {
        let rules = profile.settings.diet.avoid
        return Section {
            choices {
                ForEach(Diet.items, id: \.key) { item in
                    let existing = rules.first { $0.key == item.key }
                    FamilyFilter(palette: palette, title: item.label, selected: existing != nil) {
                        if let existing { edit(existing) }
                        else {
                            Haptics.select()
                            withAnimation(.snappy(duration: 0.28)) {
                                profile.update { settings in
                                    guard !settings.diet.avoid.contains(where: { $0.key == item.key }) else { return }
                                    settings.diet.avoid.append(DietRule(key: item.key, strict: false))
                                }
                            }
                        }
                    }
                    .accessibilityLabel(item.label)
                    .accessibilityHint(existing == nil ? "Adaugă la alimentele de evitat" : "Editează sau scoate de pe listă")
                }
            }
            .padding(.vertical, 8)
            ForEach(rules) { rule in
                Button { edit(rule) } label: {
                    FamilyShortcut(palette: palette, icon: rule.strict ? "exclamationmark.triangle" : "minus.circle",
                                   title: Diet.label(rule.key), subtitle: rule.summary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("prefs.rule." + rule.key)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Ce nu ne place").font(.ktBodyEmphasis).foregroundStyle(palette.ink)
                    .accessibilityHidden(true)
                TextField("De exemplu, ciuperci sau ficat", text: Binding(
                    get: { profile.settings.diet.dislikes },
                    set: { value in profile.update { $0.diet.dislikes = value } }
                ))
                .font(.ktCallout)
                .foregroundStyle(palette.ink)
                .submitLabel(.done)
                .frame(minHeight: FamilyLayout.target)
                .accessibilityLabel("Ce nu ne place")
                .accessibilityIdentifier("prefs.dislikes")
            }
        } header: {
            heading("Alimente de evitat", icon: "leaf")
        } footer: {
            Text("Atinge un aliment selectat pentru a preciza dacă este o alergie și pentru cine se aplică.")
                .foregroundStyle(palette.muted)
        }
        .profileRows(night)
    }

    private func heading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon).textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func edit(_ rule: DietRule) {
        preview.stop()
        editingRule = rule
    }

    private func toggleTool(_ tool: String) {
        Haptics.select()
        profile.update { s in
            if s.kitchenTools.contains(tool) { s.kitchenTools.removeAll { $0 == tool } } else { s.kitchenTools.append(tool) }
        }
    }

    private func startTool() {
        newTool = ""
        withAnimation(.snappy(duration: 0.28)) { addingTool = true }
        writingTool = true
    }

    /// Adds what was written; an empty field only closes.
    private func addTool() {
        let tool = newTool.trimmingCharacters(in: .whitespacesAndNewlines)
        writingTool = false
        withAnimation(.snappy(duration: 0.28)) {
            addingTool = false
            guard !tool.isEmpty else { return }
            profile.update { s in if !s.kitchenTools.contains(tool) { s.kitchenTools.append(tool) } }
        }
        newTool = ""
    }
}

extension DietRule: Identifiable {
    var id: String { key }
    var summary: String {
        let name = who?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [strict ? "Alergie" : "Evităm", name.isEmpty ? "toată familia" : name].joined(separator: " · ")
    }
}

private struct DietRuleSheet: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.profileNight) private var night
    @State private var draft: DietRule
    @State private var confirmRemove = false

    init(rule: DietRule) { _draft = State(initialValue: rule) }
    private var palette: FamilyPalette { night ? .stories : .kitchen }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    FamilySections(palette: palette, items: [false, true], selection: draft.strict,
                                   label: { $0 ? "Alergie" : "Evităm" }) { draft.strict = $0 }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Pentru cine").font(.ktBodyEmphasis).accessibilityHidden(true)
                        TextField("Toată familia", text: Binding(
                            get: { draft.who ?? "" }, set: { draft.who = $0 }
                        ))
                        .frame(minHeight: FamilyLayout.target)
                        .submitLabel(.done)
                        .accessibilityLabel("Pentru cine")
                        .accessibilityIdentifier("diet.who")
                    }
                    .foregroundStyle(palette.ink)
                } footer: {
                    Text("Lasă numele necompletat dacă regula se aplică întregii familii.")
                        .foregroundStyle(palette.muted)
                }
                .profileRows(night)

                Section {
                    Button("Scoate de pe listă", role: .destructive) { confirmRemove = true }
                        .frame(minHeight: FamilyLayout.target)
                }
                .profileRows(night)
            }
            .ktProfileList(night: night)
            .navigationTitle(Diet.label(draft.key))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Gata") { save() } }
            }
            .confirmationDialog("Scoți „\(Diet.label(draft.key))” de pe listă?", isPresented: $confirmRemove,
                                titleVisibility: .visible) {
                Button("Scoate alimentul", role: .destructive) {
                    profile.update { $0.diet.avoid.removeAll { $0.key == draft.key } }
                    dismiss()
                }
                Button("Renunță", role: .cancel) {}
            }
        }
        .tint(palette.accent)
        .presentationDragIndicator(.visible)
    }

    private func save() {
        profile.update { $0.diet.replace(draft) }
        dismiss()
    }
}
