import SwiftUI

/// The pages Profil opens.
enum ProfileRoute: Hashable {
    case child, family, people, sharing, prefs, phone, catalog, insigne, bedtime
}

/// Profil in style B: an inset grouped list on paper (plum paper on the stories side). You at the
/// top, the medals, then FAMILIA (the child, family and sharing, bedtime) and APLICAȚIA (kitchen
/// and stories, this phone). The system navigation bar, chevrons and back swipe throughout.
struct ProfileView: View {
    var night = false
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(RecipeStore.self) private var recipes
    @Environment(StoryStore.self) private var stories
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area
    @Environment(BadgeStore.self) private var badges
    @State private var path: [ProfileRoute] = ProfileView.startPath
    @State private var confirmSignOut = false
    @State private var renaming = false
    @State private var newName = ""
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true

    private static var startPath: [ProfileRoute] {
        switch LaunchOptions.screen {
        case "catalog": [.catalog]
        case "profile-child": [.child]
        case "bedtime-settings": [.child, .bedtime]
        case "profile-family", "profile-invite": [.family]
        case "profile-people": [.family, .people]
        case "profile-prefs": [.prefs]
        case "passport", "album", "insigne": [.insigne]
        default: []
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .navigationTitle("Profil")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Gata") { area.profileOpen = false }
                    }
                }
                .navigationDestination(for: ProfileRoute.self) { route in
                    destination(route).environment(\.profileNight, night)
                }
                .confirmationDialog("Ieși din cont?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                    Button("Ieși din cont", role: .destructive) { Task { await auth.signOut() } }
                } message: {
                    Text("Pe acest telefon va trebui să intri din nou cu e-mailul și parola.")
                }
                .alert("Numele tău", isPresented: $renaming) {
                    TextField("Prenume", text: $newName).textContentType(.givenName)
                    Button("Renunță", role: .cancel) {}
                    Button("Salvează") { rename() }
                } message: {
                    Text("Așa te văd ceilalți în familie și pe caietul de rețete.")
                }
                .refreshable { await profile.refresh(isAdmin: auth.account?.isAdmin ?? false) }
        }
        .environment(\.profileNight, night)
        .preferredColorScheme(night ? .dark : .light)
        .task { await profile.refresh(isAdmin: auth.account?.isAdmin ?? false) }
    }

    @ViewBuilder private func destination(_ route: ProfileRoute) -> some View {
        switch route {
        case .child: ChildView()
        case .bedtime: BedtimeSettingsView()
        case .family: FamilyView()
        case .people: PeopleView()
        case .sharing: SharingView()
        case .prefs: PrefsView()
        case .phone: PhoneView()
        case .catalog: DesignCatalogView()
        case .insigne: InsigneView()
        }
    }

    private var list: some View {
        let s = profile.settings
        return List {
            Section { you }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))

            Section {
                NavigationLink(value: ProfileRoute.insigne) { InsigneRow() }
            }
            .profileRows(night)

            Section("Familia") {
                NavigationLink(value: ProfileRoute.child) {
                    ProfileRowLabel(title: Self.childTitle(s.childName), line: childLine, symbol: "figure.child")
                }
                if s.hasPin {
                    Button { giveToChild() } label: {
                        Label("Dă-i telefonul copilului", systemImage: "lock.fill")
                    }
                    .foregroundStyle(Theme.accent)
                }
                NavigationLink(value: ProfileRoute.family) {
                    ProfileRowLabel(title: familyTitle, line: familyLine, symbol: "person.2")
                }
                NavigationLink(value: ProfileRoute.bedtime) {
                    ProfileRowLabel(title: "Ora de culcare", line: "", symbol: "moon.zzz")
                }
            }
            .profileRows(night)

            Section("Aplicația") {
                NavigationLink(value: ProfileRoute.prefs) {
                    ProfileRowLabel(title: "Bucătărie și povești", line: prefsLine, symbol: "fork.knife")
                }
                NavigationLink(value: ProfileRoute.phone) {
                    ProfileRowLabel(title: "Pe acest telefon", line: phoneLine, symbol: "iphone")
                }
            }
            .profileRows(night)

            Section {
                Button("Ieși din cont", role: .destructive) { confirmSignOut = true }
                    .frame(maxWidth: .infinity)
            }
            .profileRows(night)
        }
        .listStyle(.insetGrouped)
        .ktProfileList(night: night)
    }

    // MARK: Parts

    /// You: the initial in a round olive (gold at night) badge, your name in serif (tap to change
    /// it), then e-mail · space underneath.
    @ViewBuilder private var you: some View {
        if let account = auth.account {
            Button {
                newName = account.name ?? ""
                renaming = true
            } label: {
                HStack(spacing: 14) {
                    Text(Self.initial(account.displayName))
                        .font(.system(.title, design: .serif, weight: .semibold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Theme.accent))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Self.nameTitle(account))
                            .font(.system(.title2, design: .serif, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text(emailLine(account))
                            .font(.system(.footnote))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1).truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                    // A visible sign that the name can be changed here.
                    Image(systemName: "pencil")
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.accent.opacity(0.12)))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Schimbă-ți numele")
            .accessibilityIdentifier("Schimbă-ți numele")
            if auth.isOffline {
                Label("Fără internet: folosești copia de pe telefon.", systemImage: "wifi.slash")
                    .font(.ktFootnote).foregroundStyle(Theme.muted)
            }
            if account.space == nil {
                Label("Contul nu are încă un spațiu. Ieși din cont și intră din nou.", systemImage: "exclamationmark.triangle")
                    .font(.ktFootnote).foregroundStyle(Theme.danger)
            }
        }
    }

    static func initial(_ name: String) -> String { String(name.prefix(1)).uppercased() }

    static func nameTitle(_ account: Account) -> String {
        account.name?.isEmpty == false ? account.displayName : "Adaugă numele tău"
    }

    static func childTitle(_ name: String) -> String { name.isEmpty ? "Adaugă copilul" : name }

    private func emailLine(_ account: Account) -> String {
        [account.email, spaceLine].compactMap { $0 }.joined(separator: " · ")
    }

    private var familyTitle: String {
        auth.account?.isAdmin == true ? "Familie și partajare" : "Partajare"
    }

    // MARK: Lines

    private var spaceLine: String? {
        let me = auth.account?.email?.lowercased()
        let others = profile.members.filter { $0.sameSpace && $0.email.lowercased() != me }.map(\.name)
        if auth.account?.isAdmin == true, !others.isEmpty { return "spațiu comun cu \(others.joined(separator: ", "))" }
        return profile.settings.spaceName.map { "spațiul \($0)" }
    }

    private var childLine: String {
        let s = profile.settings
        let mode = s.hasPin ? "modul copil: \(s.kidMinutes.kidMinutesLabel)" : "modul copil oprit"
        return [s.childAge.map { $0 == 1 ? "1 an" : "\($0) ani" }, mode].compactMap { $0 }.joined(separator: " · ")
    }

    private var sharedCount: Int {
        recipes.recipes.filter { $0.mine && $0.shared }.count + stories.allStories.filter { $0.mine && $0.shared }.count
    }

    private var familyLine: String {
        let people = auth.account?.isAdmin == true && !profile.members.isEmpty ? profile.members.count.ro("persoană", "persoane") : nil
        let shared = sharedCount == 0 ? "nimic partajat" : sharedCount.ro("lucru partajat", "lucruri partajate")
        return [people, shared].compactMap { $0 }.joined(separator: " · ")
    }

    private var prefsLine: String {
        let s = profile.settings
        return [s.kitchenTools.count.ro("aparat", "aparate"), "mâncăm \(s.diet.summary)", "vocea \(s.voiceName)"].joined(separator: " · ")
    }

    private var phoneLine: String {
        let saved = stories.offline.saved.count
        return [saved == 0 ? "nicio poveste descărcată" : saved.ro("poveste descărcată", "povești descărcate"),
                "clic pe raft \(shelfClick ? "pornit" : "oprit")"].joined(separator: " · ")
    }

    // MARK: Actions

    private func rename() {
        let name = newName
        Task {
            do { try await auth.rename(name) } catch { Haptics.warning() }
        }
    }

    private func giveToChild() {
        Haptics.success()
        stories.kidFolders = profile.settings.kidFolders
        kid.start(minutes: profile.settings.kidMinutes)
        area.current = .stories
    }
}

// MARK: Shared look

private struct ProfileNightKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Profil on the stories side: the night background and surfaces.
    var profileNight: Bool {
        get { self[ProfileNightKey.self] }
        set { self[ProfileNightKey.self] = newValue }
    }
}

extension View {
    /// The grouped list look of every Profil page: paper by day, plum paper at night (the
    /// colours follow the colour scheme Profil sets).
    func ktProfileList(night: Bool) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background { PaperBackground().ignoresSafeArea() }
    }

    /// The row background of a Profil section.
    func profileRows(_ night: Bool) -> some View {
        listRowBackground(Theme.surface)
    }
}

/// A Profil row: a tinted symbol, the title and one line of what is inside.
struct ProfileRowLabel: View {
    let title: String
    let line: String
    let symbol: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(.body, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.body)).foregroundStyle(Theme.text)
                if !line.isEmpty {
                    Text(line).font(.system(.footnote)).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

/// A page under Profil: the system navigation bar with a large serif title and back button, then
/// the grouped list on paper.
struct ProfilePage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.profileNight) private var night

    var body: some View {
        List { content }
            .listStyle(.insetGrouped)
            .ktProfileList(night: night)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
    }
}
