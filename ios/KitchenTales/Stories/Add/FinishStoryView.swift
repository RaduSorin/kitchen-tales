import AVFoundation
import PhotosUI
import SwiftUI

/// "Aproape gata", laid out like the story's own page: its cover large, the title to write under
/// it, a player to listen to what came out, then the cover choices, the folder and "Salvează
/// povestea" (upload, save the row, keep a copy on the phone).
struct FinishStoryView: View {
    @Bindable var draft: StoryDraft
    let onDone: () -> Void

    @Environment(StoryStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var saving = false
    @FocusState private var writingTitle: Bool
    @State private var error: String?

    static let emojis = ["🐻", "🦊", "🐰", "🦁", "🐉", "🧚", "👑", "🚀", "🌙", "⭐", "🐢", "🦄"]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    bigCover
                    titleField
                    PreviewPlayer(draft: draft)
                    coverPicker
                    shelf
                    if draft.source != .generated {
                        Text("Se salvează și pe acest telefon, merge și fără internet.")
                            .font(.ktFootnote).foregroundStyle(Theme.Tale.muted)
                    }
                    if let error {
                        Text(error).font(.ktFootnote).foregroundStyle(Theme.danger)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            Button { Task { await save() } } label: {
                if saving {
                    HStack(spacing: 10) { ProgressView().tint(Theme.Tale.onAccent); Text("Se încarcă…") }
                } else {
                    Text("Salvează povestea")
                }
            }
            .buttonStyle(.ktPrimaryWide)
            .disabled(saving || draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .foregroundStyle(Theme.Tale.text)
        .ktNightBackground()
        .navigationTitle("Aproape gata")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CloseButton(symbol: "chevron.left") { dismiss() }.disabled(saving)
            }
        }
        .interactiveDismissDisabled(saving)
        .onChange(of: photo) { Task { await loadPhoto() } }
    }

    // MARK: Cover and title

    private var bigCover: some View {
        Group {
            if let cover = draft.cover {
                Color.clear.overlay { Image(uiImage: cover).resizable().scaledToFill() }.clipped()
            } else {
                DrawnCover(scene: CoverScene.all[currentScene], emoji: draft.emoji)
            }
        }
        .frame(width: 210, height: 210)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityHidden(true)
    }

    private var titleField: some View {
        TextField("Titlul poveștii", text: $draft.title, axis: .vertical)
            .font(.ktTitle)
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.Tale.text)
            .submitLabel(.done)
            .onChange(of: draft.title) { _, next in
                // Return closes the keyboard instead of adding a line.
                guard next.contains("\n") else { return }
                draft.title = next.replacingOccurrences(of: "\n", with: "")
                writingTitle = false
            }
            .focused($writingTitle)
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) { PageRule() }
    }

    private var coverPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Coperta")
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    if let cover = draft.cover {
                        Image(uiImage: cover).resizable().scaledToFill()
                            .frame(width: 76, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.Tale.accent, lineWidth: 3))
                            .accessibilityLabel("Poza ta, aleasă")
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
                        .foregroundStyle(Theme.Tale.muted)
                        .frame(width: 76, height: 76)
                        .fieldBox(tales: true)
                    }
                }
                .padding(4)
            }
            .scrollIndicators(.hidden)
            if draft.cover == nil {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(Self.emojis, id: \.self) { emoji in
                            Button { draft.emoji = emoji; Haptics.select() } label: {
                                Text(emoji).font(.system(size: 24))
                                    .frame(width: 44, height: 44)
                                    .background(Circle().fill(draft.emoji == emoji ? Theme.Tale.accentSoft : .clear))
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

    private var currentScene: Int { draft.scene ?? CoverScene.index(draft.title.trimmingCharacters(in: .whitespaces)) }

    private func loadPhoto() async {
        guard let photo, let data = try? await photo.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
        draft.cover = image.resized(maxSide: 800)
    }

    // MARK: Where it goes

    private var shelf: some View {
        let names = store.folders.filter { $0.mine && !$0.builtin }.map(\.name)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Unde o păstrăm")
            VStack(spacing: 0) {
                if !names.isEmpty {
                    HStack {
                        Text("Folder")
                        Spacer()
                        Picker("Folder", selection: $draft.collection) {
                            Text("Automat").tag(String?.none)
                            ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                        }
                        .tint(Theme.Tale.muted)
                    }
                    .frame(minHeight: 54)
                    PageRule()
                }
                Toggle(isOn: $draft.shared) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Văzută și de celelalte conturi")
                        Text(draft.shared ? "O văd toți cei care au cont în aplicație" : "Doar în spațiul nostru")
                            .font(.ktFootnote).foregroundStyle(Theme.Tale.muted)
                    }
                }
                .tint(Theme.Tale.accent)
                .frame(minHeight: 60)
            }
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
            let title = draft.title.trimmingCharacters(in: .whitespaces)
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
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected ? Theme.Tale.accent : .clear, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copertă desenată")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Plays the new story before it is saved: a round play button and a bar you can drag.
@MainActor @Observable
private final class PreviewModel {
    private(set) var playing = false
    private(set) var position: Double = 0
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var observer: Any?

    func load(_ url: URL) {
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.position = time.seconds.isFinite ? time.seconds : 0 }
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

    var body: some View {
        let total = max(draft.duration ?? 0, 1)
        HStack(spacing: 12) {
            Button { model.toggle() } label: {
                Image(systemName: model.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.Tale.onAccent)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(Theme.Tale.action))
            }
            .accessibilityLabel(model.playing ? "Pauză" : "Ascultă")
            VStack(spacing: 4) {
                Slider(value: Binding(get: { min(model.position, total) }, set: { model.seek($0) }), in: 0...total)
                    .tint(Theme.Tale.accent)
                HStack {
                    Text(clockTime(model.position))
                    Spacer()
                    Text(clockTime(draft.duration ?? 0))
                }
                .font(.ktCaption.monospacedDigit())
                .foregroundStyle(Theme.Tale.muted)
            }
        }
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
