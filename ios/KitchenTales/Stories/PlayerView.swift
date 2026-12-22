import AVKit
import MediaPlayer
import SwiftUI

/// The player ("Revista"): the story's picture from edge to edge and, under it, a page in the
/// picture's own colour, like the first page of the stories side. Close and ⋯ sit on the picture;
/// below come the title with the heart, the timeline, ±15 around the big cream play button, then
/// Viteză, Oprire (the sleep timer), Text, AirPlay and Coadă, and what plays next at the bottom.
struct PlayerView: View {
    @Environment(StoryPlayer.self) private var player
    /// The picture on screen, with its story, so the next story does not start in the last one's colour.
    @State private var shown: Shown?

    private struct Shown: Equatable {
        let id: String
        let image: UIImage
    }

    var body: some View {
        if let story = player.current {
            let panel = Color(hex: ArtColor.panel(story, image: shown?.id == story.id ? shown?.image : nil))
            let keep: (UIImage) -> Void = { shown = Shown(id: story.id, image: $0) }
            Group {
                if let why = player.stopped {
                    PlayerStoppedPage(story: story, why: why, panel: panel, onImage: keep)
                } else {
                    PlayerPage(story: story, panel: panel, onImage: keep)
                }
            }
            .foregroundStyle(Theme.Art.text)
            .background { panel.ignoresSafeArea() }
            .animation(.easeOut(duration: 0.25), value: shown)
            .environment(\.colorScheme, .dark)
            // The sheets it opens and the bars in them follow.
            .preferredColorScheme(.dark)
            .kidQueueChoice()
            .alert("Nu se poate reda", isPresented: .constant(player.failure != nil)) {
                Button("OK") { player.close() }
            } message: {
                Text(player.failure ?? "")
            }
        }
    }

    /// The picture gets what the controls leave free, within reason.
    static func artHeight(_ size: CGSize, controls: CGFloat) -> CGFloat {
        min(max(170, size.height - controls), size.width * 1.12).rounded()
    }

    /// "Din Povești Disney · vocea noastră" (where it came from; "fișier audio" says nothing to the family).
    static func kicker(_ s: Story) -> String {
        let source: String? = switch s.source {
        case .recording: "vocea noastră"
        case .generated: "poveste nouă"
        case .upload: nil
        }
        return ["Din \(StoryLibrary.folderOf(s))", source].compactMap { $0 }.joined(separator: " · ")
    }

    static func rateLabel(_ rate: Float) -> String {
        "\(rate.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "ro"))))×"
    }
}

/// The picture at the top of the player, melting into the page's colour.
private struct PlayerArt: View {
    let story: Story
    let height: CGFloat
    let panel: Color
    let onImage: (UIImage) -> Void

    var body: some View {
        StoryCover(story: story, cornerRadius: 0, onImage: onImage)
            .id(story.id)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 90)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [panel.opacity(0), panel.opacity(0.85), panel], startPoint: .top, endPoint: .bottom)
                    .frame(height: 130)
            }
            .overlay(alignment: .top) { PlayerTopBar(story: story) }
    }
}

/// Close at the left, ⋯ at the right, on the picture.
private struct PlayerTopBar: View {
    let story: Story
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid

    var body: some View {
        HStack {
            Button { player.showsPlayer = false } label: { ArtCircleIcon(symbol: "chevron.down") }
                .buttonStyle(.plain)
                .accessibilityLabel("Închide playerul")
                .accessibilityHint("Povestea se aude mai departe")
            Spacer()
            // A child only listens: no deleting or moving from the player in kid mode.
            if !kid.active { StoryMoreMenu(story: story, onArt: true) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }
}

// MARK: While a story is on

private struct PlayerPage: View {
    let story: Story
    let panel: Color
    let onImage: (UIImage) -> Void
    @State private var queueOpen = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geo in
            if typeSize.isAccessibilitySize {
                // With the largest text the page scrolls, so nothing is cut.
                ScrollView { column(art: 190, fills: false) }
                    .scrollIndicators(.hidden)
            } else {
                column(art: PlayerView.artHeight(geo.size, controls: 372), fills: true)
            }
        }
        .sheet(isPresented: $queueOpen) { UpNextSheet(night: true, panel: panel) }
    }

