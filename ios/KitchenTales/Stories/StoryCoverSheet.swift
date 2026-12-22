import PhotosUI
import SwiftUI

/// "Coperta" from the player's ⋯, like the web: the drawing (colours and emoji, saved with one
/// tap; a picture gives way to it), a photo from the phone, or a cover found by the title.
struct StoryCoverSheet: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var emoji: String?
    @State private var scene: Int?
    @State private var photo: PhotosPickerItem?
    @State private var found: [StoryStore.CoverCandidate]?
    @State private var searching = false
    @State private var busy = false
    @State private var drawingAI = false
    @State private var message: String?

    var body: some View {
        let s = store.story(story.id) ?? story
        let drawing = emoji != nil || scene != nil
        let preview: Story = {
            var p = s
            if drawing { p.emoji = emoji ?? s.emoji; p.scene = scene ?? s.scene ?? CoverScene.index(s.title); p.coverKey = nil }
            return p
        }()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if busy {
                        HStack(spacing: 10) { ProgressView().tint(FamilyPalette.stories.accent); Text("Salvez coperta…") }
                            .font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                            .frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        StoryCover(story: preview, cornerRadius: 18)
                            .frame(width: 150, height: 150)
                            .frame(maxWidth: .infinity)

                        label("Desen")
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(Array(CoverScene.all.enumerated()), id: \.offset) { i, sc in
                                    SceneTile(scene: sc, emoji: emoji ?? s.emoji,
                                              selected: (scene ?? (s.coverKey == nil ? s.scene ?? CoverScene.index(s.title) : -1)) == i) {
                                        scene = i
                                        if emoji == nil { emoji = s.emoji }
                                        Haptics.select()
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .scrollIndicators(.hidden)
                        .padding(.horizontal, -20)
                        ScrollView(.horizontal) {
                            HStack(spacing: 6) {
                                ForEach(FinishStoryView.emojis, id: \.self) { e in
                                    Button {
                                        emoji = e
                                        if scene == nil { scene = s.scene ?? CoverScene.index(s.title) }
                                        Haptics.select()
                                    } label: {
                                        Text(e).font(.system(size: 24)).frame(width: 44, height: 44)
                                            .background(Circle().fill((emoji ?? s.emoji) == e && drawing ? FamilyPalette.stories.accent.opacity(0.35) : .clear))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits((emoji ?? s.emoji) == e && drawing ? .isSelected : [])
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        .scrollIndicators(.hidden)
                        .padding(.horizontal, -20)
                        if drawing {
                            Button(s.coverKey != nil ? "Folosește desenul" : "Salvează coperta") { saveDrawing(s) }
                                .buttonStyle(StoryActionStyle())
                            if s.coverKey != nil {
                                Text("Poza de acum se șterge și rămâne desenul.").font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                            }
                        }

                        label("Poză")
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label("Alege o poză", systemImage: "photo")
                                .font(.system(.subheadline, weight: .bold))
                                .foregroundStyle(FamilyPalette.stories.ink)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(Capsule().fill(FamilyPalette.stories.secondarySurface))
                        }
                        if s.coverKey == nil { DrawCoverButton(busy: drawingAI) { drawWithAI(s) } }
                        search(s)
                    }
                    if let message {
                        Text(message).font(.ktFootnote).foregroundStyle(Theme.danger)
                    }
                }
                .padding(20)
            }
            .storyPaper()
            .navigationTitle("Coperta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() } } }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await usePhoto(item, s) }
        }
        .task { if s.coverKey != nil { await find(s) } }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.headline).accessibilityAddTraits(.isHeader)
            .foregroundStyle(FamilyPalette.stories.accent)
            .padding(.top, 8)
    }

    @ViewBuilder private func search(_ s: Story) -> some View {
        if let found {
            if found.isEmpty {
                Text("Nu am găsit coperți pentru „\(s.title)”.").font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
            } else {
                Text("Găsite după titlu").font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(found) { c in
                        Button { useFound(c, s) } label: {
                            AsyncImage(url: URL(string: c.url)) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                FamilyPalette.stories.secondarySurface
                            }
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(c.label ?? "Copertă găsită")
                    }
                }
            }
        } else {
            Button { Task { await find(s) } } label: {
                HStack(spacing: 8) {
                    if searching { ProgressView().controlSize(.small) } else { Image(systemName: "magnifyingglass") }
                    Text("Caută coperta după titlu")
                }
                .font(.system(.subheadline, weight: .bold))
                .foregroundStyle(FamilyPalette.stories.accent)
            }
            .frame(minHeight: 44)
            .disabled(searching)
        }
    }

    private func find(_ s: Story) async {
        message = nil
        searching = true
        defer { searching = false }
        do { found = try await store.findCovers(s.title) } catch { message = "Nu am putut căuta coperți. Verifică internetul." }
    }

    private func done() {
        Haptics.success()
        dismiss()
    }

    private func saveDrawing(_ s: Story) {
        busy = true
        Task {
            do {
                try await store.setDrawing(s.id, emoji: emoji ?? s.emoji, scene: scene ?? s.scene ?? CoverScene.index(s.title), dropPicture: s.coverKey != nil)
                done()
            } catch { message = "Nu am putut schimba coperta. Încearcă din nou." }
            busy = false
        }
    }

    private func useFound(_ c: StoryStore.CoverCandidate, _ s: Story) {
        busy = true
        Task {
            do {
                let key = try await store.saveFoundCover(c.url)
                try await store.setCover(s.id, coverKey: key)
                done()
            } catch { message = "Nu am putut schimba coperta. Încearcă din nou." }
            busy = false
        }
    }

    /// Only for a story without a cover picture; the sheet can be closed while it is drawn.
    private func drawWithAI(_ s: Story) {
        guard let creator = store.creator(account: auth.account) else {
            message = "Coperta se poate desena doar cu internet și cont."
            return
        }
        drawingAI = true
        message = nil
        Task {
            defer { drawingAI = false }
            do {
                let text = await store.text(of: s.id)
                let key = try await creator.drawCover(title: s.title, text: text)
                try await store.setDrawnByAI(s.id, coverKey: key)
                done()
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "Nu am putut desena coperta. Încearcă din nou."
            }
        }
    }

    private func usePhoto(_ item: PhotosPickerItem, _ s: Story) async {
        defer { photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            message = "Nu am putut deschide poza. Alege alta sau încearcă din nou."
            return
        }
        guard let creator = store.creator(account: auth.account) else {
            message = "Coperta se poate schimba doar cu internet și cont."
            return
        }
        busy = true
        defer { busy = false }
        do {
            let small = image.resized(maxSide: 800)
            guard let jpeg = small.jpegData(compressionQuality: 0.85) else {
                message = "Nu am putut pregăti poza. Alege o altă imagine."
                return
            }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("cover-\(UUID().uuidString).jpg")
            try jpeg.write(to: file)
            let key = try await creator.upload(file, prefix: "story-covers")
            CoverImages.shared.keep(small, key)
            try await store.setCover(s.id, coverKey: key)
            done()
        } catch { message = "Nu am putut schimba coperta. Încearcă din nou." }
    }
}

