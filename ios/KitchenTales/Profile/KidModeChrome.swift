import SwiftUI

extension View {
    /// In kid mode: a small lock with the time left at the top left (where the Rețete / Povești
    /// switch was; Face ID or the PIN takes you out), the lock screen when the time runs out, and
    /// the capsule when the child turns the volume past the ceiling.
    func kidModeChrome() -> some View { modifier(KidModeChrome()) }
}

@MainActor private struct KidModeChrome: ViewModifier {
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @State private var leaving = false

    func body(content: Content) -> some View {
        // Above the tabs, not a safe area inset over them: iOS 27 does not pass that inset on to
        // the screens inside a TabView, and the bar covered their titles.
        VStack(spacing: 0) {
            if kid.active {
                Button { Task { await leave() } } label: { KidBadge() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("Ieși din modul copil")
                    .padding(.horizontal, FamilyLayout.gutter)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FamilyPalette.stories.paper)
            }
            content.kidQueueChoice()
        }
            .sheet(isPresented: $leaving) {
                ScrollView {
                    KidPinGate(title: "PIN-ul de părinte", unlocked: { kid.exit(); leaving = false }, retryFace: retryFace)
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .storyPaper()
                .presentationDetents([.large])
            }
            .fullScreenCover(isPresented: Binding(get: { kid.locked }, set: { _ in })) {
                KidLockScreen()
            }
            .volumeCapNotice()
    }

    /// Face ID first when it is on and the phone has it; the PIN when it does not recognise you.
    private func leave() async {
        guard ParentCheck.available else { leaving = true; return }
        switch await ParentCheck.ask() {
        case .passed: Haptics.success(); kid.exit()
        case .usePin: leaving = true
        case .cancelled: break
        }
    }

    /// The face key on the PIN pad: try Face ID again from there.
    private var retryFace: (() -> Void)? {
        guard ParentCheck.available else { return nil }
        return {
            Task {
                if await ParentCheck.ask() == .passed { Haptics.success(); kid.exit(); leaving = false }
            }
        }
    }
}

extension View {
    /// "Volumul maxim pentru Matei": shown for a moment at the top when the child turns the
    /// phone up past kid mode's ceiling (on the stories and on the player page).
    func volumeCapNotice() -> some View { modifier(VolumeCapNotice()) }
}

@MainActor private struct VolumeCapNotice: ViewModifier {
    @Environment(StoryPlayer.self) private var player
    @Environment(ProfileStore.self) private var profile
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if showing {
                    VolumeCapCapsule(name: profile.settings.childName)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: player.capNotices) {
                withAnimation(.snappy) { showing = true }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    withAnimation(.easeOut(duration: 0.4)) { showing = false }
                }
            }
    }
}

private struct VolumeCapCapsule: View {
    let name: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "headphones").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent)
            Text(Self.label(name)).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.text)
            Capsule().fill(Theme.accent).frame(width: 56, height: 5)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.35)))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    static func label(_ name: String) -> String {
        name.isEmpty ? "Volumul maxim pentru copii" : "Volumul maxim pentru \(name)"
    }
}

private struct KidBadge: View {
    @Environment(KidMode.self) private var kid

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(spacing: 8) {
                Label("Mod copil", systemImage: "lock.fill")
                    .font(.subheadline.bold())
                    .accessibilityLabel("Ieși din modul copil")
                if let left = kid.left(now: context.date) {
                    Text("· \(max(0, Int((left / 60).rounded(.up)))) min")
                        .font(.subheadline).monospacedDigit()
                }
            }
            .foregroundStyle(FamilyPalette.stories.accent)
            .frame(minHeight: FamilyLayout.target)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
    }
}

/// The PIN pad that lets a parent through (with the wait after too many wrong tries).
private struct KidPinGate: View {
    let title: String
    let unlocked: () -> Void
    var retryFace: (() -> Void)?
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @State private var message: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = kid.pinWait(now: context.date)
            PinPad(title: title, message: wait > 0 ? "Prea multe încercări. Mai așteaptă \(wait) s." : message, disabled: wait > 0,
                   faceAction: retryFace) { pin in
                if kid.tryPin(pin, check: profile.checkPin) {
                    Haptics.success()
                    unlocked()
                } else {
                    Haptics.warning()
                    message = "PIN greșit. Încearcă din nou."
                }
            }
        }
    }
}

/// The time ran out: the story is paused and only a parent (Face ID, or the PIN) opens the app
/// again, with more time or out of kid mode.
private struct KidLockScreen: View {
    @Environment(KidMode.self) private var kid
    @State private var parent = false
    /// "Folosește PIN-ul", or Face ID did not recognise the face: the number pad shows.
    @State private var usesPin = false

    var body: some View {
        ScrollView {
            if parent {
                VStack(spacing: 16) {
                    Text("Cât mai ascultă?").font(.ktTitle).foregroundStyle(Theme.text)
                    ForEach([10, 20, 30], id: \.self) { m in
                        Button("Încă \(m) minute") { kid.extend(minutes: m) }.buttonStyle(StoryActionStyle())
                    }
                    Button("Ieși din modul copil") { kid.exit() }.buttonStyle(StoryActionStyle(primary: false))
                }
                .padding(.horizontal, FamilyLayout.gutter)
                .padding(.vertical, FamilyLayout.section)
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "moon.stars.fill")
                        .font(.largeTitle).foregroundStyle(FamilyPalette.stories.accent)
                        .accessibilityHidden(true)
                    Text("Gata pentru azi").font(.ktKidsTitle).foregroundStyle(FamilyPalette.stories.ink)
                    Text("Poveștile se odihnesc acum. Cheamă un părinte.")
                        .font(.ktKidsBody).foregroundStyle(FamilyPalette.stories.muted)
                }
                .padding(.horizontal, FamilyLayout.gutter)
                .padding(.top, FamilyLayout.section)
                if ParentCheck.available && !usesPin {
                    VStack(spacing: 16) {
                        Button { Task { await askFace() } } label: {
                            Label("Sunt părinte", systemImage: ParentCheck.symbol)
                        }
                        .buttonStyle(StoryActionStyle())
                        Button("Folosește PIN-ul") { usesPin = true }
                            .buttonStyle(StoryActionStyle(primary: false))
                    }
                    .padding(.horizontal, FamilyLayout.gutter)
                    .padding(.vertical, FamilyLayout.section)
                } else {
                    KidPinGate(title: "PIN-ul de părinte", unlocked: { parent = true }, retryFace: retryFace)
                }
            }
        }
        .multilineTextAlignment(.center)
        .defaultScrollAnchor(.center, for: .alignment)
        .storyPaper()
        .interactiveDismissDisabled()
        .onChange(of: kid.locked) { if !kid.locked { parent = false; usesPin = false } }
    }

    private func askFace() async {
        switch await ParentCheck.ask() {
        case .passed: Haptics.success(); parent = true
        case .usePin: usesPin = true
        case .cancelled: break
        }
    }

    private var retryFace: (() -> Void)? {
        guard ParentCheck.available else { return nil }
        return { Task { await askFace() } }
    }
}
