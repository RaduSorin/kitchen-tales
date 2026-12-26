import SwiftUI

struct PhoneView: View {
    @Environment(\.profileNight) private var night
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true
    private var palette: FamilyPalette { night ? .stories : .kitchen }

    var body: some View {
        ProfilePage(title: "Pe acest telefon") {
            OfflineSection()
            Section {
                Toggle("Clic pe raft", isOn: $shelfClick)
                    .frame(minHeight: FamilyLayout.target)
            } header: {
                heading("Răsfoire")
            } footer: {
                Text("O vibrație ușoară când răsfoiești copertele în Cover Flow.")
                    .foregroundStyle(palette.muted)
            }
            .profileRows(night)
            Section {
                LabeledContent("Versiune", value: AppInfo.version)
                NavigationLink(value: ProfileRoute.catalog) {
                    Label("Componente de design", systemImage: "paintpalette")
                        .frame(minHeight: FamilyLayout.target)
                }
            } header: {
                heading("Despre aplicație")
            }
            .profileRows(night)
        }
        .foregroundStyle(palette.ink)
        .tint(palette.accent)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.ktTitle3).textCase(nil).foregroundStyle(palette.ink)
    }
}

/// The confirmation refers to the copies visible when it was opened.
/// A download finishing while the dialog is up is not part of that selection.
private struct OfflineSection: View {
    @Environment(StoryStore.self) private var store
    @Environment(\.profileNight) private var night
    @State private var expanded = false
    @State private var removal: Set<String>?
    private var palette: FamilyPalette { night ? .stories : .kitchen }

    var body: some View {
        let offline = store.offline
        let saved = offline.saved
        let titles = store.stories.filter { saved.contains($0.id) }
        return Section {
            if saved.isEmpty {
                Label("Nicio poveste salvată pe telefon.", systemImage: "icloud.and.arrow.down")
                    .font(.ktCallout).foregroundStyle(palette.muted)
            } else {
                if titles.isEmpty {
                    summary(saved.count, size: offline.sizeLabel)
                } else {
                    DisclosureGroup(isExpanded: $expanded) {
                        ForEach(titles) { story in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(story.title).font(.ktBodyEmphasis)
                                Text(story.detailLine).font(.ktFootnote).foregroundStyle(palette.muted)
                            }
                            .accessibilityElement(children: .combine)
                            .padding(.vertical, 4)
                            .swipeActions(edge: .trailing) {
                                Button("Șterge de pe telefon", role: .destructive) { offline.remove([story.id]) }
                            }
                        }
                    } label: {
                        summary(saved.count, size: offline.sizeLabel)
                    }
                    .accessibilityIdentifier("phone.savedStories")
                }
                Button("Șterge poveștile de pe telefon", role: .destructive) { removal = saved }
                    .foregroundStyle(Theme.danger)
                    .frame(minHeight: FamilyLayout.target)
                    .accessibilityIdentifier("phone.clearCopies")
            }
            if !offline.downloading.isEmpty {
                HStack {
                    ProgressView().accessibilityHidden(true)
                    Text("Descărcări în curs · \(offline.downloading.count)").font(.ktCallout)
                }
            }
        } header: {
            Text("Ascultare fără internet").font(.ktTitle3).textCase(nil).foregroundStyle(palette.ink)
        } footer: {
            Text("Ține apăsat pe o poveste sau pe un dosar și alege „Descarcă” pentru a asculta fără internet.")
                .foregroundStyle(palette.muted)
        }
        .profileRows(night)
        .confirmationDialog("Ștergi copiile de pe telefon?",
                            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                            titleVisibility: .visible, presenting: removal) { ids in
            Button("Șterge de pe telefon", role: .destructive) { offline.remove(Array(ids)) }
            Button("Renunță", role: .cancel) {}
        } message: { ids in
            Text("\(ids.count.ro("copie locală", "copii locale")). Poveștile rămân în bibliotecă și le poți descărca din nou.")
        }
    }

    private func summary(_ count: Int, size: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(count.ro("poveste pe telefon", "povești pe telefon")).font(.ktBodyEmphasis)
            if LaunchOptions.demoAccount == nil {
                Text("Spațiu ocupat · \(size)").font(.ktFootnote).foregroundStyle(palette.muted)
            }
        }
        .accessibilityElement(children: .combine)
        .frame(minHeight: FamilyLayout.target)
    }
}