/// "Desenează coperta cu AI", for a story without a cover picture (amplify/functions/story-cover).
struct DrawCoverButton: View {
    let busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().controlSize(.small).tint(FamilyPalette.stories.accent) } else { Image(systemName: "sparkles") }
                Text(busy ? "Desenez coperta… cam un minut" : "Desenează coperta cu AI")
            }
            .font(.system(.subheadline, weight: .bold))
            .foregroundStyle(FamilyPalette.stories.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(FamilyPalette.stories.secondarySurface))
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

/// "Recitește cu altă voce": the same text read again by another voice; title, cover and folder stay.
struct RenarrateSheet: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(ProfileStore.self) private var profile
    @Environment(AuthModel.self) private var auth
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dismiss) private var dismiss
    @State private var voice: NarratorVoice?
    @State private var picked = false
    @State private var working = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if profile.voiceState != .ready {
                        FamilyLoadNotice(state: profile.voiceState, subject: "vocile", palette: .stories) {
                            await profile.loadVoices()
                        }
                    }
                    row(nil, name: "Carmen", detail: "vocea Amazon, caldă, liniștită")
                    ForEach(profile.voices) { v in row(v, name: v.name, detail: v.description) }
                } footer: {
                    Text("Titlul, coperta și folderul rămân la fel. Se schimbă doar vocea.")
                }
                .disabled(working)
                if let message {
                    Section { Text(message).foregroundStyle(Theme.danger) }
                }
                Section {
                    Button { renarrate() } label: {
                        HStack {
                            if working { ProgressView().tint(FamilyPalette.stories.onAccent) }
                            Text(working ? "Se citește din nou… (până la un minut)" : "Recitește povestea")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(StoryActionStyle())
                    .disabled(working)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .scrollContentBackground(.hidden)
            .storyPaper()
            .navigationTitle("Recitește cu altă voce")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() }.disabled(working) } }
        }
        .interactiveDismissDisabled(working)
        .task { await profile.loadVoices() }
        .onChange(of: profile.voices, initial: true) {
            if !picked && !working { voice = profile.voices.first { $0.id == profile.settings.narrator } }
        }
    }

    private func row(_ v: NarratorVoice?, name: String, detail: String?) -> some View {
        let on = (v?.id ?? "") == (voice?.id ?? "")
        return Button { voice = v; picked = true; Haptics.select() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name.components(separatedBy: " - ").first ?? name).font(.ktBodyEmphasis).foregroundStyle(FamilyPalette.stories.ink)
                    if let detail, !detail.isEmpty { Text(detail).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted) }
                }
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(FamilyPalette.stories.accent).fontWeight(.bold) }
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .listRowBackground(FamilyPalette.stories.surface)
    }

    private func renarrate() {
        guard let creator = store.creator(account: auth.account) else {
            message = "Se poate reciti doar cu internet și cont."
            return
        }
        working = true
        message = nil
        Task {
            defer { working = false }
            do {
                guard let text = await store.text(of: story.id), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    message = "Povestea nu are text salvat."
                    return
                }
                let g = try await creator.generate(title: story.title, brief: nil, ownText: text, voice: voice?.id)
                var seconds: Double?
                if let links = store.links, let url = await links.url(for: g.audioKey, ref: story.fileRef) { seconds = await audioSeconds(url) }
                try await store.replaceAudio(story.id, audioKey: g.audioKey, durationSec: seconds)
                if player.current?.id == story.id { player.close() }
                kitchen.say(g.note ?? "Gata! Acum o citește \((voice?.name ?? "Carmen").components(separatedBy: " - ").first ?? "Carmen").")
                Haptics.success()
                dismiss()
            } catch {
                message = "Nu am putut reciti povestea: \(error.localizedDescription)"
            }
        }
    }
}
