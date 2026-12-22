import SwiftUI

/// Caută on the stories side: only stories and their folders. Empty, it offers the folders.
struct StorySearchView: View {
    @Environment(StoryStore.self) private var store
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let words = query.trimmingCharacters(in: .whitespaces)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    folders(words)
                    if !words.isEmpty { results(words) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .ktNightBackground()
            .navigationTitle("Caută")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Poveste sau folder")
            .searchFocused($focused)
            .onAppear { if LaunchOptions.screen == nil { focused = true } }
            .autocorrectionDisabled()
            .navigationDestination(for: StoryFolder.self) { FolderView(folderName: $0.name) }
            .storyDetailDestination()
        }
    }

    @ViewBuilder private func folders(_ words: String) -> some View {
        let list = Self.folders(store.folders, words: words)
        if !list.isEmpty {
            NotebookGroup(title: "Foldere") {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, folder in
                    if i > 0 { NotebookDivider(inset: 68) }
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    /// The folders with stories in them; with words typed, those whose name has the words.
    static func folders(_ all: [StoryFolder], words: String) -> [StoryFolder] {
        let filled = all.filter { !$0.items.isEmpty }
        guard !words.isEmpty else { return filled }
        return filled.filter { StoryStore.fold($0.name).contains(StoryStore.fold(words)) }
    }

    @ViewBuilder private func results(_ words: String) -> some View {
        let found = store.search(words)
        if found.isEmpty {
            Text("Nicio poveste găsită pentru „\(words)”.")
                .font(.ktCallout).foregroundStyle(Theme.Night.muted)
                .frame(maxWidth: .infinity).padding(.top, 40)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(found) { story in
                    StoryRow(story: story, queue: found)
                    Divider().overlay(Theme.border).padding(.leading, 74)
                }
            }
        }
    }
}
