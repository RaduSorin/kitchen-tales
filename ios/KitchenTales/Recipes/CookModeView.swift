import AudioToolbox
import SwiftUI
import UIKit
import UserNotifications

/// "Gătește pas cu pas", style B, on the notebook paper: close on the left, the microphone for
/// hands-free cooking and the ingredients on the right, the progress segments, "PASUL 3 DIN 8",
/// the step written big in the serif with "Îți trebuie: …" and the step's photo, the timer on a
/// card and the family note on a sticky note; Înapoi and Pasul următor at the bottom.
/// Tapping the left or right of the screen (or swiping) also moves; swipe up for the list.
/// The screen stays on; a timer rings even when the phone is locked.
struct CookModeView: View {
    let session: CookSession
    @Environment(RecipeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var step: Int
    @State private var finished = false
    @State private var showsIngredients = false
    @State private var have: Set<Int> = []
    @State private var note = ""
    @State private var timers: CookTimers
    @State private var handsFree = HandsFree()
    @State private var confirmsClose = false

    init(session: CookSession) {
        self.session = session
        let saved = CookProgress.step(session.recipe.id) ?? 0
        let start = LaunchOptions.screen == "cook" ? 2 : LaunchOptions.screen == "cook-ingredients" ? 0 : saved
        _step = State(initialValue: min(max(0, start), max(0, session.recipe.steps.count - 1)))
        _timers = State(initialValue: CookTimers(recipe: session.recipe))
        _showsIngredients = State(initialValue: LaunchOptions.screen == "cook-ingredients")
    }

    private var recipe: Recipe { session.recipe }
    private var factor: Double {
        recipe.servings.flatMap { base in session.servings.map { Double($0) / Double(base) } } ?? 1
    }

    var body: some View {
        ZStack {
            Theme.Cook.page.ignoresSafeArea()
            if recipe.steps.isEmpty {
                EmptyStateView(symbol: "list.number", title: "Fără pași", message: "Rețeta nu are pași de urmat.")
                    .overlay(alignment: .topTrailing) { closeButton.padding(.trailing, 16) }
            } else if finished {
                finish
            } else {
                stepScreen
            }
        }
        .sheet(isPresented: $showsIngredients) { ingredientsSheet.preferredColorScheme(.light) }
        // This screen keeps the system fonts, whatever the rest of the app uses.
        .environment(\.font, nil)
        .environment(\.systemType, true)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            trackBadge(.cookOpened)
            if LaunchOptions.screen == "cook" { timers.startDemo(step: step) }
            CookTimers.live = timers
            handsFree.onCommand = { command($0) }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            handsFree.stop()
            // Nothing can stop a timer once the screen is gone: no notification or Lock Screen
            // clock may outlive it.
            timers.cancelAll()
        }
        .confirmationDialog(closeQuestion, isPresented: $confirmsClose, titleVisibility: .visible) {
            Button(closeAction, role: .destructive) { leave() }
            Button("Rămân", role: .cancel) {}
        } message: {
            Text("Dacă ieși din modul de gătit, nu mai sună.")
        }
        // Back from Settings with notifications turned on: the running timers get theirs.
        .onChange(of: scenePhase) { if scenePhase == .active, timers.notificationsDenied { timers.recheckNotifications() } }
        .onChange(of: step) { if handsFree.on { handsFree.say(stepSpeech(step)) } }
        // "Pasul 4" on the Lock Screen when a timer has rung.
        .onChange(of: timers.requestedStep) {
            guard let asked = timers.requestedStep else { return }
            timers.requestedStep = nil
            guard asked >= 0, asked < recipe.steps.count else { return }
            withAnimation(.snappy) { finished = false; step = asked }
            CookProgress.set(recipe.id, step: asked)
        }
        .onChange(of: finished) { if handsFree.on, finished { handsFree.say("Poftă bună! Ai terminat \(recipe.title).") } }
        .statusBarHidden()
    }

