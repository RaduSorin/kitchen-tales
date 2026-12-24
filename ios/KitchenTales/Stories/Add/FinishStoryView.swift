import AVFoundation
import PhotosUI
import SwiftUI

/// "Aproape gata": listen to what came out, name it, pick the cover and the folder, then
/// "Pune pe raft" (upload, save the row, keep a copy on the phone).
struct FinishStoryView: View {
    @Bindable var draft: StoryDraft
    let onDone: () -> Void

    @Environment(StoryStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @State private var photo: PhotosPickerItem?
    @State private var saving = false
    @State private var drawingAI = false
    @State private var loadingPhoto = false
    @State private var error: String?

    static let emojis = ["🐻", "🦊", "🐰", "🦁", "🐉", "🧚", "👑", "🚀", "🌙", "⭐", "🐢", "🦄"]

    @State private var choosingCover = false
    @State private var reading = false
    @FocusState private var editingTitle: Bool
    private let colors = FamilyPalette.stories

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 24) {
                    if choosingCover { coverPicker.disabled(drawingAI || loadingPhoto) }
                    heading
                    PreviewPlayer(draft: draft)
                    shelf
                    if draft.source != .generated {
                        Text("Se salvează și pe acest telefon, merge și fără internet.")
                            .font(.ktFootnote).foregroundStyle(colors.muted)
                    }
                    if let error {
                        Text(error).font(.ktFootnote).foregroundStyle(Theme.danger)
                    }
                    saveButton
                    if let text = draft.text, !text.isEmpty {
                        Button("Citește textul") { reading = true }
                            .font(.ktBodyEmphasis).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(FamilyLayout.gutter)
                .background { FamilyPaper(palette: .stories) }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.sheet, topTrailingRadius: Theme.Radius.sheet))
                .padding(.top, -FamilyLayout.overlap)
            }
        }
        .disabled(saving)
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .foregroundStyle(colors.ink)
        .storyPaper()
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .interactiveDismissDisabled(saving || drawingAI)
        .task(id: photo) { await loadPhoto() }
        .sheet(isPresented: $reading) {
            NavigationStack {
                ScrollView {
                    Text(draft.text ?? "").font(.ktBody).lineSpacing(6)
                        .foregroundStyle(colors.ink).textSelection(.enabled).padding(FamilyLayout.gutter)
                }
                .storyPaper()
                .navigationTitle(draft.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Gata") { reading = false } }
                }
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                        .background(.black.opacity(0.42), in: Circle())
                }
                .accessibilityLabel("Înapoi")
                .disabled(drawingAI)
                Text("Previzualizare").font(.ktBodyEmphasis)
            }
            Spacer(minLength: 80)
            Button { choosingCover.toggle() } label: {
                Label(choosingCover ? "Gata" : "Copertă", systemImage: choosingCover ? "checkmark" : "photo")
                    .font(.ktBodyEmphasis).padding(.horizontal, 16).frame(minHeight: 44)
                    .background(.black.opacity(0.62), in: Capsule())
            }
            .disabled(drawingAI)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(FamilyPalette.coverIvory)
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 48)
        .frame(minHeight: 284)
        .background {
            ZStack {
                if let image = draft.cover {
                    Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
                } else {
                    StoryCover(story: draft.preview, cornerRadius: 0)
                }
                LinearGradient(colors: [.black.opacity(0.72), .clear], startPoint: .top, endPoint: .center)
            }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("POVESTEA E GATA").font(.ktCaption.bold()).tracking(1).foregroundStyle(colors.muted)
            HStack {
                TextField("Titlul poveștii", text: $draft.title, axis: .vertical)
                    .focused($editingTitle).font(.ktTitle)
                Button { editingTitle.toggle() } label: {
                    Image(systemName: editingTitle ? "checkmark" : "pencil").frame(width: 44, height: 44)
                }
                .accessibilityLabel(editingTitle ? "Gata" : "Editează titlul")
            }
            if let narrator = draft.narrator {
                Text("Citită de \(narrator)").font(.ktCallout).foregroundStyle(colors.muted)
            }
        }
    }

    private var saveButton: some View {
        Button { Task { await save() } } label: {
            if saving {
                HStack(spacing: 8) { ProgressView().tint(colors.onAccent); Text("Se încarcă…") }
            } else {
                Label("Pune pe raft", systemImage: "book")
            }
        }
        .buttonStyle(StoryActionStyle())
        .disabled(saving || drawingAI || loadingPhoto || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    // MARK: Cover

    private var coverPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("Coperta")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if let cover = draft.cover {
                        Image(uiImage: cover).resizable().scaledToFill()
                            .frame(width: 76, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(FamilyPalette.stories.accent, lineWidth: 3))
                    }
                    ForEach(CoverScene.all.indices, id: \.self) { index in
                        SceneTile(scene: CoverScene.all[index], emoji: draft.emoji,
                                  selected: draft.cover == nil && currentScene == index) {
                            draft.cover = nil
                            photo = nil
                            draft.scene = index
                        }
                    }
                    PhotosPicker(selection: $photo, matching: .images) {
                        VStack(spacing: 4) {
                            Image(systemName: "photo")
                            Text("Poză").font(.ktCaption)
                        }
                        .foregroundStyle(FamilyPalette.stories.muted)
                        .frame(minWidth: 76, minHeight: 76)
                        .background(RoundedRectangle(cornerRadius: 16).fill(FamilyPalette.stories.surface))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4])).foregroundStyle(FamilyPalette.stories.muted.opacity(0.6)))
                    }
                }
                .padding(4)
            }
            .scrollIndicators(.hidden)
            DrawCoverButton(busy: drawingAI) { Task { await drawWithAI() } }
                .disabled(saving || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if draft.cover == nil {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Self.emojis, id: \.self) { emoji in
                            Button { draft.emoji = emoji; Haptics.select() } label: {
                                Text(emoji).font(.system(size: 24))
                                    .frame(width: 44, height: 44)
                                    .background(Circle().fill(draft.emoji == emoji ? FamilyPalette.stories.accent.opacity(0.35) : .clear))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(draft.emoji == emoji ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var currentScene: Int { draft.scene ?? CoverScene.index(draft.title.trimmingCharacters(in: .whitespacesAndNewlines)) }

    private func loadPhoto() async {
        guard let photo else { return }
        loadingPhoto = true
        defer { loadingPhoto = false }
        guard let data = try? await photo.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            error = "Nu am putut deschide poza. Alege alta."
            self.photo = nil
            return
        }
        error = nil
        draft.cover = image.resized(maxSide: 800)
        choosingCover = false
    }

    private func drawWithAI() async {
        guard let creator = store.creator(account: auth.account) else {
            error = "Contul nu are încă un spațiu. Ieși din cont și intră din nou."
            return
        }
        drawingAI = true
        error = nil
        defer { drawingAI = false }
        do {
            let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let picture = try await creator.drawCoverPicture(title: title, text: draft.text)
            draft.cover = picture.resized(maxSide: 800)
            photo = nil
            choosingCover = false
            Haptics.success()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "Nu am putut desena coperta. Încearcă din nou."
            Haptics.warning()
        }
    }

    // MARK: Shelf

    private var shelf: some View {
        let names = store.folders.filter { $0.mine && !$0.builtin }.map(\.name)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                if !names.isEmpty {
                    FamilyLayout.row(size) {
                        Label("Raft", systemImage: "folder")
                        Spacer()
                        Picker("Dosar", selection: $draft.collection) {
                            Text("Automat").tag(String?.none)
                            ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                        }
                        .tint(FamilyPalette.stories.accent)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    Divider().overlay(Theme.border)
                }
                Toggle(isOn: $draft.shared) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Vizibilă tuturor conturilor")
                        Text(draft.shared ? "O văd toți cei care au cont în aplicație" : "Doar în spațiul nostru")
                            .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 60)
            }
            .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(FamilyPalette.stories.ink.opacity(0.15)))
        }
    }

    // MARK: Saving

    private func save() async {
        guard let creator = store.creator(account: auth.account) else {
            error = "Contul nu are încă un spațiu. Ieși din cont și intră din nou."
            return
        }
        saving = true
        error = nil
        defer { saving = false }
        do {
            var audioKey = draft.audioKey
            if audioKey == nil, let file = draft.audioFile {
                audioKey = try await creator.upload(file, prefix: "stories")
            }
            guard let audioKey else { throw BackendError.server("Lipsește fișierul audio.") }
            var coverKey: String?
            if let cover = draft.cover, let jpeg = cover.jpegData(compressionQuality: 0.85) {
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("cover-\(UUID().uuidString).jpg")
                try jpeg.write(to: file)
                coverKey = try await creator.upload(file, prefix: "story-covers")
                try? FileManager.default.removeItem(at: file)
            }
            let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let story = try await creator.create(.init(
                title: title, emoji: draft.emoji, scene: coverKey == nil ? currentScene : nil, coverKey: coverKey,
                collection: draft.collection, source: draft.source, audioKey: audioKey, durationSec: draft.duration,
                text: draft.text, shared: draft.shared))
            if let file = draft.audioFile { store.offline.adopt(file, for: story) }
            if let cover = draft.cover, let key = coverKey { CoverImages.shared.keep(cover, key) }
            store.added(story)
            if let source = BadgeEvent.Source(rawValue: story.source.rawValue) { trackBadge(.storyAdded(source)) }
            if coverKey != nil { trackBadge(.storyCover) }
            Haptics.success()
            onDone()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "Povestea nu s-a salvat. Încearcă din nou."
            Haptics.warning()
        }
    }
}

