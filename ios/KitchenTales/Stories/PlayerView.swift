import AVKit
import MediaPlayer
import SwiftUI

/// The player, style B by night: a system sheet (drag the handle down to close), "Din <folder>"
/// and ⋯ on top, the cover, the serif title with the gold heart, a thin timeline, plain ±15 and
/// play symbols, when it stops by itself in handwriting, then Viteză, Oprire, Text, AirPlay and
/// Coadă as plain symbols, and what plays next at the very bottom. When the sleep timer stopped it, "Noapte bună".
struct PlayerView: View {
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @AppStorage("kt-player-remaining") private var showsRemaining = true
    @State private var scrubbing: Double?
    @State private var reading = false
    @State private var queueOpen = false

    var body: some View {
        if let story = player.current {
            Group {
                if let why = player.stopped { stoppedPage(story, why) } else { page(story) }
            }
            .foregroundStyle(Theme.text)
            .background { PlayerBackdrop(story: story) }
            .environment(\.colorScheme, .dark)
            .kidQueueChoice()
            .alert("Nu se poate reda", isPresented: .constant(player.failure != nil)) {
                Button("OK") { player.close() }
            } message: {
                Text(player.failure ?? "")
            }
        }
    }

    private func page(_ story: Story) -> some View {
        GeometryReader { geo in
            let side = min(geo.size.width - 72, 330, geo.size.height * 0.4)
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    header(story)
                    Spacer(minLength: 12).frame(maxHeight: 44)
                    StoryCover(story: story, cornerRadius: 16)
                        .frame(width: side, height: side)
                        .shadow(color: .black.opacity(0.4), radius: 22, y: 18)
                }
                // The cover and the controls sit higher, with air above the options at the bottom:
                // the free height goes above the cover and above the options, not under the cover.
                VStack(spacing: 14) {
                    titleRow(story)
                    timeline
                    controls
                    Text(Self.stopNote(player.sleepTimer))
                        .font(.ktHand)
                        .foregroundStyle(Theme.Night.moon)
                        .accessibilityHidden(true)
                }
                .padding(.top, 36)
                Spacer(minLength: 28)
                options
                PlayerNextLine { queueOpen = true }
                    .padding(.top, 22)
                    .padding(.bottom, 14)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $reading) { StoryTextSheet(story: story) }
        .sheet(isPresented: $queueOpen) { UpNextSheet() }
    }

    private func header(_ story: Story) -> some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 40, height: 40)
            VStack(spacing: 1) {
                Text("Din \(StoryLibrary.folderOf(story))".uppercased())
                    .font(.system(.caption2, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(Theme.Night.muted)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            // A child only listens: no deleting or moving from the player in kid mode.
            if kid.active {
                Color.clear.frame(width: 40, height: 40)
            } else {
                StoryMoreMenu(story: story)
            }
        }
        .padding(.top, 18)
    }

    /// "se oprește singură după 3 povești", in handwriting under the controls. A space without a
    /// timer, so nothing moves when one is set.
    static func stopNote(_ timer: SleepTimer) -> String {
        switch timer {
        case .never: " "
        case .stories(1): "se oprește singură după povestea asta"
        case .stories(let n): "se oprește singură după \(n) povești"
        case .minutes(15): "se oprește singură după 15 minute"
        case .minutes(let n): "se oprește singură după \(n) de minute"
        }
    }

    // MARK: Title, timeline, controls

    private func titleRow(_ story: Story) -> some View {
        let s = store.story(story.id) ?? story
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.title)
                    .font(.system(.title, design: .serif, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(Self.subtitle(s))
                    .font(.system(.footnote))
                    .foregroundStyle(Theme.Night.muted)
            }
            Spacer()
            HeartButton(story: s, locked: kid.active)
        }
    }

    /// "Povești Disney · vocea noastră" (where it came from; "fișier audio" says nothing to the family).
    static func subtitle(_ s: Story) -> String {
        let source: String? = switch s.source {
        case .recording: "vocea noastră"
        case .generated: "poveste nouă"
        case .upload: nil
        }
        return [StoryLibrary.folderOf(s), source].compactMap { $0 }.joined(separator: " · ")
    }

    private var timeline: some View {
        let shown = scrubbing ?? player.position
        let total = player.duration
        return VStack(spacing: 4) {
            SeekBar(value: shown, total: total) { scrubbing = $0 } onCommit: { target in
                player.seek(to: target)
                scrubbing = nil
            }
            HStack {
                Text(clockTime(shown))
                Spacer()
                Button { showsRemaining.toggle() } label: {
                    Text(player.isLoading ? "…" : showsRemaining ? "-\(clockTime(max(0, total - shown)))" : clockTime(total))
                }
                .buttonStyle(.plain)
                .disabled(total == 0)
                .accessibilityLabel(showsRemaining ? "Arată durata totală" : "Arată timpul rămas")
            }
            .font(.system(.caption, weight: .semibold).monospacedDigit())
            .foregroundStyle(Theme.text.opacity(0.7))
        }
    }

    private var controls: some View {
        let atStart = player.position <= 5
        let hasPrev = player.hasPrevious
        return HStack {
            control("backward.end.fill", size: 18, frame: 44, label: atStart ? "Povestea anterioară" : "De la începutul poveștii") {
                Task { await player.previous() }
            }
            .disabled(!hasPrev)
            .opacity(hasPrev ? 0.6 : 0.2)
            Spacer()
            control("gobackward.15", size: 28, frame: 56, label: "Înapoi 15 secunde") { player.skip(-15) }
            Spacer()
            Button { player.togglePlay() } label: {
                ZStack {
                    if player.isLoading {
                        ProgressView().tint(Theme.text)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 46, weight: .regular))
                            .foregroundStyle(Theme.text)
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                .frame(width: 76, height: 76)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pauză" : "Pornește")
            Spacer()
            control("goforward.15", size: 28, frame: 56, label: "Înainte 15 secunde") { player.skip(15) }
            Spacer()
            control("forward.end.fill", size: 18, frame: 44, label: player.following.map { "Povestea următoare: \($0.title)" } ?? "Povestea următoare") {
                Task { await player.next() }
            }
            .disabled(!player.hasNext)
            .opacity(player.hasNext ? 0.6 : 0.2)
        }
        .foregroundStyle(Theme.text)
    }

    private func control(_ symbol: String, size: CGFloat, frame: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button { action() } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).frame(width: frame, height: frame)
        }
        .accessibilityLabel(label)
    }

    // MARK: Options

    /// Plain symbols with a word under them: menus for Viteză and Oprire, Text for the story's
    /// text, AirPlay, and Coadă for "Urmează" (where La rând / Amestecat now lives).
    private var options: some View {
        HStack(alignment: .top, spacing: 0) {
            SpeedMenu().frame(maxWidth: .infinity)
            SleepMenu().frame(maxWidth: .infinity)
            Button { reading = true } label: {
                OptionLabel(symbol: "text.bubble", caption: "Text")
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Textul poveștii")
            VStack(spacing: 6) {
                AirPlayButton()
                    .frame(width: 40, height: 30)
                Text("AirPlay")
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(Theme.text.opacity(0.85))
            }
            .frame(maxWidth: .infinity)
            Button { queueOpen = true } label: {
                OptionLabel(symbol: "list.bullet", caption: player.shuffle ? "Amestecat" : "Coadă", active: player.shuffle)
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel(player.shuffle ? "Coada, amestecat" : "Coada")
        }
        .buttonStyle(.plain)
    }

    static func rateLabel(_ rate: Float) -> String {
        rate == 1 ? "1×" : "\(rate.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "ro"))))×"
    }

    // MARK: The player stopped by itself

    /// With the sleep timer: a moon and "Noapte bună, Ana". Otherwise nothing was left to play: "Sfârșit".
    private func stoppedPage(_ story: Story, _ why: StoryPlayer.Stop) -> some View {
        let name = profile.settings.childName
        let night = why != .finished
        return VStack(spacing: 18) {
            Spacer()
            Image(systemName: night ? "moon.fill" : "book.closed.fill")
                .font(.system(size: 92))
                .foregroundStyle(Theme.Night.moon)
                .frame(width: 120, height: 120)
                .accessibilityHidden(true)
            Text(!night ? "Sfârșit" : name.isEmpty ? "Noapte bună" : "Noapte bună, \(name)")
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .multilineTextAlignment(.center)
            Text(why == .sleepMidway ? "„\(story.title)” te așteaptă de unde a rămas." : "Povestea s-a terminat.\nNe auzim data viitoare.")
                .font(.ktBody)
                .foregroundStyle(Theme.Night.muted)
                .multilineTextAlignment(.center)
            if night, let waiting = player.queuedNext {
                // The timer stopped the evening before the end of "Urmează": the rest waits for next time.
                HStack(spacing: 10) {
                    StoryCover(story: waiting, cornerRadius: 6).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("RĂMÂNE ÎN COADĂ PENTRU DATA VIITOARE")
                            .font(.system(.caption2, weight: .bold))
                            .foregroundStyle(Theme.Night.muted)
                        Text(waiting.title).font(.ktCallout).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.Night.surface))
            }
            VStack(spacing: 12) {
                Button("Înapoi la povești") { player.showsPlayer = false }
                    .font(.ktBodyEmphasis)
                    .padding(.horizontal, 22).frame(height: 44)
                    .background(Capsule().fill(Theme.Night.moon.opacity(0.14)))
                Button(why == .sleepMidway ? "Continuă" : "Ascultă din nou") { player.resume() }
                    .font(.ktBodyEmphasis)
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The night page behind the player: a lighter plum at the top fading into the night, with a
/// faint wash of the cover's colour.
private struct PlayerBackdrop: View {
    let story: Story

    var body: some View {
        let scene = CoverScene.of(story)
        ZStack {
            LinearGradient(colors: [Color(hex: 0x4A3B5E), Theme.Night.top, Theme.Night.bottom], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [Color(hex: scene.top).opacity(0.22), .clear], startPoint: .top, endPoint: .center)
            Image(uiImage: PaperGrain.tile(dark: true)).resizable(resizingMode: .tile)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// The gold heart, without a circle. In kid mode it only shows.
private struct HeartButton: View {
    let story: Story
    let locked: Bool
    @Environment(StoryStore.self) private var store

    var body: some View {
        let on = story.favorite
        Button {
            Task { await store.toggleFavorite(story.id) }
        } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(on ? Theme.Night.moon : Theme.text)
                .frame(width: 44, height: 44)
                .contentTransition(.symbolEffect(.replace))
        }
        .disabled(locked)
        .sensoryFeedback(.selection, trigger: on)
        .opacity(locked && !on ? 0 : 1)
        .accessibilityLabel(on ? "Scoate din favorite" : "Pune la favorite")
    }
}

/// A thin gold timeline (4 pt) with a 14 pt knob; drag anywhere on it.
private struct SeekBar: View {
    let value: Double
    let total: Double
    let onChange: (Double) -> Void
    let onCommit: (Double) -> Void

    init(value: Double, total: Double, _ onChange: @escaping (Double) -> Void, onCommit: @escaping (Double) -> Void) {
        self.value = value; self.total = total; self.onChange = onChange; self.onCommit = onCommit
    }

    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width - 16)
            let p = total > 0 ? min(1, max(0, value / total)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.ink.opacity(0.2)).frame(height: 4).padding(.horizontal, 8)
                Capsule().fill(Theme.text).frame(width: 8 + w * p, height: 4)
                Circle().fill(Theme.text).frame(width: 12, height: 12).offset(x: w * p + 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in onChange(target(v.location.x, w)) }
                .onEnded { v in onCommit(target(v.location.x, w)) })
        }
        .frame(height: 28)
        .disabled(total == 0)
        .accessibilityElement()
        .accessibilityLabel("Unde suntem în poveste")
        .accessibilityValue("\(clockTime(value)) din \(clockTime(total))")
        .accessibilityAdjustableAction { dir in
            onCommit(value + (dir == .increment ? 15 : -15))
        }
    }

    private func target(_ x: CGFloat, _ w: CGFloat) -> Double {
        Double(min(1, max(0, (x - 8) / w))) * total
    }
}

private struct OptionLabel: View {
    var symbol: String?
    var text: String?
    let caption: String
    var active = false

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 20, weight: .medium)) }
                else if let text { Text(text).font(.system(.body, weight: .bold)) }
            }
            .frame(width: 40, height: 30)
            Text(caption)
                .font(.system(.caption, weight: .semibold))
                .multilineTextAlignment(.center).lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(active ? Theme.Night.moon : Theme.text.opacity(0.85))
        .contentShape(Rectangle())
    }
}

