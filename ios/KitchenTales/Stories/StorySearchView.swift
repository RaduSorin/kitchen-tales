import SwiftUI

/// Caută on the stories side: only stories and their folders. Empty, it offers the folders.
struct StorySearchView: View {
    @Environment(StoryStore.self) private var store
    @State private var query = ""

    var body: some View {
        let words = query.trimmingCharacters(in: .whitespaces)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if words.isEmpty { folders } else { results(words) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .ktNightBackground()
            .navigationTitle("Caută")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Poveste sau folder")
            .autocorrectionDisabled()
            .navigationDestination(for: StoryFolder.self) { FolderView(folderName: $0.name) }
            .storyDetailDestination()
        }
    }

    @ViewBuilder private var folders: some View {
        let list = store.folders.filter { !$0.items.isEmpty }
        if !list.isEmpty {
            SectionHeading(title: "Foldere")
            FolderRows(folders: list)
        }
    }

    @ViewBuilder private func results(_ words: String) -> some View {
        let found = store.search(words)
        if found.isEmpty {
            Text("Nicio poveste găsită pentru „\(words)”.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity).padding(.top, 40)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(found) { story in
                    StoryRow(story: story, queue: found)
                    PageRule()
                }
            }
        }
    }
}
