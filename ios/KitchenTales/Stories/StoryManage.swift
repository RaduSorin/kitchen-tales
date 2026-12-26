import SwiftUI

/// The name other accounts see on what we share ("De la Sorin").
@MainActor func mySpaceName(_ profile: ProfileStore, _ auth: AuthModel) -> String? {
    profile.settings.spaceName ?? auth.account?.displayName
}

// MARK: The story's ⋯ menu (player)

/// The player's ⋯, in the web's order: sharing, offline, cover, folder, text, voice, delete.
struct StoryMoreMenu: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @State private var moving = ["story-move", "story-move-new"].contains(LaunchOptions.screen)
    @State private var reading = LaunchOptions.screen == "story-text"
    @State private var confirmDelete = LaunchOptions.screen == "story-delete"
    @State private var covering = LaunchOptions.screen == "story-cover"
    @State private var revoicing = LaunchOptions.screen == "story-voice"
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        let s = store.story(story.id) ?? story
        let saved = store.offline.saved.contains(s.id)
        Menu {
            if s.mine {
                Section(s.shared ? "Povestea · partajată" : "Povestea · doar la noi") {
                    Button { share(s, !s.shared) } label: {
                        Label(s.shared ? "Oprește partajarea" : "Partajează cu toate conturile", systemImage: s.shared ? "person.2.slash" : "person.2")
                    }
                }
            } else {
                Section("De la \(s.spaceName ?? "alt cont"), doar ascultare") {}
            }
            Section {
                if saved {
                    Button { store.offline.remove([s.id]) } label: { Label("Șterge de pe dispozitiv", systemImage: "iphone.slash") }
                } else {
                    Button { Task { await store.offline.download(s, links: store.links) } } label: { Label("Descarcă", systemImage: "arrow.down.circle") }
                }
                if s.mine {
                    Button { covering = true } label: { Label("Coperta", systemImage: "photo") }
                    Button { moving = true } label: { Label("Mută în dosar", systemImage: "folder") }
                }
                Button { reading = true } label: { Label("Textul poveștii", systemImage: "text.alignleft") }
                if s.mine && (s.source == .generated || !(s.text ?? "").isEmpty) {
                    Button { revoicing = true } label: { Label("Recitește cu altă voce", systemImage: "waveform") }
                }
            }
            if s.mine {
                Section {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Șterge povestea", systemImage: "trash") }
                }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Mai multe")
        .disabled(busy)
        .confirmationDialog("Ștergi povestea?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Da, șterge", role: .destructive) { remove(s) }
            Button("Nu", role: .cancel) {}
        }
        .sheet(isPresented: $moving) { MoveToFolderSheet(story: s) }
        .sheet(isPresented: $reading) { StoryTextSheet(story: s) }
        .sheet(isPresented: $covering) { StoryCoverSheet(story: s) }
        .sheet(isPresented: $revoicing) { RenarrateSheet(story: s) }
        .alert("Nu a mers", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    private func share(_ s: Story, _ on: Bool) {
        Task {
            if await store.setShared(s.id, on, spaceName: mySpaceName(profile, auth)) { Haptics.success() }
            else { message = "Nu am putut schimba partajarea. Încearcă din nou." }
        }
    }

    private func remove(_ s: Story) {
        busy = true
        Task {
            do {
                if player.current?.id == s.id { player.close() }
                try await store.delete(s.id)
                Haptics.success()
            } catch {
                message = "Nu am putut șterge povestea. Verifică internetul și încearcă din nou."
            }
            busy = false
        }
    }
}

/// "Textul poveștii": the story as it was written.
struct StoryTextSheet: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text: String?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let text {
                        Text(text).font(.system(.body, design: .serif, weight: .semibold)).lineSpacing(6)
                    } else if loading {
                        ProgressView().tint(FamilyPalette.stories.accent).frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        Text("Povestea nu are text, e doar înregistrarea.").font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                    }
                }
                .foregroundStyle(FamilyPalette.stories.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .storyPaper()
            .navigationTitle("Textul poveștii")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gata") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task(id: story.id) {
            text = nil
            loading = true
            text = await store.text(of: story.id)
            loading = false
        }
    }
}

// MARK: Mută în dosar