    // MARK: A step

    private var stepScreen: some View {
        let forStep = recipe.ingredients(forStep: step) + recipe.tools(forStep: step)
        return ZStack {
            // Tap the left third to go back, the rest to go on (the web's cook-zones).
            GeometryReader { g in
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).frame(width: g.size.width * 0.3)
                        .onTapGesture { go(-1) }
                        .accessibilityLabel("Pasul anterior").accessibilityAddTraits(.isButton)
                    Color.clear.contentShape(Rectangle()).frame(width: g.size.width * 0.7)
                        .onTapGesture { go(1) }
                        .accessibilityLabel("Pasul următor").accessibilityAddTraits(.isButton)
                }
            }
            .padding(.top, 90)
            .ignoresSafeArea()
            VStack(spacing: 0) {
                top
                ScrollView {
                    panel(forStep).padding(.vertical, 22)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                bottomLinks
                stepButtons
            }
        }
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            let dx = value.translation.width, dy = value.translation.height
            if abs(dy) > 60, abs(dy) > abs(dx) {
                if dy < 0 { showsIngredients = true }
            } else if abs(dx) > 60 {
                go(dx < 0 ? 1 : -1)
            }
        })
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                closeButton
                Spacer(minLength: 4)
                micButton
                Button { showsIngredients = true } label: { roundGlyph("list.bullet") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ingrediente")
            }
            HStack(spacing: 4) {
                ForEach(0..<recipe.steps.count, id: \.self) { i in
                    Capsule().fill(i <= step ? Theme.Cook.accent : Theme.Cook.ink.opacity(0.12)).frame(height: 4)
                }
            }
            .animation(.snappy, value: step)
            .accessibilityElement()
            .accessibilityLabel("Pasul \(step + 1) din \(recipe.steps.count)")
            let others = otherTimers
            if !others.isEmpty {
                HStack(spacing: 6) {
                    ForEach(others, id: \.self) { k in
                        let left = timers.left(k)
                        Button { withAnimation(.snappy) { step = k }; CookProgress.set(recipe.id, step: k) } label: {
                            Text("Pasul \(k + 1) · \(left == 0 ? "gata!" : RecipeText.clock(left))")
                                .font(.system(.footnote, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Theme.Cook.accent)
                                .padding(.horizontal, 14).frame(height: 36)
                                .background(Capsule().fill(Theme.Cook.accent.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .foregroundStyle(Theme.Cook.text)
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    /// A round glass button, like the system's bar buttons.
    private func roundGlyph(_ symbol: String, tint: Color = Theme.Cook.text) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(.regularMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Theme.Cook.border.opacity(0.8), lineWidth: 0.5))
            .contentShape(Circle())
    }

    /// Other steps whose timer runs or has rung.
    private var otherTimers: [Int] {
        timers.timers.filter { $0.key != step && ($0.value.endsAt != nil || $0.value.left == 0) }.keys.sorted()
    }

    private var micButton: some View {
        Button { toggleHandsFree() } label: {
            roundGlyph(handsFree.on ? "mic.fill" : "mic", tint: handsFree.on ? Theme.Cook.accent : Theme.Cook.text)
                .symbolEffect(.pulse, isActive: handsFree.listening)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(handsFree.on ? "Oprește gătitul fără mâini" : "Gătește fără mâini: citesc pașii și te ascult")
    }

    private var closeButton: some View {
        Button { close() } label: { roundGlyph("xmark") }
        .buttonStyle(.plain)
        .accessibilityLabel("Închide modul de gătit")
    }

    /// The step, big: "PASUL 1 DIN 8", the text in the serif, what it needs, its photo, the timer
    /// and the family note.
    private func panel(_ forStep: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if handsFree.on || handsFree.error != nil { listenBox }
            Text("Pasul \(step + 1) din \(recipe.steps.count)".uppercased(with: Locale(identifier: "ro")))
                .font(.system(.caption, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.Cook.muted)
            Text(recipe.steps[step])
                .font(.system(Self.stepStyle(recipe.steps[step]), design: .serif))
                .foregroundStyle(Theme.Cook.text)
                .lineSpacing(1)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .id(step)
                .transition(.opacity)
            if !forStep.isEmpty {
                let needs = Self.needs(forStep, factor: factor)
                (Text("Îți trebuie: ").foregroundStyle(Theme.Cook.text.opacity(0.75))
                 + Text(needs)
                    .font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.Cook.text))
                    .font(.system(.subheadline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let key = recipe.stepPhoto(step) {
                RecipePhoto(recipe: recipe, key: key, cornerRadius: 14)
                    .frame(height: 190)
                    .id("photo-\(step)")
            }
            TimerBox(timers: timers, step: step)
            if let note = recipe.stickyNote {
                StickyNote(text: note, tilt: -2, width: 200)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
    }

    /// "2 cepe, 1 morcov": what the step uses, scaled to the portions.
    static func needs(_ lines: [String], factor: Double) -> String {
        lines.map { RecipeText.scaleIngredient($0, factor: factor) }.joined(separator: ", ")
    }

    /// Short steps big, long ones smaller, so a step usually fits without scrolling.
    static func stepStyle(_ text: String) -> Font.TextStyle {
        switch text.count {
        case ..<90: .largeTitle
        case ..<180: .title
        case ..<300: .title2
        default: .title3
        }
    }

    /// Înapoi and the wide "Pasul următor" (or "Gata" on the last step).
    private var stepButtons: some View {
        let last = step == recipe.steps.count - 1
        return HStack(spacing: 10) {
            if step > 0 {
                Button("Înapoi") { go(-1) }
                    .buttonStyle(.ktSecondary)
            }
            Button(last ? "Gata" : "Pasul următor") { go(1) }
                .buttonStyle(.ktPrimaryWide)
                .accessibilityLabel(last ? "Am terminat" : "Pasul următor")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    /// "Pune un timer", when the step has one that is not set yet.
    @ViewBuilder private var bottomLinks: some View {
        if timers.duration(step) > 0, timers.timers[step] == nil {
            Button { timers.start(step) } label: {
                Label("Pune un timer", systemImage: "timer")
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(Theme.Cook.accent)
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .padding(.bottom, 6)
        }
    }

    private var listenBox: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let error = handsFree.error {
                Text(error).foregroundStyle(Color(hex: 0xFF9F9F))
            } else {
                Text(handsFree.listening ? "Te ascult" : "Pornesc microfonul…")
                    .font(.system(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.Cook.accent)
                Text(handsFree.heard.isEmpty ? "„următorul” · „înapoi” · „repetă” · „ingrediente” · „pornește timerul”" : "„\(handsFree.heard)”")
                    .foregroundStyle(Theme.Cook.muted)
                    .lineLimit(2)
            }
        }
        .font(.system(.footnote))
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.Cook.accent.opacity(0.12)))
    }

    // MARK: Ingredients

    /// The checklist, the ones this step uses first ("Pentru pasul 2", then "Toată rețeta").
    private var ingredientsSheet: some View {
        let forStep = Set(recipe.ingredients(forStep: step))
        let lines = Array(recipe.ingredients.enumerated())
        let first = lines.filter { forStep.contains($0.element) }
        let rest = lines.filter { !forStep.contains($0.element) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.servings.map { "Ingrediente · \($0) porții" } ?? "Ingrediente")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(Theme.Cook.text)
                    .padding(.bottom, 8)
                if !first.isEmpty {
                    sheetLabel("Pentru pasul \(step + 1)")
                    ForEach(first, id: \.offset) { checkRow($0.offset, $0.element) }
                    sheetLabel("Toată rețeta").padding(.top, 10)
                }
                ForEach(rest, id: \.offset) { item in
                    if RecipeText.isHeading(item.element) {
                        sheetLabel(item.element.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ":", with: "")).padding(.top, 10)
                    } else {
                        checkRow(item.offset, item.element)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 20)
        }
        .background(Theme.Cook.page)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func sheetLabel(_ text: String) -> some View {
        Text(text.uppercased(with: Locale(identifier: "ro")))
            .font(.system(.caption, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(Theme.Cook.muted)
            .padding(.vertical, 4)
    }

    private func checkRow(_ k: Int, _ line: String) -> some View {
        let on = have.contains(k)
        return Button {
            Haptics.select()
            if on { have.remove(k) } else { have.insert(k) }
        } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(on ? Theme.Cook.accent : Theme.Cook.text.opacity(0.45), lineWidth: 1.6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(on ? Theme.Cook.accent : .clear))
                    .overlay { if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.Cook.onAccent) } }
                    .frame(width: 22, height: 22)
                Text(RecipeText.scaleIngredient(line, factor: factor))
                    .font(.body)
                    .foregroundStyle(on ? Theme.Cook.muted : Theme.Cook.text)
                    .strikethrough(on, color: Theme.Cook.muted)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: The end

    private var finish: some View {
        VStack(spacing: 18) {
            HStack { Spacer(); closeButton }.padding(.top, 10)
            Spacer()
            Group {
                if recipe.hasPhoto {
                    RecipePhoto(recipe: recipe, cornerRadius: 0).frame(width: 150, height: 150).clipShape(Circle())
                } else {
                    RecipeLabelDrawing(kind: RecipeLabel.kind(recipe.category)).frame(width: 110, height: 110)
                }
            }
            .accessibilityHidden(true)
            Text("Poftă bună!").font(.system(.largeTitle, design: .serif, weight: .semibold)).foregroundStyle(Theme.Cook.text)
            Text("Ai terminat \(recipe.title).").font(.callout).foregroundStyle(Theme.Cook.muted).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                Text("O notă pentru data viitoare? (opțional)").font(.footnote).foregroundStyle(Theme.Cook.muted)
                TextField("ex. mai puțină sare, copilului i-a plăcut", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                    .font(.body)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Theme.Cook.surface2))
            }
            .padding(.top, 10)
            Spacer()
            Button(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Gata" : "Salvează nota și închide") {
                Task {
                    let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { await store.addNote(recipe.id, text: text) }
                    dismiss()
                }
            }
            .buttonStyle(.ktPrimaryWide)
            Button("Înapoi la ultimul pas") { withAnimation(.snappy) { finished = false } }
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.Cook.accent)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
        .task {
            CookProgress.set(recipe.id, step: nil)
            timers.cancelAll()
            await store.markCooked(recipe.id)
            trackBadge(.cookFinished)
        }
    }

    // MARK: Moving and voice

    private func go(_ delta: Int) {
        showsIngredients = false
        let next = step + delta
        if next >= recipe.steps.count {
            withAnimation(.snappy) { finished = true }
            Haptics.success()
            return
        }
        guard next >= 0 else { return }
        Haptics.select()
        withAnimation(.snappy) { step = next }
        CookProgress.set(recipe.id, step: next)
    }

    private var closeQuestion: String {
        let n = timers.activeCount
        return n > 1 ? "Ai \(n) timere pornite" : "Ai un timer pornit"
    }

    private var closeAction: String {
        timers.activeCount > 1 ? "Ieși și oprește timerele" : "Ieși și oprește timerul"
    }

    /// The close button: asks first while a timer still counts, since leaving stops it.
    private func close() {
        if timers.activeCount > 0 {
            Haptics.warning()
            confirmsClose = true
        } else {
            leave()
        }
    }

    private func leave() {
        if !finished { CookProgress.set(recipe.id, step: step > 0 ? step : nil) }
        timers.cancelAll()
        dismiss()
    }

    private func stepSpeech(_ k: Int) -> String {
        let d = RecipeText.detectDuration(recipe.steps[k])
        return "Pasul \(k + 1). \(recipe.steps[k])" + (d > 0 ? " Are un timer de \(CookCommand.spokenDuration(d)). Spune: pornește timerul." : "")
    }

    private func toggleHandsFree() {
        Haptics.tap()
        if handsFree.on {
            handsFree.stop()
            return
        }
        handsFree.start()
        let lead = "Te ascult. Spune: următorul, înapoi, repetă, ingrediente sau pornește timerul."
        handsFree.say(finished ? lead : "\(lead) \(stepSpeech(step))")
    }

    private func command(_ c: CookCommand) {
        switch c {
        case .next:
            go(1)
            trackBadge(.handsFree)
        case .prev:
            if finished { withAnimation(.snappy) { finished = false } } else { go(-1) }
        case .repeatStep: handsFree.say(finished ? "Poftă bună!" : stepSpeech(step))
        case .ingredients:
            let forStep = recipe.ingredients(forStep: step)
            let list = forStep.isEmpty ? recipe.ingredients.filter { !RecipeText.isHeading($0) } : forStep
            handsFree.say(list.isEmpty ? "Rețeta nu are ingrediente scrise."
                          : "\(forStep.isEmpty ? "Ingrediente" : "Pentru pasul \(step + 1)"): \(list.map { RecipeText.scaleIngredient($0, factor: factor) }.joined(separator: ", ")).")
        case .timer:
            let total = timers.duration(step)
            if total == 0 { handsFree.say("Pasul acesta nu are timer.") }
            else if !timers.isRunning(step) {
                let left = timers.left(step)
                if left == 0 { timers.reset(step) }
                timers.start(step)
                handsFree.say("Am pornit timerul de \(CookCommand.spokenDuration(left > 0 ? left : total)).")
            }
        case .pause:
            if timers.isRunning(step) { timers.pause(step); handsFree.say("Am oprit timerul.") }
        case .step(let n):
            if n >= 1, n <= recipe.steps.count {
                finished = false
                showsIngredients = false
                withAnimation(.snappy) { step = n - 1 }
                CookProgress.set(recipe.id, step: n - 1)
            } else {
                handsFree.say("Rețeta are \(recipe.steps.count) pași.")
            }
        case .stop:
            handsFree.stop()
            handsFree.say("Gata, nu mai ascult.")
        }
    }
}

/// Lays its children out in rows, wrapping to the next row when one is full.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { y += row + spacing; x = 0; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { y += row + spacing; x = bounds.minX; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// The timers of one cooking session, a step each. A running timer keeps its end time, so it
/// keeps counting while you move between steps or lock the phone; a notification rings at the end.
@MainActor @Observable
final class CookTimers {
    struct Running: Hashable { var total: Int; var left: Int; var endsAt: Date? }

    private(set) var timers: [Int: Running] = [:]
    private(set) var now = Date()
    /// Notifications were refused: a timer then rings only while the app is open.
    private(set) var notificationsDenied = false
    @ObservationIgnored private let recipe: Recipe
    @ObservationIgnored private var ticker: Timer?

    /// The session on screen, for the Lock Screen buttons (Pauză, +1 min) of its Live Activity.
    static weak var live: CookTimers?

    /// A step asked for from the Lock Screen ("Pasul 4"), for the screen to move to.
    var requestedStep: Int?

    init(recipe: Recipe) { self.recipe = recipe }

    func duration(_ step: Int) -> Int {
        guard step < recipe.steps.count else { return 0 }
        return RecipeText.detectDuration(recipe.steps[step])
    }

    func left(_ step: Int) -> Int {
        guard let t = timers[step] else { return duration(step) }
        guard let end = t.endsAt else { return t.left }
        return max(0, Int(end.timeIntervalSince(now).rounded(.up)))
    }

    func isRunning(_ step: Int) -> Bool { timers[step]?.endsAt != nil }

    /// Timers still counting or paused part way (not the ones that have rung).
    var activeCount: Int { timers.values.filter { $0.endsAt != nil || $0.left > 0 }.count }

    func start(_ step: Int) {
        let total = duration(step)
        guard total > 0 else { return }
        let left = timers[step].map { $0.endsAt == nil && $0.left > 0 ? $0.left : total } ?? total
        let end = Date().addingTimeInterval(TimeInterval(left))
        timers[step] = Running(total: total, left: left, endsAt: end)
        trackBadge(.timers(running: timers.values.filter { $0.endsAt != nil }.count))
        tick()
        schedule(step, at: end)
        Haptics.tap()
        syncActivity()
    }

    /// "+1 min" (from the Lock Screen too): a minute more on a running or paused timer, or a new
    /// minute on one that has rung.
    func addMinute(_ step: Int) {
        guard let t = timers[step] else { return }
        if let end = t.endsAt {
            let later = end.addingTimeInterval(60)
            timers[step] = Running(total: t.total + 60, left: t.left, endsAt: later)
            cancel(step)
            schedule(step, at: later)
        } else if t.left > 0 {
            timers[step] = Running(total: t.total + 60, left: t.left + 60, endsAt: nil)
        } else {
            let end = Date().addingTimeInterval(60)
            timers[step] = Running(total: 60, left: 60, endsAt: end)
            schedule(step, at: end)
            tick()
        }
        syncActivity()
    }

    func pause(_ step: Int) {
        guard var t = timers[step], t.endsAt != nil else { return }
        t.left = left(step)
        t.endsAt = nil
        timers[step] = t
        cancel(step)
        Haptics.tap()
        syncActivity()
    }

    func reset(_ step: Int) {
        timers[step] = nil
        cancel(step)
        syncActivity()
    }

    /// Notifications may have been turned on in Settings: schedule the running timers' rings.
    func recheckNotifications() {
        Task { [weak self] in
            let status = await withCheckedContinuation { (done: CheckedContinuation<UNAuthorizationStatus, Never>) in
                UNUserNotificationCenter.current().getNotificationSettings { done.resume(returning: $0.authorizationStatus) }
            }
            guard let self, status == .authorized || status == .provisional else { return }
            self.notificationsDenied = false
            for (step, t) in self.timers { if let end = t.endsAt { self.schedule(step, at: end) } }
        }
    }

    func cancelAll() {
        for step in timers.keys { cancel(step) }
        timers = [:]
        ticker?.invalidate()
        CookLiveActivity.end()
    }

    /// Screenshots: the step's timer running with a few minutes gone.
    func startDemo(step: Int) {
        let total = duration(step)
        guard total > 0 else { return }
        timers[step] = Running(total: total, left: 702, endsAt: Date().addingTimeInterval(702))
        tick()
    }

    private func tick() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
    }

    private func update() {
        now = Date()
        for (step, t) in timers {
            guard let end = t.endsAt, end <= now else { continue }
            timers[step] = Running(total: t.total, left: 0, endsAt: nil)
            // It ran out while the phone was locked or the app was away: followed from the lock screen.
            if now.timeIntervalSince(end) > 3 { trackBadge(.lockTimer) }
            // The app is open: ring here (the notification only shows when it is in the background).
            AudioServicesPlayAlertSound(SystemSoundID(1005))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            syncActivity()
        }
        if !timers.values.contains(where: { $0.endsAt != nil }) { ticker?.invalidate() }
    }

    private func id(_ step: Int) -> String { "cook-\(recipe.id)-\(step)" }

    /// The Lock Screen and Dynamic Island copy of the timers.
    private func syncActivity() {
        guard LaunchOptions.demoAccount == nil else { return }
        CookLiveActivity.sync(recipe: recipe, clocks: timers.map { step, t in
            let text = step < recipe.steps.count ? CookActivityText.split(recipe.steps[step]) : (title: "Pasul \(step + 1)", detail: "")
            return CookTimerAttributes.Clock(step: step, title: text.title, detail: text.detail,
                                             total: max(t.total, 1), endsAt: t.endsAt, left: t.endsAt == nil ? t.left : left(step))
        })
    }

    private func schedule(_ step: Int, at end: Date) {
        let center = UNUserNotificationCenter.current()
        let id = id(step)
        let title = recipe.title
        let interval = max(1, end.timeIntervalSinceNow)
        Task { [weak self] in
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            self?.notificationsDenied = !granted
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Gata timerul"
            content.body = "\(title) · pasul \(step + 1)"
            content.sound = .default
            let request = UNNotificationRequest(identifier: id, content: content,
                                                trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
            try? await center.add(request)
        }
    }

    private func cancel(_ step: Int) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(step)])
    }
}

/// The timer inside the step card (the web's cook-timer): the time big on a light bar, and a
/// gold Pornește / Pauză / Continuă / Din nou button.
private struct TimerBox: View {
    let timers: CookTimers
    let step: Int

    var body: some View {
        let total = timers.duration(step)
        // Shown once the timer is set ("Pune un timer" at the bottom sets it).
        if total > 0, timers.timers[step] != nil {
            let left = timers.left(step)
            let running = timers.isRunning(step)
            let done = left == 0
            let action = running ? "Pauză" : done ? "Din nou" : left < total ? "Continuă" : "Pornește"
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 14) {
                    Image(systemName: "timer")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Theme.Cook.muted)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Theme.Cook.surface2))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Cronometru").font(.footnote).foregroundStyle(Theme.Cook.muted)
                        Text(done ? "Gata!" : RecipeText.clock(left))
                            .font(.system(.title, weight: .semibold).monospacedDigit())
                            .foregroundStyle(done ? Theme.Cook.accent : Theme.Cook.text)
                            .contentTransition(.numericText(countsDown: true))
                            .phaseAnimator(done ? [false, true] : [false]) { view, on in
                                view.scaleEffect(on ? 1.06 : 1, anchor: .leading)
                            } animation: { _ in .easeInOut(duration: 0.5) }
                    }
                    Spacer(minLength: 4)
                    Button {
                        if running { timers.pause(step) } else if done { timers.reset(step) } else { timers.start(step) }
                    } label: {
                        Text(action)
                            .font(.system(.callout, weight: .semibold))
                            .foregroundStyle(Theme.Cook.accent)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 40)
                            .background(Capsule().fill(Theme.Cook.accent.opacity(0.12)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(running ? "Timer, mai sunt \(RecipeText.clock(left)). \(action)" : "Timer de \(RecipeText.clock(total)). \(action)")
                }
                if running, timers.notificationsDenied {
                    NotificationsOffNote().padding(.leading, 54)
                } else if running {
                    Text("Sună și cu telefonul blocat, chiar dacă ieși din aplicație.")
                        .font(.system(.caption))
                        .foregroundStyle(Theme.Cook.muted)
                        .padding(.leading, 54)
                }
            }
            .padding(14)
            .background(Theme.Cook.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .animation(.snappy, value: left)
        }
    }
}

/// Under a running timer when notifications are refused: it rings only while the app is open.
private struct NotificationsOffNote: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Notificările sunt oprite, așa că timerul sună doar cât ții aplicația deschisă.",
                  systemImage: "bell.slash")
                .font(.system(.caption))
                .foregroundStyle(Theme.Cook.text)
            Button("Pornește notificările în Setări") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .font(.system(.caption, weight: .semibold))
            .foregroundStyle(Theme.Cook.accent)
            .buttonStyle(.plain)
            .frame(minHeight: 44, alignment: .leading)
        }
    }
}
