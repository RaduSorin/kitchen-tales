import Accessibility
import SwiftUI

/// The two libraries can contain the same id. Keep pending writes and
/// retries scoped to both the collection and the individual item.
struct SharingItem: Identifiable {
    enum ID: Hashable {
        case recipe(String)
        case story(String)
    }

    let id: ID
    let title: String
    let shared: Bool

    static func recipes(_ items: [Recipe]) -> [Self] {
        items.filter(\.mine).map { Self(id: .recipe($0.id), title: $0.title, shared: $0.shared) }
    }

    static func stories(_ items: [Story]) -> [Self] {
        items.filter(\.mine).map { Self(id: .story($0.id), title: $0.title, shared: $0.shared) }
    }

    func matches(_ query: String, sharedOnly: Bool, saving: Bool) -> Bool {
        // Keep the row visible until an optimistic unshare has actually succeeded.
        (!sharedOnly || shared || saving) && RecipeText.matches(title, query: query)
    }
}

/// Keep a failed request's intended value, rather than inverting whatever
/// a subsequent library refresh happens to return.
struct SharingUpdates {
    private enum State: Equatable {
        case saving(Bool), failed(Bool)
    }

    private var states: [SharingItem.ID: State] = [:]
    var busy: Bool { states.keys.contains(where: saving) }

    func saving(_ id: SharingItem.ID) -> Bool {
        if case .saving? = states[id] { return true }
        return false
    }

    func retryTarget(for item: SharingItem) -> Bool? {
        guard case .failed(let target)? = states[item.id], target != item.shared else { return nil }
        return target
    }

    mutating func begin(_ item: SharingItem, to target: Bool) -> Bool {
        guard item.shared != target, !saving(item.id) else { return false }
        states[item.id] = .saving(target)
        return true
    }

    mutating func finish(_ id: SharingItem.ID, saved: Bool) {
        guard case .saving(let target)? = states[id] else { return }
        states[id] = saved ? nil : .failed(target)
    }
}

struct SharingView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(RecipeStore.self) private var recipes
    @Environment(StoryStore.self) private var stories
    @Environment(\.profileNight) private var night
    @State private var query = ""
    @State private var sharedOnly = false
    @State private var updates = SharingUpdates()

    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    static func summary(recipes: RecipeStore, stories: StoryStore) -> String {
        if recipes.recipeState == .loading || stories.storyState == .loading { return "Se încarcă partajările…" }
        guard recipes.recipeState == .ready, stories.storyState == .ready else { return "Verifică partajările" }
        let count = recipes.recipes.filter { $0.mine && $0.shared }.count
            + stories.allStories.filter { $0.mine && $0.shared }.count
        return count == 0 ? "Nimic partajat" : count.ro("titlu partajat", "titluri partajate")
    }

    var body: some View {
        let books = SharingItem.stories(stories.allStories)
        let dishes = SharingItem.recipes(recipes.recipes)
        let visibleBooks = filtered(books)
        let visibleDishes = filtered(dishes)
        return ProfilePage(title: "Ce partajez") {
            Section {
                Text("Toate conturile invitate văd ce partajezi. Persoanele din spațiul vostru văd deja tot.")
                    .font(.ktCallout).foregroundStyle(palette.muted)
                FamilySections(palette: palette, items: [false, true], selection: sharedOnly,
                               label: { $0 ? "Partajate" : "Toate" }) { only in
                    withAnimation(.snappy(duration: 0.28)) { sharedOnly = only }
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            if stories.storyState != .ready {
                FamilyLoadNotice(state: stories.storyState, subject: "poveștile", palette: palette) {
                    await stories.refresh()
                }
                .disabled(updates.busy)
                .listRowBackground(Color.clear)
            }
            collection("Povești", items: books, visible: visibleBooks)
            if recipes.recipeState != .ready {
                FamilyLoadNotice(state: recipes.recipeState, subject: "rețetele", palette: palette) {
                    await recipes.refresh()
                }
                .disabled(updates.busy)
                .listRowBackground(Color.clear)
            }
            collection("Rețete", items: dishes, visible: visibleDishes)

            if visibleBooks.isEmpty && visibleDishes.isEmpty && recipes.recipeState == .ready && stories.storyState == .ready {
                emptyMessage
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Caută după titlu")
        .scrollDismissesKeyboard(.immediately)
        .tint(palette.accent)
    }

    private func filtered(_ items: [SharingItem]) -> [SharingItem] {
        items.filter { $0.matches(query, sharedOnly: sharedOnly, saving: updates.saving($0.id)) }
    }

    private var emptyMessage: some View {
        VStack(alignment: .leading, spacing: 8) {
            if searching {
                Text("Niciun titlu găsit pentru „\(query)”.")
                Button("Șterge căutarea") { query = "" }
                    .frame(minHeight: FamilyLayout.target)
            } else if sharedOnly {
                Text("Nu ai partajat niciun titlu.")
                Button("Arată toate titlurile") { withAnimation(.snappy(duration: 0.28)) { sharedOnly = false } }
                    .frame(minHeight: FamilyLayout.target)
            } else {
                Text("Rețetele și poveștile din spațiul vostru vor apărea aici.")
            }
        }
        .font(.ktCallout)
        .foregroundStyle(palette.ink)
        .buttonStyle(.borderless)
        .listRowBackground(Color.clear)
    }

    @ViewBuilder private func collection(_ title: String, items: [SharingItem], visible: [SharingItem]) -> some View {
        if !visible.isEmpty {
            Section {
                ForEach(visible) { item in row(item) }
            } header: {
                Text("\(title) · \(items.filter(\.shared).count) din \(items.count) partajate")
                    .textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
            }
            .profileRows(night)
        }
    }

    private func row(_ item: SharingItem) -> some View {
        let saving = updates.saving(item.id)
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { item.shared }, set: { change(item, to: $0) })) {
                Text(item.title).font(.ktBody).foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: FamilyLayout.target)
            .accessibilityLabel(item.title)
            .accessibilityHint("Partajare cu toate conturile invitate")
            .disabled(saving)
            if saving {
                ProgressView("Se salvează…").font(.ktFootnote)
            } else if let target = updates.retryTarget(for: item) {
                Text("Schimbarea nu s-a salvat.").font(.ktFootnote).foregroundStyle(Theme.danger)
                Button("Reîncearcă") { change(item, to: target) }
                    .buttonStyle(.borderless)
                    .frame(minHeight: FamilyLayout.target)
                    .accessibilityHint(item.title)
            }
        }
    }

    private func change(_ item: SharingItem, to target: Bool) {
        guard updates.begin(item, to: target) else { return }
        let name = profile.settings.spaceName
        Task {
            let saved: Bool
            switch item.id {
            case .recipe(let id): saved = await recipes.setShared(id, target, spaceName: name)
            case .story(let id): saved = await stories.setShared(id, target, spaceName: name)
            }
            updates.finish(item.id, saved: saved)
            if !saved {
                AccessibilityNotification.Announcement("Partajarea pentru \(item.title) nu s-a actualizat. Poți reîncerca.").post()
            }
        }
    }
}