/// Our folders to move a story into, a new one, or back to its own folder.
struct MoveToFolderSheet: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var adding = LaunchOptions.screen == "story-move-new"
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var naming: Bool

    var body: some View {
        let targets = StoryLibrary.groupFolders(store.allStories, rows: store.folderRows).filter { !$0.builtin && $0.mine }
        let own = StoryLibrary.sourceFolder[story.source] ?? "Fișierele mele"
        NavigationStack {
            List {
                Section {
                    Button { unfold() } label: {
                        row(icon: nil, symbol: "plus", name: "Dosar nou", note: nil, on: false, gold: true, turned: adding)
                    }
                    if adding { newFolder }
                }
                .listRowBackground(FamilyPalette.stories.surface)
                Section {
                    ForEach(targets) { f in
                        Button { move(to: f.name) } label: {
                            row(icon: f.icon, name: f.name, note: note(f), on: story.collection == f.name)
                        }
                    }
                    Button { move(to: nil) } label: { row(icon: nil, symbol: "house", name: own, note: nil, on: story.collection == nil) }
                } footer: {
                    if let error, !adding { Text(error).foregroundStyle(Theme.danger) }
                }
                .listRowBackground(FamilyPalette.stories.surface)
            }
            .disabled(busy)
            .scrollContentBackground(.hidden)
            .storyPaper()
            .navigationTitle("Mută în dosar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    /// The new folder's name, under its row; the other folders stay in sight.
    @ViewBuilder private var newFolder: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Numele dosarului", text: $name, prompt: Text("Muzică pentru copii"))
                .submitLabel(.done)
                .focused($naming)
                .onSubmit(addAndMove)
                .frame(minHeight: FamilyLayout.target)
            if let error { Text(error).font(.ktFootnote).foregroundStyle(Theme.danger) }
        }
        Button(busy ? "Se mută…" : "Creează și mută", action: addAndMove)
            .font(.headline)
            .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
            .foregroundStyle(FamilyPalette.stories.accent)
            .frame(maxWidth: .infinity, minHeight: FamilyLayout.target)
    }

    private func unfold() {
        error = nil
        withAnimation(.snappy(duration: 0.28)) { adding.toggle() }
        naming = adding
    }

    private func note(_ folder: StoryFolder) -> String {
        let count = folder.items.count == 1 ? "1 poveste" : "\(folder.items.count) povești"
        guard folder.shared != story.shared else { return count }
        return count + (folder.shared ? " · partajat cu toate conturile" : " · doar în spațiul nostru")
    }

    private func row(icon: String?, symbol: String = "folder", name: String, note: String?, on: Bool, gold: Bool = false,
                     turned: Bool = false) -> some View {
        HStack(spacing: 16) {
            Group { if let icon { Text(icon) } else { Image(systemName: symbol) } }
                .font(.system(size: 21))
                .rotationEffect(.degrees(turned ? 45 : 0))
                .foregroundStyle(FamilyPalette.stories.accent)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(icon == nil ? FamilyPalette.stories.secondarySurface : FamilyPalette.coverIvory))
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.ktBody).foregroundStyle(gold ? FamilyPalette.stories.accent : FamilyPalette.stories.ink)
                if let note { Text(note).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted) }
            }
            Spacer()
            if on { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(FamilyPalette.stories.accent) }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func move(to collection: String?) {
        busy = true
        error = nil
        Task {
            do {
                try await store.move(story.id, to: collection, spaceName: mySpaceName(profile, auth))
                Haptics.success()
                dismiss()
            } catch {
                self.error = "Nu am putut muta povestea. Încearcă din nou."
                busy = false
            }
        }
    }

    private func addAndMove() {
        let taken = StoryLibrary.groupFolders(store.allStories, rows: store.folderRows).map(\.name)
        if let problem = StoryLibrary.folderNameProblem(name, taken: taken) { error = problem; return }
        let clean = name.trimmingCharacters(in: .whitespaces)
        busy = true
        error = nil
        Task {
            do {
                // A folder made here keeps the story's sharing: a private story never becomes shared by a move.
                try await store.createFolder(clean, icon: StoryLibrary.folderIcons[0], shared: story.shared, spaceName: mySpaceName(profile, auth))
                try await store.move(story.id, to: clean, spaceName: mySpaceName(profile, auth))
                Haptics.success()
                dismiss()
            } catch {
                self.error = "Nu am putut muta povestea. Încearcă din nou."
                busy = false
            }
        }
    }
}

// MARK: Dosar nou / Editează dosarul