struct SceneTile: View {
    let scene: CoverScene
    let emoji: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DrawnCover(scene: scene, emoji: emoji)
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? FamilyPalette.stories.accent : .clear, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copertă desenată \((CoverScene.all.firstIndex(of: scene) ?? 0) + 1)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Plays the new story before it is saved: gold play button and a bar you can drag.
@MainActor @Observable
private final class PreviewModel {
    private(set) var playing = false
    private(set) var ready = false
    private(set) var position: Double = 0
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var observer: Any?

    func load(_ url: URL) {
        if let observer { player.removeTimeObserver(observer) }
        ready = true
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.position = time.seconds.isFinite ? time.seconds : 0
                if let duration = self.player.currentItem?.duration.seconds, duration.isFinite,
                   duration > 0, self.position >= duration {
                    self.stop()
                    self.seek(0)
                }
            }
        }
    }

    func toggle() {
        StoryPlayer.shared.pause()
        if playing { player.pause() } else { player.play() }
        playing.toggle()
    }

    func stop() {
        player.pause()
        playing = false
    }

    func seek(_ seconds: Double) {
        position = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }
}

private struct PreviewPlayer: View {
    let draft: StoryDraft
    @Environment(StoryStore.self) private var store
    @State private var model = PreviewModel()
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let total = max(draft.duration ?? 0, 1)
        FamilyLayout.row(size) {
            Button { model.toggle() } label: {
                Image(systemName: model.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(FamilyPalette.stories.photoInk)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(FamilyPalette.coverGold))
            }
            .accessibilityLabel(model.playing ? "Pauză" : "Ascultă")
            VStack(spacing: 4) {
                Slider(value: Binding(get: { min(model.position, total) }, set: { model.seek($0) }), in: 0...total)
                    .tint(FamilyPalette.coverGold)
                    .accessibilityLabel("Poziția în poveste")
                    .accessibilityValue(clockTime(model.position))
                HStack {
                    Text(clockTime(model.position))
                    Spacer()
                    Text(clockTime(draft.duration ?? 0))
                }
                .font(.ktCaption.monospacedDigit())
                .foregroundStyle(FamilyPalette.coverIvory)
            }
        }
        .disabled(!model.ready)
        .padding(16)
        .background(FamilyPalette.stories.photoInk, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(FamilyPalette.stories.ink.opacity(0.15)))
        .task { await prepare() }
        .onDisappear { model.stop() }
    }

    private func prepare() async {
        var url = draft.audioFile
        if url == nil, let key = draft.audioKey { url = await store.links?.url(for: key, ref: nil) }
        if let url { model.load(url) }
    }
}

extension UIImage {
    /// The picture scaled down so its longer side is at most `maxSide` points.
    func resized(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let scale = maxSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
