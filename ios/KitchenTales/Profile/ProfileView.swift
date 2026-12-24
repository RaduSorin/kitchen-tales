import SwiftUI

/// The pages Profil opens.
enum ProfileRoute: Hashable {
    case child, family, people, sharing, prefs, phone, catalog, insigne, bedtime
}

struct ProfileView: View {
    var night = false
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(RecipeStore.self) private var recipes
    @Environment(StoryStore.self) private var stories
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area
    @State private var path: [ProfileRoute] = ProfileView.startPath
    @State private var confirmSignOut = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var makingCookbook = false
    @State private var renameFailed = false
    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClick = true

    private static var startPath: [ProfileRoute] {
        switch LaunchOptions.screen {
        case "catalog": [.catalog]
        case "profile-child": [.child]
        case "bedtime-settings": [.child, .bedtime]
        case "profile-family", "profile-invite": [.family]
        case "profile-people": [.family, .people]
        case "profile-sharing": [.family, .sharing]
        case "profile-prefs": [.prefs]
        case "profile-phone": [.phone]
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
        .tint(palette.accent)
        .task { await profile.refresh(isAdmin: auth.account?.isAdmin ?? false) }
    }

    @ViewBuilder private func destination(_ route: ProfileRoute) -> some View {
        switch route {
        case .child: ChildView()
        case .bedtime: BedtimeSettingsView()
        case .family: FamilyView()
        case .people:
            if auth.account?.isAdmin == true { PeopleView() }
        case .sharing: SharingView()
        case .prefs: PrefsView()
        case .phone: PhoneView()
        case .catalog: DesignCatalogView()
        case .insigne: InsigneView()
        }
    }

    private var palette: FamilyPalette { night ? .stories : .kitchen }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FamilyLayout.section) {
                you
                family
                collections
                settings
                Button("Ieși din cont", role: .destructive) { confirmSignOut = true }
                    .frame(maxWidth: .infinity, minHeight: FamilyLayout.target)
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .padding(.vertical, FamilyLayout.section)
        }
        .background { FamilyPaper(palette: palette).ignoresSafeArea() }
        .sheet(isPresented: $makingCookbook) { CookbookSheet() }
    }

    /// A titled group of rows on one card.
    private func group<Rows: View>(_ title: String, @ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.ktTitle2).foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { rows() }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
    }

    private var divider: some View { NotebookDivider(inset: 60, palette: palette) }

    private func link(_ route: ProfileRoute, _ icon: String, _ title: String, _ line: String) -> some View {
        NavigationLink(value: route) {
            FamilyShortcut(palette: palette, icon: icon, title: title, subtitle: line)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(title)
    }

    private var family: some View {
        group("Familia mea") {
            link(.family, "person.2", familyTitle, familyLine)
            divider
            link(.child, "figure.child", "Copil și ora de culcare", childLine)
            if profile.settings.hasPin {
                Button { giveToChild() } label: {
                    Label("Dă-i telefonul copilului", systemImage: "lock.fill")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
                .padding(.vertical, 8)
            }
            divider
            link(.bedtime, "moon.zzz", "Ora de culcare", "Program și povești de seară")
        }
    }

    private var collections: some View {
        group("Colecțiile noastre") {
            Button { makingCookbook = true } label: {
                FamilyShortcut(palette: palette, icon: "book", title: "Caietul de rețete", subtitle: "Exportă în format PDF")
            }
            .buttonStyle(PressableStyle())
            divider
            NavigationLink(value: ProfileRoute.insigne) { InsigneRow() }
                .buttonStyle(PressableStyle())
        }
    }

    private var settings: some View {
        group("Setări") {
            link(.prefs, "slider.horizontal.3", "Preferințe", prefsLine)
            divider
            link(.phone, "iphone", "Pe acest telefon", phoneLine)
        }
    }

    @ViewBuilder private var you: some View {
        if let account = auth.account {
            VStack(spacing: 8) {
                Button {
                    newName = account.name ?? ""
                    renaming = true
                } label: {
                    VStack(spacing: 8) {
                        Text(Self.initial(account.displayName))
                            .font(.title.bold())
                            .foregroundStyle(palette.accent)
                            .frame(minWidth: 72, minHeight: 72)
                            .background(palette.accent.opacity(0.13), in: Circle())
                            .accessibilityHidden(true)
                        HStack {
                            Text(Self.nameTitle(account)).font(.ktTitle2).foregroundStyle(palette.ink)
                            Image(systemName: "pencil").foregroundStyle(palette.accent).accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Schimbă-ți numele")
                .accessibilityIdentifier("Schimbă-ți numele")
                Text(emailLine(account)).font(.ktFootnote).foregroundStyle(palette.muted)
                if renameFailed {
                    Button("Numele nu s-a salvat. Încearcă din nou.") { renaming = true }
                        .frame(minHeight: FamilyLayout.target)
                }
                if auth.isOffline {
                    Label("Fără internet. Folosești copia de pe telefon.", systemImage: "wifi.slash")
                        .font(.ktFootnote).foregroundStyle(palette.muted)
                }
                if profile.unsent {
                    Label("Setările așteaptă sincronizarea. Trage în jos pentru a reîncerca.", systemImage: "arrow.triangle.2.circlepath")
                        .font(.ktFootnote).foregroundStyle(palette.muted)
                }
                if account.space == nil {
                    Label("Contul nu are încă un spațiu. Ieși din cont și intră din nou.", systemImage: "exclamationmark.triangle")
                        .font(.ktFootnote).foregroundStyle(Theme.danger)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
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
        auth.account?.isAdmin == true ? "Familie și invitații" : "Partajare"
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
        return [Self.childTitle(s.childName), s.childAge.map { $0 == 1 ? "1 an" : "\($0) ani" }, mode].compactMap { $0 }.joined(separator: " · ")
    }

    private var familyLine: String {
        let people = auth.account?.isAdmin == true && !profile.members.isEmpty ? profile.members.count.ro("persoană", "persoane") : nil
        let shared = SharingView.summary(recipes: recipes, stories: stories)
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
            renameFailed = false
            do { try await auth.rename(name) } catch {
                renameFailed = true
                Haptics.warning()
            }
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
    var profileNight: Bool {
        get { self[ProfileNightKey.self] }
        set { self[ProfileNightKey.self] = newValue }
    }
}

extension View {
    func ktProfileList(night: Bool) -> some View {
        self
            .scrollContentBackground(.hidden)
            .plainGround(night ? .stories : .kitchen)
    }

    /// The row background of a Profil section.
    func profileRows(_ night: Bool) -> some View {
        listRowBackground(night ? FamilyPalette.stories.surface : Theme.surface)
    }
}

struct ProfilePage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.profileNight) private var night

    var body: some View {
        List { content }
            .listStyle(.insetGrouped)
            .ktProfileList(night: night)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}
