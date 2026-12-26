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
            .overlay {
                if leaving {
                    KidPinOverlay(retryFace: retryFace, unlocked: { leavePin { kid.exit() } }, close: { leavePin {} })
                        .transition(.asymmetric(insertion: .identity, removal: .opacity))
                }
            }
            .background { KidLockPresenter() }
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

    private func leavePin(_ then: () -> Void) {
        withAnimation(.easeOut(duration: 0.2)) { leaving = false }
        then()
    }

    /// The face key on the PIN pad: try Face ID again from there.
    private var retryFace: (() -> Void)? {
        guard ParentCheck.available else { return nil }
        return {
            Task {
                if await ParentCheck.ask() == .passed { Haptics.success(); leavePin { kid.exit() } }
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
            let left = kid.left(now: context.date)
            HStack(spacing: 8) {
                KidTimeRing(fill: left.map { KidTimeRing.fill(left: $0, total: kid.total) })
                    .accessibilityLabel("Ieși din modul copil")
                if let left {
                    Text("\(max(0, Int((left / 60).rounded(.up)))) min").monospacedDigit()
                } else {
                    Text("Mod copil")
                }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .foregroundStyle(FamilyPalette.stories.accent)
            .frame(minHeight: FamilyLayout.target)
            .background(FamilyPalette.stories.surface, in: Capsule())
            .contentShape(Capsule())
            .accessibilityElement(children: .combine)
        }
    }
}

/// The lock inside a ring that empties as the time passes.
struct KidTimeRing: View {
    /// 0...1, or nil without a limit.
    let fill: Double?

    var body: some View {
        ZStack {
            if let fill {
                Circle().stroke(.primary.opacity(0.2), lineWidth: 3)
                Circle().trim(from: 0, to: fill)
                    .stroke(.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold))
        }
        .frame(width: 28, height: 28)
    }

    static func fill(left: TimeInterval, total: TimeInterval) -> Double {
        total > 0 ? min(1, max(0, left / total)) : 0
    }
}

/// The parent's PIN, growing out of the lock at the top left.
private struct KidPinOverlay: View {
    let retryFace: (() -> Void)?
    let unlocked: () -> Void
    let close: () -> Void
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.35))
                .ignoresSafeArea()
                .opacity(open ? 1 : 0)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            ScrollView { card.padding(.top, FamilyLayout.target + 8) }
                .scrollBounceBehavior(.basedOnSize)
                .scaleEffect(open || reduceMotion ? 1 : 0.12, anchor: UnitPoint(x: 0.14, y: 0.03))
                .opacity(open ? 1 : 0)
        }
        .environment(\.colorScheme, .dark)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { open = true }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            KidPinGate(title: "PIN-ul de părinte", unlocked: unlocked, retryFace: retryFace)
            Button("Rămâne la copil", action: close)
                .font(.headline)
                .foregroundStyle(FamilyPalette.stories.muted)
                .frame(minHeight: FamilyLayout.target)
        }
        .padding(.vertical, 8)
        .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .softShadow()
        .frame(maxWidth: 420)
        .padding(.horizontal, FamilyLayout.gutter)
        .frame(maxWidth: .infinity)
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
    @State private var wrong = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = kid.pinWait(now: context.date)
            PinPad(title: title, message: wait > 0 ? "Prea multe încercări. Mai așteaptă \(wait) s." : message, disabled: wait > 0,
                   faceAction: retryFace, palette: .stories, shakes: wrong) { pin in
                if kid.tryPin(pin, check: profile.checkPin) {
                    Haptics.success()
                    unlocked()
                } else {
                    Haptics.warning()
                    wrong += 1
                    message = "PIN greșit. Încearcă din nou."
                }
            }
        }
    }
}

/// Shows the lock page without the usual slide: it draws its own night over the stories.
private struct KidLockPresenter: View {
    @Environment(KidMode.self) private var kid

    var body: some View {
        Color.clear
            .fullScreenCover(isPresented: Binding(get: { kid.locked }, set: { _ in })) {
                KidLockScreen().presentationBackground(.clear)
            }
            .transaction(value: kid.locked) { $0.disablesAnimations = true }
    }
}

