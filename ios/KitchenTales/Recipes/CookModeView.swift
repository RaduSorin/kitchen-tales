import AudioToolbox
import SwiftUI
import UIKit
import UserNotifications

/// One step at a time on plain paper: the text big, what it needs on one line, and the timer and
/// the buttons at the bottom, which stay in place while a long step scrolls.
struct CookModeView: View {
    let session: CookSession
    @Environment(RecipeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var step: Int
    @State private var finished = false
    /// How far the steps are dragged sideways (0 at rest), and how wide the page is.
    @State private var shift: CGFloat = 0
    @State private var pageWidth: CGFloat = 0
    @State private var pageHeight: CGFloat = 0
    @State private var showsIngredients = false
    /// How far below its open place the ingredients panel is.
    @State private var drop: CGFloat = 0
    /// The finger is pulling the ingredients up from the buttons.
    @State private var pulling: Bool?
    @GestureState private var touchingDock = false
    @State private var have: Set<Int> = []
    @FocusState private var writingNote: Bool
    @State private var note = ""
    @State private var savingNote = false
    @State private var noteFailed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var size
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
        RecipeText.servingFactor(base: recipe.servings, selected: session.servings)
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if recipe.steps.isEmpty {
                EmptyStateView(symbol: "list.number", title: "Fără pași", message: "Rețeta nu are pași de urmat.")
                    .overlay(alignment: .topTrailing) { closeButton.padding(.trailing, 16) }
            } else if finished {
                ScrollView { finish }.scrollDismissesKeyboard(.immediately)
                    .transition(.move(edge: .trailing))
            } else {
                stepScreen
                    .transition(.move(edge: .leading))
            }
        }
        .overlay {
            if showsIngredients { ingredientsPanel.transition(.identity) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: { pageHeight = $0 }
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
            withAnimation(Self.glide) { finished = false; step = asked; shift = 0 }
            CookProgress.set(recipe.id, step: asked)
        }
        .onChange(of: finished) { if handsFree.on, finished { handsFree.say("Poftă bună! Ai terminat \(recipe.title).") } }
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
    }

    // MARK: A step

    /// Without a bounce; a little of it only after a flick.
    private static let glide = Animation.spring(response: 0.42, dampingFraction: 0.9)

    private var stepScreen: some View {
        VStack(spacing: 0) {
            top
            CookPages(count: recipe.steps.count, step: step, shift: $shift, width: $pageWidth, onDrop: dropped) { index in
                ScrollView {
                    panel(index).padding(.top, 24).padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            dock
        }
    }

    private func dropped(_ delta: Int) {
        if delta == 0 { withAnimation(Self.glide) { shift = 0 } } else { go(delta) }
    }

    private var top: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                closeButton
                Spacer(minLength: 4)
                micButton
                if !recipe.ingredients.isEmpty {
                    Button { showIngredients() } label: { roundGlyph("list.bullet") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toate ingredientele")
                }
            }
            if recipe.steps.count <= 30 {
                CookBars(count: recipe.steps.count, step: step, shift: shift, width: pageWidth)
            } else {
                ProgressView(value: Double(step + 1), total: Double(recipe.steps.count)).accessibilityHidden(true)
            }
            if !otherTimers.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(otherTimers, id: \.self) { k in
                            let left = timers.left(k)
                            Button {
                                withAnimation(Self.glide) { step = k; shift = 0 }
                                CookProgress.set(recipe.id, step: k)
                            } label: {
                                Text("Pasul \(k + 1) · \(left == 0 ? "gata!" : RecipeText.clock(left))")
                                    .font(.footnote.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(Theme.accent)
                                    .padding(.horizontal, 16).frame(minHeight: 44)
                                    .background(Theme.surface2, in: Capsule())
                            }
                            .buttonStyle(PressableStyle())
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .transition(.opacity)
            }
        }
        .animation(Self.glide, value: otherTimers)
        .foregroundStyle(Theme.text)
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.top, 8)
    }

