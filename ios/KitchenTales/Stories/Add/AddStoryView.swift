import SwiftUI
import UniformTypeIdentifiers

/// The three ways to add a story, in the web's order: creating needs nothing ready.
enum AddMode: String, Identifiable, CaseIterable {
    case create, record, upload
    var id: String { rawValue }

    var title: String {
        switch self {
        case .create: "Creează o poveste"
        case .record: "Citește tu"
        case .upload: "Încarcă un fișier"
        }
    }

    var symbol: String {
        switch self {
        case .create: "sparkles"
        case .record: "mic"
        case .upload: "folder"
        }
    }
}

/// Something that is being added: the audio (a file on the phone, or already on the server
/// for a story the app wrote), and what the parent chooses on "Previzualizare".
@MainActor @Observable
final class StoryDraft {
    let source: Story.Source
    var audioFile: URL?
    var audioKey: String?
    var text: String?
    var narrator: String?
    var title = ""
    var emoji = "🐻"
    var scene: Int?
    var cover: UIImage?
    var collection: String?
    var shared = false
    var duration: Double?

    init(source: Story.Source, collection: String?) {
        self.source = source
        self.collection = collection
    }

    /// What the story looks like with the current choices (for the cover tiles).
    var preview: Story {
        Story(id: "draft", title: title.isEmpty ? "Poveste" : title, emoji: emoji, scene: scene)
    }
}

/// Open the composer directly. Recording and import remain available inside it.
struct AddStoryView: View {
    var folder: String?
    var onAdded: () -> Void = {}

    var body: some View {
        let screen = LaunchOptions.screen ?? ""
        let mode = screen == "add-finish" ? AddMode.upload
            : AddMode(rawValue: screen.replacingOccurrences(of: "add-", with: "")) ?? .create
        AddFlow(mode: mode, folder: folder, onAdded: onAdded)
    }
}

/// One way of adding, full screen: its own first step, then "Previzualizare".
struct AddFlow: View {
    let mode: AddMode
    let folder: String?
    var onAdded: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StoryDraft?
    @State private var picking = false
    @State private var pickError: String?

    var body: some View {
        NavigationStack {
            first
                .navigationDestination(item: $draft) { draft in
                    FinishStoryView(draft: draft, onDone: { dismiss(); onAdded() })
                }
        }
        .tint(FamilyPalette.stories.accent)
        .onAppear {
            if LaunchOptions.screen == "add-finish", draft == nil {
                let demo = StoryDraft(source: .recording, collection: folder)
                demo.title = "Ana și ursulețul curajos"
                demo.duration = 252
                draft = demo
            }
        }
    }

    @ViewBuilder private var first: some View {
        switch mode {
        case .create:
            CreateStoryFlow(folder: folder, onClose: { dismiss() }, onReady: { draft = $0 },
                            onAddedElsewhere: { dismiss(); onAdded() })
        case .record:
            RecordStoryView(onClose: { dismiss() }, onReady: { file, seconds in
                let next = StoryDraft(source: .recording, collection: folder)
                next.audioFile = file
                next.duration = seconds
                draft = next
            })
        case .upload:
            uploadStart
        }
    }

    /// The web's "Încarcă un fișier": the question, then a dashed box to pick the file.
    private var uploadStart: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                StoryQuestion(kicker: "Încarcă un fișier", title: "Adaugă o poveste de pe telefon", text: nil)
                Button { picking = true } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(FamilyPalette.stories.onAccent)
                            .frame(width: 52, height: 52)
                            .background(RoundedRectangle(cornerRadius: 16).fill(FamilyPalette.stories.accent))
                        Text("Alege un fișier audio").font(.ktBodyEmphasis).foregroundStyle(FamilyPalette.stories.ink)
                        Text("MP3, M4A sau WAV, din Fișiere, iCloud sau AirDrop")
                            .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32).padding(.horizontal, 16)
                    .background(RoundedRectangle(cornerRadius: 24).fill(FamilyPalette.stories.surface))
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(FamilyPalette.stories.accent.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
                }
                .buttonStyle(PressableStyle())
                if let pickError {
                    Text(pickError).font(.ktFootnote).foregroundStyle(Theme.danger)
                }
            }
            .foregroundStyle(FamilyPalette.stories.ink)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .storyPaper()
        .toolbar { ToolbarItem(placement: .topBarLeading) { CloseButton(symbol: "chevron.left") { dismiss() } } }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav]) { result in
            Task { await picked(result) }
        }
    }

    private func picked(_ result: Result<URL, Error>) async {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID().uuidString).\(ext)")
        do {
            try FileManager.default.copyItem(at: url, to: copy)
        } catch {
            pickError = "Nu am putut citi fișierul."
            return
        }
        let next = StoryDraft(source: .upload, collection: folder)
        next.audioFile = copy
        next.title = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        next.duration = await audioSeconds(copy)
        draft = next
    }
}

/// The round × or ‹ in the corner of the adding screens.
struct CloseButton: View {
    var symbol = "xmark"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(FamilyPalette.stories.ink)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel(symbol == "xmark" ? "Închide" : "Înapoi")
    }
}

extension StoryDraft: Hashable {
    nonisolated static func == (a: StoryDraft, b: StoryDraft) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
