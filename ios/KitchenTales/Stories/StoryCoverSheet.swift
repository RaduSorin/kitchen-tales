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
                VStack(alignment: .leading, spacing: 16) {
                    if busy {
                        HStack(spacing: 8) { ProgressView().tint(FamilyPalette.stories.accent); Text("Salvez coperta…") }
                            .font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                            .frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else {
                        label("Desen")
                        scenes(s)
                        emojis(s, drawing: drawing)
                        label("Poză")
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label("Alege o poză", systemImage: "photo")
                                .font(.system(.subheadline, weight: .bold))
                                .foregroundStyle(FamilyPalette.stories.ink)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 48)
                                .background(FamilyPalette.stories.secondarySurface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                        }
                        if s.coverKey == nil { DrawCoverButton(busy: drawingAI) { drawWithAI(s) } }
                        search(s)
                    }
                    if let message {
                        Text(message).font(.ktFootnote).foregroundStyle(Theme.danger)
                    }
                }
                .padding(16)
            }
            // The cover stays in sight while its colours and pictures are tried on it.
            .safeAreaInset(edge: .top, spacing: 0) { if !busy { cover(preview) } }
            .safeAreaInset(edge: .bottom, spacing: 0) { if drawing && !busy { saveBar(s) } }
            .animation(.snappy(duration: 0.28), value: drawing)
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

    private func cover(_ preview: Story) -> some View {
        ZStack {
            StoryCover(story: preview, cornerRadius: Theme.Radius.sheet)
                .id("\(preview.emoji)-\(preview.scene ?? -1)-\(preview.coverKey ?? "")")
                .transition(.opacity)
        }
        .frame(width: 184, height: 184)
        .animation(.easeInOut(duration: 0.22), value: preview)
        .softShadow()
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background { FamilyPaper(palette: .stories) }
    }

    private func saveBar(_ s: Story) -> some View {
        VStack(spacing: 8) {
            if s.coverKey != nil {
                Text("Poza de acum se șterge și rămâne desenul.").font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
            }
            Button(s.coverKey != nil ? "Folosește desenul" : "Salvează coperta") { saveDrawing(s) }
                .buttonStyle(StoryActionStyle())
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 8)
        .background { FamilyFade(palette: .stories) }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func scenes(_ s: Story) -> some View {
        let saved: Int = s.coverKey == nil ? s.scene ?? CoverScene.index(s.title) : -1
        let current: Int = scene ?? saved
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(CoverScene.all.enumerated()), id: \.offset) { i, sc in
                    SceneTile(scene: sc, emoji: emoji ?? s.emoji,
                              selected: current == i) {
                        scene = i
                        if emoji == nil { emoji = s.emoji }
                        Haptics.select()
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }

    private func emojis(_ s: Story, drawing: Bool) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(FinishStoryView.emojis, id: \.self) { e in
                    let on = drawing && (emoji ?? s.emoji) == e
                    Button {
                        emoji = e
                        if scene == nil { scene = s.scene ?? CoverScene.index(s.title) }
                        Haptics.select()
                    } label: {
                        Text(e).font(.system(size: 24)).frame(width: 44, height: 44)
                            .background(Circle().fill(on ? FamilyPalette.stories.accent.opacity(0.35) : .clear))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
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
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(FamilyPalette.stories.secondarySurface))
        }
        .buttonStyle(PressableStyle())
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
                    Text("Titlul, coperta și dosarul rămân la fel. Se schimbă doar vocea.")
                }
                .disabled(working)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { startBar }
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

    private var startBar: some View {
        VStack(spacing: 8) {
            if let message {
                Text(message).font(.ktCallout).foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { renarrate() } label: {
                HStack {
                    if working { ProgressView().tint(FamilyPalette.stories.onAccent) }
                    Text(working ? "Se citește din nou… (până la un minut)" : "Recitește povestea")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(StoryActionStyle())
            .disabled(working)
        }
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 8)
        .background { FamilyFade(palette: .stories) }
    }

    private func row(_ v: NarratorVoice?, name: String, detail: String?) -> some View {
        let on = (v?.id ?? "") == (voice?.id ?? "")
        return Button {
            withAnimation(.snappy(duration: 0.22)) { voice = v }
            picked = true
            Haptics.select()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name.components(separatedBy: " - ").first ?? name).font(.ktBodyEmphasis).foregroundStyle(FamilyPalette.stories.ink)
                    if let detail, !detail.isEmpty { Text(detail).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted) }
                }
                Spacer()
                if on {
                    Image(systemName: "checkmark").foregroundStyle(FamilyPalette.stories.accent).fontWeight(.bold)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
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