    /// A round glass button, like the system's bar buttons.
    private func roundGlyph(_ symbol: String, tint: Color = Theme.text) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(Theme.surface2, in: Circle())
            .overlay(Circle().strokeBorder(Theme.border.opacity(0.8), lineWidth: 0.5))
            .contentShape(Circle())
    }

    /// Other steps whose timer runs or has rung.
    private var otherTimers: [Int] {
        timers.timers.filter { $0.key != step && ($0.value.endsAt != nil || $0.value.left == 0) }.keys.sorted()
    }

    private var micButton: some View {
        Button { toggleHandsFree() } label: {
            roundGlyph(handsFree.on ? "mic.fill" : "mic", tint: handsFree.on ? Theme.accent : Theme.text)
                .symbolEffect(.pulse, isActive: handsFree.listening && !reduceMotion)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(handsFree.on ? "Oprește gătitul fără mâini" : "Gătește fără mâini: citesc pașii și te ascult")
    }

    private var closeButton: some View {
        Button { close() } label: { roundGlyph("xmark") }
        .buttonStyle(.plain)
        .accessibilityLabel("Închide modul de gătit")
    }

    private func panel(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if handsFree.on || handsFree.error != nil { listenBox }
            instruction(index)
            needsLine(index)
            // Very large text needs the room at the bottom, so the timer scrolls with the step.
            if size.isAccessibilitySize { TimerBox(timers: timers, step: index) }
            if let key = recipe.stepPhoto(index) {
                RecipePhoto(recipe: recipe, key: key, cornerRadius: Theme.Radius.card).frame(height: 190)
            }
            if let note = recipe.stickyNote {
                StickyNote(text: note, tilt: -2, width: size.isAccessibilitySize ? 300 : 212, font: .subheadline, lines: nil)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 8)
            }
        }
        .foregroundStyle(Theme.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private func instruction(_ index: Int) -> some View {
        let place = "Pasul \(index + 1) din \(recipe.steps.count)"
        return VStack(alignment: .leading, spacing: 8) {
            Text(place.uppercased(with: Locale(identifier: "ro")))
                .font(.ktLabel).tracking(1.2).monospacedDigit()
                .foregroundStyle(Theme.muted)
                .accessibilityLabel(place)
                .accessibilityAddTraits(.isHeader)
            Text(recipe.steps[index])
                .font(.system(Self.stepStyle(recipe.steps[index]), weight: .semibold))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Îți trebuie: 2 cepe, 1 morcov, cuptor".
    @ViewBuilder private func needsLine(_ index: Int) -> some View {
        let used = recipe.ingredients(forStep: index) + recipe.tools(forStep: index)
        if !used.isEmpty {
            let list = Text(Self.needs(used, factor: factor)).fontWeight(.semibold).foregroundStyle(Theme.text)
            Text("Îți trebuie: \(list)")
                .font(.body).foregroundStyle(Theme.muted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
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

    /// The timer and the step buttons, always within reach of the thumb.
    private var dock: some View {
        VStack(spacing: 16) {
            if !size.isAccessibilitySize { TimerBox(timers: timers, step: step) }
            stepButtons
        }
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.vertical, 8)
        .background(Theme.background)
        .contentShape(Rectangle())
        .simultaneousGesture(pullIngredients)
        .onChange(of: touchingDock) { _, now in
            // The system took the touch: the panel does not stay half way.
            if !now, pulling != nil {
                let ours = pulling == true
                pulling = nil
                if ours { settleIngredients(false) }
            }
        }
    }

    /// The ingredients come up with the finger, from anywhere on the buttons' strip.
    private var pullIngredients: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($touchingDock) { _, state, _ in state = true }
            .onChanged { drag in
                let move = drag.translation
                if pulling == nil {
                    pulling = !recipe.ingredients.isEmpty && move.height < 0 && abs(move.height) > abs(move.width)
                }
                guard pulling == true else { return }
                drop = max(0, panelHeight + move.height)
                showsIngredients = true
            }
            .onEnded { drag in
                let ours = pulling == true
                pulling = nil
                if ours { settleIngredients(drag.predictedEndTranslation.height < -110) }
            }
    }

    private var stepButtons: some View {
        let last = step == recipe.steps.count - 1
        return HStack(spacing: 8) {
            if step > 0 {
                Button { go(-1) } label: {
                    backLabel
                        .font(.ktButton)
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Pasul anterior")
            }
            Button { go(1) } label: {
                Text(last ? "Am terminat" : "Pasul următor")
                    .font(.ktButton)
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(Theme.onAccent)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            }
            .buttonStyle(PressableStyle())
        }
    }

    @ViewBuilder private var backLabel: some View {
        if size.isAccessibilitySize { Image(systemName: "arrow.left") } else { Text("Înapoi").fixedSize() }
    }

    private var listenBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let error = handsFree.error {
                Text(error).foregroundStyle(Theme.danger)
            } else {
                Text(handsFree.listening ? "Te ascult" : "Pornesc microfonul…")
                    .font(.system(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.accent)
                Text(handsFree.heard.isEmpty ? "„următorul” · „înapoi” · „repetă” · „ingrediente” · „pornește timerul”" : "„\(handsFree.heard)”")
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
        }
        .font(.system(.footnote))
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent.opacity(0.12)))
    }

    // MARK: Ingredients

    private var panelHeight: CGFloat { (pageHeight * 0.86).rounded() }

    private func showIngredients() {
        drop = panelHeight
        showsIngredients = true
    }

    private func settleIngredients(_ open: Bool) {
        withAnimation(Self.glide) { drop = open ? 0 : panelHeight } completion: {
            if !open, drop > 0, pulling != true { showsIngredients = false }
        }
    }

    /// Opened by a button, it comes up by itself; pulled, it waits for the finger.
    private var ingredientsPanel: some View {
        PullUpPanel(title: "Ingrediente", height: panelHeight, drop: $drop, settle: settleIngredients) {
            ingredientsList
        }
        .onAppear { if pulling != true { settleIngredients(true) } }
    }

    private var ingredientsList: some View {
        let forStep = Set(recipe.ingredients(forStep: step))
        let lines = Array(recipe.ingredients.enumerated())
        let first = lines.filter { forStep.contains($0.element) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !first.isEmpty {
                    Text("Pentru pasul \(step + 1)").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(first, id: \.offset) { item in
                            checkRow(item.offset, item.element)
                        }
                    }
                    .ktCard()
                }
                Text("Toată rețeta").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                if let servings = session.servings {
                    Text(RecipeDetailView.portions(servings)).font(.subheadline).foregroundStyle(Theme.muted)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lines, id: \.offset) { item in
                        let line = item.element.trimmingCharacters(in: .whitespacesAndNewlines)
                        if RecipeText.isHeading(line) {
                            Text(String(line.dropLast())).font(.headline).padding(.top, 16)
                        } else if !line.isEmpty {
                            if item.offset > 0 { Divider() }
                            checkRow(item.offset, line)
                        }
                    }
                }
            }
            .foregroundStyle(Theme.text)
            .padding(FamilyLayout.gutter)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { settleIngredients(false) } label: {
                Label("Înapoi la gătit", systemImage: "arrow.left")
            }
            .buttonStyle(.ktSecondaryWide)
            .padding(.horizontal, FamilyLayout.gutter).padding(.top, 8).padding(.bottom, 32)
            .background(Theme.background)
        }
    }

    private func checkRow(_ index: Int, _ line: String) -> some View {
        IngredientRow(text: RecipeText.scaleIngredient(line, factor: factor), ticked: have.contains(index),
                      hint: "Marchează ingredientul pregătit pentru gătit.") {
            Haptics.select()
            if have.contains(index) { have.remove(index) } else { have.insert(index) }
        }
    }

    // MARK: The end

    private var finish: some View {
        VStack(spacing: 16) {
            HStack { Spacer(); closeButton }.padding(.top, 8)
            Spacer()
            Group {
                if recipe.hasPhoto {
                    RecipePhoto(recipe: recipe, cornerRadius: 0).frame(width: 150, height: 150).clipShape(Circle())
                } else {
                    RecipeLabelDrawing(kind: RecipeLabel.kind(recipe.category)).frame(width: 110, height: 110)
                }
            }
            .accessibilityHidden(true)
            Text("Poftă bună!").font(.ktLargeTitle).foregroundStyle(Theme.text)
            Text("Ai terminat \(recipe.title).").font(.ktCallout).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("O notă pentru data viitoare? (opțional)").font(.ktFootnote).foregroundStyle(Theme.muted)
                    Spacer(minLength: 8)
                    // A field of several lines has no Done key of its own.
                    if writingNote {
                        Button("Gata") { writingNote = false }
                            .font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                            .frame(minHeight: FamilyLayout.target)
                            .accessibilityLabel("Închide tastatura")
                    }
                }
                TextField("ex. mai puțină sare, copilului i-a plăcut", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                    .focused($writingNote)
                    .font(.ktBody)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface2))
            }
            .padding(.top, 8)
            Spacer()
            if noteFailed {
                Text("Nu am putut salva nota. Încearcă din nou.").foregroundStyle(Theme.danger)
            }
            Button(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Gata" : "Salvează nota și închide") {
                savingNote = true
                noteFailed = false
                Task {
                    defer { savingNote = false }
                    let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        guard await store.addNote(recipe.id, text: text) else { noteFailed = true; return }
                    }
                    dismiss()
                }
            }
            .buttonStyle(.ktPrimaryWide)
            Button("Înapoi la ultimul pas") { withAnimation(Self.glide) { finished = false } }
                .font(.ktButton)
                .foregroundStyle(Theme.accent)
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 16)
        .disabled(savingNote)
        .task {
            CookProgress.set(recipe.id, step: nil)
            timers.cancelAll()
            await store.markCooked(recipe.id)
            trackBadge(.cookFinished)
        }
    }

    // MARK: Moving and voice

    private func go(_ delta: Int) {
        if showsIngredients { settleIngredients(false) }
        let next = step + delta
        if next >= recipe.steps.count {
            withAnimation(Self.glide) { finished = true; shift = 0 }
            Haptics.success()
            return
        }
        guard next >= 0 else { return }
        Haptics.select()
        withAnimation(Self.glide) { step = next; shift = 0 }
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
            if finished { withAnimation(Self.glide) { finished = false } } else { go(-1) }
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
                if showsIngredients { settleIngredients(false) }
                withAnimation(Self.glide) { finished = false; step = n - 1; shift = 0 }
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

/// The step's timer: a button until it starts, then big digits that can be read across the kitchen.
struct TimerBox: View {
    let timers: CookTimers
    let step: Int
    @ScaledMetric(relativeTo: .largeTitle) private var digits: CGFloat = 50

    var body: some View {
        if timers.duration(step) > 0 {
            let started = timers.timers[step] != nil
            let shape = RoundedRectangle(cornerRadius: started ? 24 : Theme.Radius.card, style: .continuous)
            // One box for both, so the clock grows out of the button.
            ZStack {
                if started { active.transition(.opacity) } else { startButton.transition(.opacity) }
            }
            .frame(maxWidth: .infinity)
            .background(started ? Theme.surface : Theme.surface2)
            .clipShape(shape)
            .overlay(shape.strokeBorder(started ? Theme.border : .clear))
            .animation(.spring(response: 0.42, dampingFraction: 0.9), value: started)
        }
    }

    private var startButton: some View {
        let total = timers.duration(step)
        return Button { timers.start(step) } label: {
            Label("Pornește timerul · \(Self.durationLabel(total))", systemImage: "timer")
                .font(.ktButton).foregroundStyle(Theme.accent)
                .multilineTextAlignment(.center)
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Pornește timerul de \(CookCommand.spokenDuration(total))")
    }

    static func durationLabel(_ seconds: Int) -> String {
        seconds.isMultiple(of: 60) ? RecipeText.formatMinutes(seconds / 60) : CookCommand.spokenDuration(seconds)
    }

    /// How much of the timer has passed, 0 to 1.
    nonisolated static func progress(left: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, 1 - Double(left) / Double(total)))
    }

    private var active: some View {
        let left = timers.left(step)
        let total = timers.timers[step]?.total ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            Theme.surface2.frame(height: 5)
                .overlay {
                    Theme.accent.scaleEffect(x: Self.progress(left: left, total: total), anchor: .leading)
                }
                .accessibilityHidden(true)
            clock(left: left).padding(.leading, 24).padding(.trailing, 16).padding(.vertical, 8)
            if timers.isRunning(step), timers.notificationsDenied {
                NotificationsOffNote().padding(.horizontal, 16).padding(.bottom, 8)
            }
        }
    }

    private func clock(left: Int) -> some View {
        let running = timers.isRunning(step)
        let done = left == 0
        return HStack(spacing: 16) {
            Text(done ? "Gata!" : RecipeText.clock(left))
                .font(.system(size: digits, weight: .bold)).monospacedDigit()
                .foregroundStyle(done ? Theme.accent : Theme.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(done ? "Gata!" : "Mai sunt \(CookCommand.spokenDuration(left))")
            Button {
                if running { timers.pause(step) } else { timers.start(step) }
            } label: {
                Image(systemName: running ? "pause.fill" : done ? "arrow.clockwise" : "play.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 60, height: 60)
                    .background(Theme.surface2, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(running ? "Pauză timer" : done ? "Repornește timerul" : "Continuă timerul")
        }
    }
}

private struct NotificationsOffNote: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Notificările sunt oprite, așa că timerul sună doar cât ții aplicația deschisă.",
                  systemImage: "bell.slash")
                .font(.system(.footnote))
                .foregroundStyle(Theme.text)
            Button("Pornește notificările în Setări") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .font(.system(.footnote, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .buttonStyle(.plain)
            .frame(minHeight: 44, alignment: .leading)
        }
    }
}