/// Make a new folder, or rename, change the icon of, or delete one of ours.
struct FolderSheet: View {
    /// The folder being edited; nil makes a new one.
    let folder: StoryFolder?
    var onDeleted: () -> Void = {}
    var onRenamed: (String) -> Void = { _ in }
    @Environment(StoryStore.self) private var store
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var icon: String?
    @State private var busy = false
    @State private var confirm = LaunchOptions.screen == "folder-delete"
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        let changed = folder == nil || name.trimmingCharacters(in: .whitespaces) != folder?.name || icon != folder?.icon
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Numele dosarului").font(.system(.footnote, weight: .semibold)).foregroundStyle(FamilyPalette.stories.muted)
                    TextField("Numele dosarului", text: $name, prompt: Text("Muzică pentru copii"))
                        .font(.ktBody)
                        .padding(.horizontal, 16).frame(minHeight: 52)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(FamilyPalette.stories.secondarySurface))
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .onChange(of: name) { error = nil }
                        .padding(.bottom, 8)
                    Text("Iconiță").font(.system(.footnote, weight: .semibold)).foregroundStyle(FamilyPalette.stories.muted)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
                        ForEach(StoryLibrary.folderIcons, id: \.self) { x in
                            Button { Haptics.select(); icon = x == icon ? nil : x } label: {
                                Text(x).font(.system(size: 26))
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(x == icon ? FamilyPalette.stories.accent.opacity(0.2) : FamilyPalette.stories.secondarySurface))
                                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(FamilyPalette.stories.accent, lineWidth: x == icon ? 2 : 0))
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityAddTraits(x == icon ? .isSelected : [])
                        }
                    }
                    .padding(.bottom, 16)
                    if let error { Text(error).font(.ktCallout).foregroundStyle(Theme.danger) }
                    Button(busy ? "Se salvează…" : folder == nil ? "Creează dosarul" : "Salvează", action: save)
                        .buttonStyle(StoryActionStyle())
                        .disabled(busy || !changed || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    if let folder { deletePart(folder) }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .storyPaper()
            .navigationTitle(folder == nil ? "Dosar nou" : "Editează dosarul")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() } } }
        }
        .presentationDetents([.large])
        .onAppear {
            name = folder?.name ?? ""
            icon = folder.map(\.icon) ?? StoryLibrary.folderIcons[0]
            if folder == nil && LaunchOptions.screen == nil { focused = true }
        }
    }

    static func opensAllFolders(deleting name: String, allowed: [String]) -> Bool {
        !allowed.isEmpty && allowed.allSatisfy { $0 == name }
    }

    @ViewBuilder private func deletePart(_ folder: StoryFolder) -> some View {
        if confirm {
            let opensAll = Self.opensAllFolders(deleting: folder.name, allowed: profile.settings.kidFolders)
            let n = folder.items.filter(\.mine).count
            let sources = Set(folder.items.filter(\.mine).map { StoryLibrary.sourceFolder[$0.source] ?? "" })
            let fallback = sources.count == 1 ? sources.first! : "dosarele lor de bază"
            VStack(alignment: .leading, spacing: 16) {
                Text(n == 0 ? "Dosarul dispare." : "Dosarul dispare, \(n == 1 ? "povestea rămâne" : "cele \(n) povești rămân") în \(fallback).")
                    .font(.ktCallout).foregroundStyle(FamilyPalette.stories.ink)
                if opensAll {
                    Label("Este singurul dosar permis în modul copil. Dacă îl ștergi, copilul va avea acces la toate dosarele, inclusiv la cele noi.",
                          systemImage: "exclamationmark.triangle")
                        .font(.headline).foregroundStyle(Theme.danger)
                }
                VStack(spacing: 8) {
                    Button(opensAll ? "Șterge și permite toate dosarele" : "Da, șterge dosarul", role: .destructive) {
                        remove(folder)
                    }
                    .font(.ktButton).foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: 16))
                    Button("Renunță la ștergere") { withAnimation(.snappy(duration: 0.28)) { confirm = false } }
                        .buttonStyle(StoryActionStyle(primary: false))
                }
                .disabled(busy)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.danger.opacity(0.08)))
            .padding(.top, 16)
        } else {
            Button("Șterge dosarul") { withAnimation(.snappy(duration: 0.28)) { confirm = true } }
                .font(.ktButton).foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.top, 16)
        }
    }

    private func save() {
        guard !busy else { return }
        let taken = StoryLibrary.groupFolders(store.allStories, rows: store.folderRows).map(\.name)
        if let problem = StoryLibrary.folderNameProblem(name, taken: taken, current: folder?.name) { error = problem; return }
        let clean = name.trimmingCharacters(in: .whitespaces)
        busy = true
        Task {
            do {
                if let folder {
                    try await store.saveFolder(folder, name: clean, icon: icon, spaceName: mySpaceName(profile, auth))
                    if clean != folder.name {
                        // The child's allowed folders follow the new name.
                        profile.update { s in s.kidFolders = s.kidFolders.map { $0 == folder.name ? clean : $0 } }
                        onRenamed(clean)
                    }
                } else {
                    try await store.createFolder(clean, icon: icon, spaceName: mySpaceName(profile, auth))
                }
                Haptics.success()
                dismiss()
            } catch {
                self.error = "Nu am putut salva dosarul. Încearcă din nou."
                busy = false
            }
        }
    }

    private func remove(_ folder: StoryFolder) {
        busy = true
        Task {
            do {
                try await store.deleteFolder(folder)
                profile.update { s in s.kidFolders.removeAll { $0 == folder.name } }
                Haptics.success()
                dismiss()
                onDeleted()
            } catch {
                self.error = "Nu am putut șterge dosarul. Încearcă din nou."
                busy = false
            }
        }
    }
}

/// The last card of Dosare: "Dosar nou · pentru povești sau muzică", gold dashed edge.
struct NewFolderCard: View {
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Dosar nou").font(.system(.headline, design: .serif, weight: .semibold)).foregroundStyle(FamilyPalette.stories.ink)
                Text("pentru povești sau muzică").font(.system(.footnote, weight: .semibold)).foregroundStyle(FamilyPalette.stories.muted)
            }
            Spacer()
            Image(systemName: "plus").font(.system(size: 28, weight: .light)).foregroundStyle(FamilyPalette.stories.muted)
                .frame(width: 60, height: 60)
        }
        .padding(.leading, 16)
        .padding(.trailing, 16)
        .frame(maxWidth: .infinity, minHeight: 96)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(FamilyPalette.stories.muted.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
        .contentShape(Rectangle())
    }
}
