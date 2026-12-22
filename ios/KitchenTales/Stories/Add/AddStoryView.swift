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

    var detail: String {
        switch self {
        case .create: "Spui eroul și tema, aplicația o scrie și o citește"
        case .record: "Înregistrează-ți vocea citind o carte"
        case .upload: "MP3 sau M4A de pe telefon, iCloud sau AirDrop"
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
/// for a story the app wrote), and what the parent chooses on "Aproape gata".
@MainActor @Observable
final class StoryDraft {
    let source: Story.Source
    var audioFile: URL?
    var audioKey: String?
    var text: String?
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

/// Adaugă, as a sheet: the system bar with "Poveste nouă" and Renunță, and three rows with small
/// line drawings.
struct AddStoryView: View {
    var folder: String?
    var onAdded: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    /// Screenshots: `-screen add-create`, `add-record`, `add-upload` or `add-finish` opens that step.
    @State private var mode: AddMode? = LaunchOptions.screen == "add-finish" ? .upload
        : LaunchOptions.screen.flatMap { AddMode(rawValue: $0.replacingOccurrences(of: "add-", with: "")) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("O găsești în Bibliotecă imediat ce o salvezi.")
                        .font(.ktSerif(.body, .regular, italic: true))
                        .foregroundStyle(Theme.Tale.muted)
                        .padding(.bottom, 10)
                    ForEach(Array(AddMode.allCases.enumerated()), id: \.element) { i, item in
                        if i > 0 { PageRule() }
                        Button { mode = item } label: {
                            PageLinkRow(title: item.title, detail: item.detail) { StoryAddArt(mode: item) }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .ktNightBackground()
            .navigationTitle("Poveste nouă")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Renunță") { dismiss() }
                }
            }
        }
        .fullScreenCover(item: $mode) { item in
            AddFlow(mode: item, folder: folder, onAdded: onAdded)
        }
    }
}

/// One way of adding, full screen: its own first step, then "Aproape gata".
struct AddFlow: View {
    let mode: AddMode
    let folder: String?
    var onAdded: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StoryDraft?
    @State private var picking = false
    @State private var offeredFiles = false
    @State private var pickError: String?

    var body: some View {
        NavigationStack {
            first
                .navigationDestination(item: $draft) { draft in
                    FinishStoryView(draft: draft, onDone: { dismiss(); onAdded() })
                }
        }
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
            CreateStoryFlow(folder: folder, onClose: { dismiss() }, onReady: { draft = $0 })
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

    /// "Încarcă un fișier": Fișiere opens by itself; the page stays behind for another try.
    private var uploadStart: some View {
        VStack(alignment: .leading, spacing: 24) {
            PageQuestion(kicker: "Încarcă un fișier", title: "Alege povestea de pe telefon",
                         text: "Un fișier MP3, M4A sau WAV, din Fișiere, iCloud sau AirDrop.")
            Button { picking = true } label: { Label("Alege un fișier audio", systemImage: "folder") }
                .buttonStyle(.ktPrimaryWide)
            if let pickError {
                Text(pickError).font(.ktCallout).foregroundStyle(Theme.danger)
            }
            Spacer()
        }
        .foregroundStyle(Theme.Tale.text)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ktNightBackground()
        .toolbar { ToolbarItem(placement: .topBarLeading) { CloseButton(symbol: "chevron.left") { dismiss() } } }
        .task {
            // Lets the page slide in before Fișiere covers it.
            guard LaunchOptions.screen == nil, !offeredFiles else { return }
            offeredFiles = true
            try? await Task.sleep(for: .milliseconds(450))
            picking = true
        }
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

/// The × or ‹ in the corner of the adding screens.
struct CloseButton: View {
    var symbol = "xmark"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.Tale.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(symbol == "xmark" ? "Închide" : "Înapoi")
    }
}

extension StoryDraft: Hashable {
    nonisolated static func == (a: StoryDraft, b: StoryDraft) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
