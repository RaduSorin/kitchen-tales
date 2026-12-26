import Accessibility
import SwiftUI

struct FamilyView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(RecipeStore.self) private var recipes
    @Environment(StoryStore.self) private var stories
    @Environment(\.profileNight) private var night
    @State private var inviting = LaunchOptions.demoAccount != nil && LaunchOptions.screen == "profile-invite"
    @State private var sent = false
    @State private var renaming = false
    @State private var spaceName = ""
    @FocusState private var naming: Bool

    private var admin: Bool { auth.account?.isAdmin == true }
    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var name: String { profile.settings.spaceName ?? auth.account?.displayName ?? "" }

    private var peopleLine: String {
        switch profile.memberState {
        case .unavailable: return "Lista nu este disponibilă"
        case .loading: return "Se încarcă lista…"
        case .cached: return "Lista salvată pe telefon"
        case .ready:
            let count = profile.members.count.ro("persoană", "persoane")
            let waiting = profile.members.filter(\.pending).count
            return waiting == 0 ? count : "\(count) · \(waiting) în așteptare"
        }
    }

    var body: some View {
        ProfilePage(title: admin ? "Familie și partajare" : "Partajare") {
            if admin {
                Section {
                    NavigationLink(value: ProfileRoute.people) {
                        shortcut("person.2", "Persoane", peopleLine)
                    }
                    .accessibilityIdentifier("family.people")
                    Button { sent = false; inviting = true } label: {
                        shortcut("envelope", "Invită pe cineva", "Alege ce poate vedea și modifica.")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("family.invite")
                    if sent { InvitationSent().transition(.opacity) }
                } header: {
                    Text("Familia mea").textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
                }
                .profileRows(night)
            }
            Section {
                if renaming { nameField } else {
                    Button { startNaming() } label: { shortcut("house", "Numele spațiului", name) }
                        .buttonStyle(PressableStyle())
                }
                NavigationLink(value: ProfileRoute.sharing) {
                    shortcut("square.and.arrow.up", "Ce partajez", SharingView.summary(recipes: recipes, stories: stories))
                }
                .accessibilityIdentifier("family.sharing")
            } header: {
                Text("Spațiul nostru").textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
            } footer: {
                Text("Ce partajezi apare la ceilalți ca „De la \(name)”.").foregroundStyle(palette.muted)
            }
            .profileRows(night)
        }
        .sheet(isPresented: $inviting) {
            if admin { InviteSheet(sent: $sent) }
        }
    }

    /// The name is written where it is read.
    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Numele spațiului", text: $spaceName)
                .font(.ktBodyEmphasis).foregroundStyle(palette.ink)
                .submitLabel(.done)
                .focused($naming)
                .onSubmit(saveName)
                .frame(minHeight: FamilyLayout.target)
                .accessibilityIdentifier("family.spaceName")
            Text("Numele apare pe rețetele și poveștile partajate. Poți folosi până la 40 de caractere.")
                .font(.ktFootnote).foregroundStyle(palette.muted)
            HStack(spacing: 8) {
                Button("Renunță") { endNaming() }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
                Button("Salvează", action: saveName)
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
                    .disabled(spaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.vertical, 8)
    }

    private func startNaming() {
        spaceName = profile.settings.spaceName ?? ""
        withAnimation(.snappy(duration: 0.28)) { renaming = true }
        naming = true
    }

    private func endNaming() {
        naming = false
        withAnimation(.snappy(duration: 0.28)) { renaming = false }
    }

    private func saveName() {
        let name = spaceName
        endNaming()
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        Task { await profile.renameSpace(name, recipes: recipes, stories: stories) }
    }

    private func shortcut(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        FamilyShortcut(palette: palette, icon: icon, title: title, subtitle: subtitle, showsChevron: false)
    }
}

struct PeopleView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(\.profileNight) private var night
    @State private var inviting = false
    @State private var sent = false

    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var me: String? { auth.account?.email?.lowercased() }
    private var admin: Bool { auth.account?.isAdmin == true }

    var body: some View {
        ProfilePage(title: "Persoane") {
            if admin {
                if profile.memberState != .ready {
                    FamilyLoadNotice(state: profile.memberState, subject: "lista de persoane", palette: palette) {
                        await profile.refreshMembers(isAdmin: admin)
                    }
                    .listRowBackground(Color.clear)
                }
                if profile.members.isEmpty && profile.memberState == .ready {
                    Text("Nu sunt persoane în listă.").foregroundStyle(palette.muted)
                        .profileRows(night)
                }
                group("Spațiul tău", people: profile.members.filter { $0.sameSpace || $0.email.lowercased() == me },
                      hint: "Puteți vedea și modifica rețetele, poveștile, planul și lista de cumpărături.")
                group("Conturi separate", people: profile.members.filter { !$0.sameSpace && $0.email.lowercased() != me },
                      hint: "Au propriul spațiu. Din spațiul vostru văd doar ce partajați.")
                Section {
                    if sent { InvitationSent() }
                    Button { sent = false; inviting = true } label: {
                        Label("Invită pe cineva", systemImage: "person.badge.plus")
                    }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
                }
                .listRowBackground(Color.clear)
            }
        }
        .refreshable { await profile.refreshMembers(isAdmin: admin) }
        .sheet(isPresented: $inviting) {
            if admin { InviteSheet(sent: $sent) }
        }
    }

    @ViewBuilder private func group(_ title: String, people: [FamilyMember], hint: String) -> some View {
        if !people.isEmpty {
            Section {
                ForEach(people) { member in
                    PersonRow(member: member, isMe: member.email.lowercased() == me, palette: palette)
                }
            } header: {
                Text(title).textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
            } footer: {
                Text(hint).foregroundStyle(palette.muted)
            }
            .profileRows(night)
        }
    }
}

private struct PersonRow: View {
    let member: FamilyMember
    let isMe: Bool
    let palette: FamilyPalette
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dynamicTypeSize) private var size
    @State private var sending = false
    @State private var feedback: String?
    @State private var failed = false

    private var status: String {
        if isMe { return "Tu · administrator" }
        if member.pending { return "Invitație în așteptare" }
        return member.sameSpace ? "Vede și modifică tot" : "Vede doar ce partajezi"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                if !size.isAccessibilitySize {
                    Text(String(member.email.prefix(1)).uppercased())
                        .font(.headline).foregroundStyle(palette.accent)
                        .frame(width: 44, height: 44)
                        .background(palette.secondarySurface, in: Circle())
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(member.email).font(.ktBodyEmphasis).foregroundStyle(palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(status).font(.ktFootnote).foregroundStyle(palette.muted)
                }
            }
            .accessibilityElement(children: .combine)
            if member.pending && !isMe {
                if let feedback {
                    Text(feedback).font(.ktFootnote).foregroundStyle(failed ? Theme.danger : palette.accent)
                }
                Button(action: resend) {
                    Label(sending ? "Se retrimite…" : "Retrimite", systemImage: "paperplane")
                        .frame(minHeight: FamilyLayout.target)
                }
                .buttonStyle(.borderless)
                .disabled(sending)
                .accessibilityLabel("Retrimite invitația pentru \(member.email)")
            }
        }
        .padding(.vertical, 4)
    }

    private func resend() {
        guard !sending else { return }
        sending = true
        feedback = nil
        Task {
            defer { sending = false }
            do {
                try await profile.resendInvite(member)
                failed = false
                feedback = "Am retrimis invitația."
            } catch {
                failed = true
                feedback = error.localizedDescription
            }
            if let feedback { AccessibilityNotification.Announcement(feedback).post() }
        }
    }
}