/// The time ran out: the moon rises over the stories, the story is paused and only a parent
/// (Face ID, or the PIN) opens the app again, with more time or out of kid mode.
private struct KidLockScreen: View {
    @Environment(KidMode.self) private var kid
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var parent = false
    /// "Folosește PIN-ul", or Face ID did not recognise the face: the number pad shows.
    @State private var usesPin = false
    @State private var night = false

    var body: some View {
        ZStack {
            NightSky()
            ScrollView {
                VStack(spacing: 24) {
                    if !pinShows {
                        NightMoon(size: 128)
                            .scaleEffect(night ? 1 : 0.7)
                            .offset(y: night ? 0 : 90)
                            .padding(.top, 48)
                            .padding(.bottom, 24)
                    }
                    words
                    if pinShows { pinGate }
                }
                .padding(.horizontal, FamilyLayout.gutter)
                .padding(.vertical, FamilyLayout.section)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                if !pinShows {
                    actions
                        .padding(.horizontal, FamilyLayout.gutter)
                        .padding(.bottom, 16)
                        .frame(maxWidth: 620)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .multilineTextAlignment(.center)
        .mask {
            Circle().frame(width: 2600, height: 2600)
                .scaleEffect(night || reduceMotion ? 1 : 0.001)
                .offset(y: -200)
                .ignoresSafeArea()
        }
        .opacity(night || !reduceMotion ? 1 : 0)
        .environment(\.colorScheme, .dark)
        .onAppear {
            withAnimation(.spring(response: 0.95, dampingFraction: 1)) { night = true }
        }
    }

    private var pinShows: Bool { !parent && (usesPin || !ParentCheck.available) }

    private var words: some View {
        VStack(spacing: 8) {
            Text(parent ? "Cât mai ascultă?" : "Gata pentru azi")
                .font(.ktKidsTitle).foregroundStyle(FamilyPalette.stories.ink)
                .accessibilityAddTraits(.isHeader)
            Text(parent ? "Alege cât mai rămâne telefonul la copil." : "Poveștile se odihnesc acum. Cheamă un părinte.")
                .font(.ktKidsBody).foregroundStyle(FamilyPalette.stories.muted)
        }
        .contentTransition(.opacity)
    }

    private var pinGate: some View {
        KidPinGate(title: "PIN-ul de părinte", unlocked: passed, retryFace: retryFace)
            .background(FamilyPalette.stories.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .frame(maxWidth: 420)
            .transition(.opacity)
    }

    @ViewBuilder private var actions: some View {
        if parent {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach([10, 20, 30], id: \.self) { minutes in
                        KidMoreTimeButton(minutes: minutes) { wake { kid.extend(minutes: minutes) } }
                    }
                }
                Button("Ieși din modul copil") { wake { kid.exit() } }.buttonStyle(StoryActionStyle(primary: false))
            }
        } else {
            VStack(spacing: 8) {
                Button { Task { await askFace() } } label: {
                    Label("Sunt părinte", systemImage: ParentCheck.symbol)
                }
                .buttonStyle(StoryActionStyle())
                Button("Folosește PIN-ul") { withAnimation(.snappy) { usesPin = true } }
                    .buttonStyle(StoryActionStyle(primary: false))
            }
        }
    }

    private func passed() {
        withAnimation(.snappy) { parent = true }
    }

    /// The night draws back into the moon, then kid mode goes on or ends.
    private func wake(_ then: @escaping () -> Void) {
        guard night else { return }
        withAnimation(.spring(response: 0.6, dampingFraction: 1)) { night = false } completion: { then() }
    }

    private func askFace() async {
        switch await ParentCheck.ask() {
        case .passed: Haptics.success(); passed()
        case .usePin: withAnimation(.snappy) { usesPin = true }
        case .cancelled: break
        }
    }

    private var retryFace: (() -> Void)? {
        guard ParentCheck.available else { return nil }
        return { Task { await askFace() } }
    }
}

private struct KidMoreTimeButton: View {
    let minutes: Int
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous)
        Button(action: action) {
            VStack(spacing: 4) {
                Text("\(minutes)").font(.title.bold()).monospacedDigit()
                Text("minute").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(FamilyPalette.stories.ink)
            .frame(maxWidth: .infinity, minHeight: 92)
            .background(FamilyPalette.stories.secondarySurface, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Încă \(minutes) minute")
    }
}
