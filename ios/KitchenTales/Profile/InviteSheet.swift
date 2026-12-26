import Accessibility
import SwiftUI

/// The confirmation belongs to the presenting list, above the profile sheet.
struct InvitationSent: View {
    @Environment(\.profileNight) private var night

    var body: some View {
        Label("Am trimis invitația.", systemImage: "checkmark.circle.fill")
            .font(.ktCallout)
            .foregroundStyle(night ? FamilyPalette.stories.accent : Theme.accent)
            .onAppear { AccessibilityNotification.Announcement("Am trimis invitația.").post() }
    }
}

struct InviteSheet: View {
    @Binding var sent: Bool
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.profileNight) private var night
    @Environment(\.dynamicTypeSize) private var size
    @State private var email = ""
    @State private var separate = true
    @State private var sending = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var address: String? { FamilyMember.invitationAddress(email) }

    var body: some View {
        NavigationStack {
            List {
                addressSection
                accessSection
            }
            .listStyle(.insetGrouped)
            .ktProfileList(night: night)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Invită pe cineva")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Renunță") { dismiss() }.disabled(sending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if sending {
                        ProgressView().accessibilityLabel("Se trimite invitația")
                    } else {
                        Button("Trimite", action: send)
                            .fontWeight(.bold)
                            .disabled(address == nil || auth.account?.isAdmin != true)
                    }
                }
            }
        }
        .tint(palette.accent)
        .interactiveDismissDisabled(sending)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { focused = LaunchOptions.screen != "profile-invite" }
    }

    private var addressSection: some View {
        Section {
            TextField("E-mailul persoanei", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { focused = false }
                .disabled(sending)
                .frame(minHeight: FamilyLayout.target)
                .foregroundStyle(palette.ink)
                .accessibilityLabel("E-mailul persoanei")
                .accessibilityIdentifier("invite.email")
                .onChange(of: email) { error = nil }
        } header: {
            Text("E-mail").font(.ktTitle3).textCase(nil).foregroundStyle(palette.ink)
        } footer: {
            if let error {
                Text(error).foregroundStyle(Theme.danger)
            } else if !email.isEmpty && address == nil {
                Text("Completează adresa de e-mail, inclusiv domeniul.").foregroundStyle(palette.muted)
            }
        }
        .profileRows(night)
    }

    private var accessSection: some View {
        Section {
            choice("Doar ce partajez", "Are un spațiu separat. Din spațiul vostru vede doar rețetele și poveștile partajate.",
                   separateSpace: true)
            choice("Tot, în spațiul nostru", "Poate vedea și modifica rețetele, poveștile, planul și lista de cumpărături.",
                   separateSpace: false)
        } header: {
            Text("Ce acces primește").textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
        } footer: {
            Text("Va primi prin e-mail o parolă temporară pentru prima conectare.").foregroundStyle(palette.muted)
        }
        .profileRows(night)
        .disabled(sending)
    }

    private func choice(_ title: String, _ detail: String, separateSpace: Bool) -> some View {
        let selected = separate == separateSpace
        return Button {
            focused = false
            guard !selected else { return }
            withAnimation(.snappy(duration: 0.22)) { separate = separateSpace }
            error = nil
            Haptics.select()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .contentTransition(.symbolEffect(.replace))
                    .font(size.isAccessibilitySize ? .headline : .title2)
                    .foregroundStyle(selected ? palette.accent : palette.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(palette.ink)
                    Text(detail).font(.ktCallout).foregroundStyle(palette.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: FamilyLayout.target, alignment: .leading)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
        .accessibilityValue(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(separateSpace ? "invite.separate" : "invite.together")
    }

    private func send() {
        guard !sending, auth.account?.isAdmin == true, let address else { return }
        let separateSpace = separate
        focused = false
        sending = true
        error = nil
        Task {
            do {
                try await profile.invite(address, separate: separateSpace)
                sent = true
                Haptics.success()
                dismiss()
            } catch {
                sending = false
                self.error = error.localizedDescription
                AccessibilityNotification.Announcement(error.localizedDescription).post()
                Haptics.warning()
            }
        }
    }
}