    private func column(art: CGFloat, fills: Bool) -> some View {
        VStack(spacing: 0) {
            PlayerArt(story: story, height: art, panel: panel, onImage: onImage)
            VStack(spacing: 14) {
                PlayerTitle(story: story)
                PlayerTimeline()
                PlayerControls()
                if fills { Spacer(minLength: 0) }
                PlayerOptions(story: story) { queueOpen = true }
                PlayerNextLine { queueOpen = true }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .frame(maxWidth: 560)
            .padding(.top, -36)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PlayerTitle: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let s = store.story(story.id) ?? story
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(PlayerView.kicker(s).uppercased(with: Locale(identifier: "ro")))
                    .font(.ktLabel).tracking(1.2)
                    .foregroundStyle(Theme.Art.accent)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                Text(s.title)
                    .font(.system(.title, design: .serif, weight: .semibold))
                    .lineLimit(typeSize.isAccessibilitySize ? 5 : 2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            HeartButton(story: s, locked: kid.active)
        }
    }
}

private struct PlayerTimeline: View {
    @Environment(StoryPlayer.self) private var player
    @AppStorage("kt-player-remaining") private var showsRemaining = true
    @State private var scrubbing: Double?

    var body: some View {
        let shown = scrubbing ?? player.position
        let total = player.duration
        VStack(spacing: 2) {
            SeekBar(value: shown, total: total) { scrubbing = $0 } onCommit: { target in
                player.seek(to: target)
                scrubbing = nil
            }
            HStack {
                Text(clockTime(shown))
                Spacer()
                Button { showsRemaining.toggle() } label: {
                    Text(player.isLoading ? "…" : Self.end(shown, total, remaining: showsRemaining))
                }
                .buttonStyle(.plain)
                .disabled(total == 0)
                .accessibilityLabel(showsRemaining ? "Arată durata totală" : "Arată timpul rămas")
            }
            .font(.system(.caption, weight: .semibold).monospacedDigit())
            .foregroundStyle(Theme.Art.text.opacity(0.8))
        }
    }

    static func end(_ shown: Double, _ total: Double, remaining: Bool) -> String {
        remaining ? "-" + clockTime(max(0, total - shown)) : clockTime(total)
    }
}

private struct PlayerControls: View {
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        let atStart = player.position <= 5
        let hasPrev = player.hasPrevious
        HStack {
            control("backward.end.fill", size: 18, label: atStart ? "Povestea anterioară" : "De la începutul poveștii") {
                Task { await player.previous() }
            }
            .disabled(!hasPrev)
            .opacity(hasPrev ? 0.85 : 0.3)
            Spacer()
            control("gobackward.15", size: 27, label: "Înapoi 15 secunde") { player.skip(-15) }
            Spacer()
            playButton
            Spacer()
            control("goforward.15", size: 27, label: "Înainte 15 secunde") { player.skip(15) }
            Spacer()
            control("forward.end.fill", size: 18, label: Self.nextLabel(player.following)) {
                Task { await player.next() }
            }
            .disabled(!player.hasNext)
            .opacity(player.hasNext ? 0.85 : 0.3)
        }
        .buttonStyle(.plain)
    }

    private var playButton: some View {
        Button { player.togglePlay() } label: {
            ZStack {
                Circle().fill(Theme.Art.text)
                if player.isLoading {
                    ProgressView().tint(Theme.Art.ink)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Theme.Art.ink)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: 72, height: 72)
            .contentShape(Circle())
        }
        .accessibilityLabel(player.isPlaying ? "Pauză" : "Pornește")
    }

    static func nextLabel(_ next: Story?) -> String {
        next.map { "Povestea următoare: \($0.title)" } ?? "Povestea următoare"
    }

    private func control(_ symbol: String, size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button { action() } label: {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

// MARK: Options

/// Symbols with a word under them. Viteză and Oprire open menus that show every choice, Text the
/// story's text (only when it has one), Coadă the "Urmează" list with La rând / Amestecat.
private struct PlayerOptions: View {
    let story: Story
    let openQueue: () -> Void
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @State private var reading = false
    @State private var hasText = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            SpeedMenu().frame(maxWidth: .infinity)
            SleepMenu().frame(maxWidth: .infinity)
            if hasText {
                Button { reading = true } label: { OptionLabel(symbol: "text.alignleft", caption: "Text") }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Textul poveștii")
            }
            VStack(spacing: 4) {
                AirPlayButton().frame(width: 44, height: 30)
                Text("AirPlay").font(.system(.caption, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            Button(action: openQueue) {
                OptionLabel(symbol: "list.bullet", caption: player.shuffle ? "Amestecat" : "Coadă", active: player.shuffle)
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel(player.shuffle ? "Coada, amestecat" : "Coada")
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $reading) { StoryTextSheet(story: story) }
        .task(id: story.id) { hasText = await store.text(of: story.id) != nil }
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

// MARK: The player stopped by itself

/// With the sleep timer: "Noapte bună, Ana". Otherwise there was nothing more to play: "Sfârșit".
private struct PlayerStoppedPage: View {
    let story: Story
    let why: StoryPlayer.Stop
    let panel: Color
    let onImage: (UIImage) -> Void
    @Environment(StoryPlayer.self) private var player
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 16) {
                    PlayerArt(story: story, height: PlayerView.artHeight(geo.size, controls: 380), panel: panel, onImage: onImage)
                    words
                    if why != .finished, let waiting = player.queuedNext { WaitingRow(story: waiting) }
                    buttons
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var words: some View {
        VStack(spacing: 8) {
            if why != .finished {
                Image(systemName: "moon.fill").font(.system(size: 26)).foregroundStyle(Theme.Art.accent)
                    .accessibilityHidden(true)
            }
            Text(Self.title(why, child: profile.settings.childName))
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(Self.message(why, story: story.title))
                .font(.ktBody)
                .foregroundStyle(Theme.Art.text.opacity(0.85))
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
    }

    private var buttons: some View {
        VStack(spacing: 6) {
            Button { player.resume() } label: {
                Label(why == .sleepMidway ? "Continuă" : "Ascultă din nou", systemImage: "play.fill")
            }
            .buttonStyle(ArtButtonStyle())
            Button { player.showsPlayer = false } label: {
                Text("Înapoi la povești").font(.ktBodyEmphasis)
                    .frame(minHeight: 44).padding(.horizontal, 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    static func title(_ why: StoryPlayer.Stop, child: String) -> String {
        if why == .finished { return "Sfârșit" }
        return child.isEmpty ? "Noapte bună" : "Noapte bună, \(child)"
    }

    static func message(_ why: StoryPlayer.Stop, story: String) -> String {
        why == .sleepMidway ? "„\(story)” te așteaptă de unde a rămas." : "„\(story)” s-a terminat."
    }
}

/// The timer stopped before the end of "Urmează": the rest waits for next time.
private struct WaitingRow: View {
    let story: Story

    var body: some View {
        HStack(spacing: 12) {
            StoryCover(story: story, cornerRadius: 6).frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Rămâne în coadă").font(.ktFootnote).foregroundStyle(Theme.Art.text.opacity(0.8))
                Text(story.title).font(.ktCallout.weight(.semibold)).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Art.text.opacity(0.1)))
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Parts

/// The heart beside the title. In kid mode it only shows.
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
                .foregroundStyle(on ? Theme.Art.accent : Theme.Art.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .sensoryFeedback(.selection, trigger: on)
        .opacity(locked && !on ? 0 : 1)
        .accessibilityLabel(on ? "Scoate de la favorite" : "Adaugă la favorite")
    }
}

/// A thin timeline (4 pt) with a knob; drag anywhere on it.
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
                Capsule().fill(Theme.Art.text.opacity(0.25)).frame(height: 4).padding(.horizontal, 8)
                Capsule().fill(Theme.Art.accent).frame(width: 8 + w * p, height: 4)
                Circle().fill(Theme.Art.accent).frame(width: 12, height: 12).offset(x: w * p + 2)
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
        VStack(spacing: 4) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 20, weight: .medium)) }
                else if let text { Text(text).font(.system(.body, weight: .bold)) }
            }
            .frame(width: 44, height: 30)
            Text(caption)
                .font(.system(.caption, weight: .semibold))
                .multilineTextAlignment(.center).lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(active ? Theme.Art.accent : Theme.Art.text)
        .contentShape(Rectangle())
    }
}

/// The system AirPlay picker (speaker, TV, headphones).
private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor(Theme.Art.text)
        view.activeTintColor = UIColor(Theme.Art.accent)
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