private struct SpeedMenu: View {
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        @Bindable var player = player
        Menu {
            Picker("Viteză", selection: $player.rate) {
                ForEach(StoryPlayer.rates, id: \.self) { rate in Text(PlayerView.rateLabel(rate)).tag(rate) }
            }
        } label: {
            OptionLabel(text: PlayerView.rateLabel(player.rate), caption: "Viteză", active: player.rate != 1)
        }
        .accessibilityLabel("Viteză")
        .accessibilityValue(PlayerView.rateLabel(player.rate))
    }
}

/// "Oprire automată": Niciodată, minutes, or a number of stories.
private struct SleepMenu: View {
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        @Bindable var player = player
        let timer = player.sleepTimer
        Menu {
            Picker("Oprire automată", selection: $player.sleepTimer) {
                Text(SleepTimer.never.title).tag(SleepTimer.never)
                Section {
                    ForEach(SleepTimer.minuteChoices, id: \.self) { n in choice(.minutes(n)) }
                }
                Section {
                    ForEach(SleepTimer.storyChoices, id: \.self) { n in choice(.stories(n)) }
                }
            }
        } label: {
            OptionLabel(symbol: timer == .never ? "moon" : "moon.fill", caption: SleepTimer.caption(timer, left: player.sleepLeft),
                        active: timer != .never)
        }
        .accessibilityLabel("Oprire automată")
        .accessibilityValue(timer.title)
    }

    private func choice(_ timer: SleepTimer) -> some View { Text(timer.title).tag(timer) }
}

/// The system AirPlay picker (speaker, TV, headphones).
private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = UIColor(Theme.Night.moon)
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
