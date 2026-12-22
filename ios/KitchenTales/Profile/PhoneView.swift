import SwiftUI

/// "Pe acest telefon": the day or evening look, stories saved for listening without internet, the click on the shelf,
/// and the app's version.
struct PhoneView: View {
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true
    @AppStorage(PhoneSettings.appearanceKey) private var appearance: AppAppearance = .phone

    var body: some View {
        ProfilePage(title: "Pe acest telefon") {
            Section {
                Picker("Aspect", selection: $appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)
            } header: {
                ProfileHeader("Aspect")
            } footer: {
                Text("„Ca telefonul” trece singur pe varianta de seară când telefonul e pe modul întunecat.")
            }
            .profileRows()
            OfflineSection()
            Section {
                Toggle("Clic pe raft", isOn: $shelfClick).tint(Theme.accent)
            } footer: {
                Text("O vibrație ușoară când răsfoiești copertele în Cover Flow.")
            }
            .profileRows()
            Section {
                LabeledContent("Versiune", value: AppInfo.version)
                NavigationLink(value: ProfileRoute.catalog) {
                    Label("Componente de design", systemImage: "paintpalette")
                }
            } header: {
                ProfileHeader("Despre aplicație")
            }
            .profileRows()
        }
    }
}

/// Profil: how many stories are saved on the phone, and a way to free the space.
struct OfflineSection: View {
    @Environment(StoryStore.self) private var store
    @State private var confirmClear = false

    var body: some View {
        let offline = store.offline
        Section {
            LabeledContent("Povești pe telefon") {
                Text(offline.saved.isEmpty ? "niciuna" : "\(offline.saved.count) · \(offline.sizeLabel)")
            }
            if !offline.saved.isEmpty {
                Button("Șterge poveștile de pe telefon", role: .destructive) { confirmClear = true }
                    .foregroundStyle(Theme.danger)
            }
        } header: {
            ProfileHeader("Fără internet")
        } footer: {
            Text("Ține apăsat pe o poveste sau pe un folder și alege „Descarcă” ca să le asculți fără internet.")
        }
        .profileRows()
        .confirmationDialog("Ștergi poveștile salvate?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Șterge de pe telefon", role: .destructive) { offline.remove(Array(offline.saved)) }
        } message: {
            Text("Rămân în bibliotecă; doar nu se mai pot asculta fără internet până le descarci din nou.")
        }
    }
}
