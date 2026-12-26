import AVKit
import MediaPlayer
import SwiftUI

struct PlayerView: View {
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @AppStorage("kt-player-remaining") private var showsRemaining = true
    @State private var scrubbing: Double?
    @State private var reading = false
    @State private var queueOpen = false
    @State private var glow: CoverLight?
    @State private var lighting: Task<Void, Never>?

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let story = player.current {
            ground(story)
                .kidQueueChoice()
                // Light text on the cover's colours, whatever the phone's appearance.
                .environment(\.colorScheme, .dark)
                .preferredColorScheme(.dark)
                .onChange(of: story.id) { scrubbing = nil }
                .alert("Nu se poate reda", isPresented: .constant(player.failure != nil)) {
                    Button("Reîncearcă") { Task { await player.retry() } }
                    Button("Închide", role: .cancel) { player.close() }
                } message: { Text(player.failure ?? "") }
        }
    }

    private func ground(_ story: Story) -> some View {
        Group {
            if let why = player.stopped {
                ScrollView { stoppedPage(story, why).padding(.vertical, 24) }
            } else {
                page(story)
            }
        }
        .foregroundStyle(.white)
        .tint(FamilyPalette.stories.accent)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { PlayerGround(scene: CoverScene.of(story), glow: glow) }
        .simultaneousGesture(backSwipe)
        .accessibilityAction(.escape) { player.showsPlayer = false }
    }

    /// From the left edge to the right, as on any page with a back arrow.
    private var backSwipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { drag in
            let across = drag.translation.width
            guard drag.startLocation.x < 24, across > 80, across > abs(drag.translation.height) else { return }
            player.showsPlayer = false
        }
    }

    /// The cover gives up room before the transport controls. Short screens can scroll all the way to the queue.
    static func coverSide(width: CGFloat, height: CGFloat, largeText: Bool) -> CGFloat {
        min(max(0, width - 2 * margin), largeText ? 150 : 360, max(96, height - (largeText ? 570 : 480)))
    }

    /// Wider than other pages: the glow shows all around the cover.
    private static let margin: CGFloat = 32

    private func page(_ story: Story) -> some View {
        GeometryReader { geo in
            let side = Self.coverSide(width: geo.size.width, height: geo.size.height, largeText: size >= .xxLarge)
            ScrollView {
                VStack(spacing: 0) {
                    header(story).padding(.horizontal, FamilyLayout.gutter)
                    cover(story, side: side)
                    VStack(spacing: 16) {
                        titleRow(story)
                        timeline
                        controls(width: geo.size.width - 2 * Self.margin)
                        options(width: geo.size.width - 2 * Self.margin)
                        if player.sleepTimer != .never { stopLine }
                    }
                    .padding(.horizontal, Self.margin)
                    Spacer(minLength: 16)
                    PlayerNextLine { queueOpen = true }.padding(.horizontal, Self.margin)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: 620, minHeight: geo.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $reading) { StoryTextSheet(story: story) }
        .sheet(isPresented: $queueOpen) { UpNextSheet() }
    }

    private func cover(_ story: Story, side: CGFloat) -> some View {
        StoryCover(story: story, cornerRadius: 24, onPicture: light)
            .frame(width: side, height: side)
            .softShadow()
            .padding(.vertical, 24)
            .accessibilityHidden(true)
    }

    /// The page takes the colours of the cover on it.
    private func light(_ picture: UIImage?) {
        lighting?.cancel()
        guard let picture else { glow = nil; return }
        lighting = Task {
            let made = await CoverLight.make(from: picture)
            if !Task.isCancelled { glow = made }
        }
    }

    private func header(_ story: Story) -> some View {
        HStack(spacing: 8) {
            Button { player.showsPlayer = false } label: {
                Image(systemName: "chevron.left").font(.headline)
                    .frame(width: 44, height: 44)
                    .background(Self.glass, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Minimizează playerul")
            Text(StoryLibrary.folderOf(story))
                .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            if kid.active {
                Color.clear.frame(width: 44, height: 44)
            } else {
                StoryMoreMenu(story: story).background(Self.glass, in: Circle())
            }
        }
    }

    private static let glass = Color.white.opacity(0.14)
    /// Quieter text on the glow; still 4.5 to 1.
    fileprivate static let quiet = Color.white.opacity(0.85)

    private var stopLine: some View {
        Text(Self.stopNote(player.sleepTimer))
            .font(.ktFootnote).foregroundStyle(Self.quiet)
            .multilineTextAlignment(.center)
            .accessibilityHidden(true)
    }

    static func stopNote(_ timer: SleepTimer) -> String {
        switch timer {
        case .never: " "
        case .stories(1): "se oprește singură după povestea asta"
        case .stories(let n): "se oprește singură după \(n) povești"
        case .minutes(15): "se oprește singură după 15 minute"
        case .minutes(let n): "se oprește singură după \(n) de minute"
        }
    }

    private func titleRow(_ story: Story) -> some View {
        let s = store.story(story.id) ?? story
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.title).font(.ktTitle).accessibilityAddTraits(.isHeader)
                if let line = Self.subtitle(s) {
                    Text(line).font(.ktFootnote).foregroundStyle(Self.quiet)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !kid.active { FavoriteButton(story: s) }
        }
    }

    /// "10 min · vocea noastră". The folder is already at the top of the page, and "fișier audio" says
    /// nothing to the family.
    static func subtitle(_ s: Story) -> String? {
        let source: String? = switch s.source {
        case .recording: "vocea noastră"
        case .generated: "poveste nouă"
        case .upload: nil
        }
        let parts = [s.minutesLabel, source].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var timeline: some View {
        let shown = scrubbing ?? player.position
        let total = player.duration
        let known = total > 0 && !player.isLoading
        let end = showsRemaining ? "−\(clockTime(max(0, total - shown)))" : clockTime(total)
        return VStack(spacing: 0) {
            SeekBar(value: shown, total: total, held: scrubbing != nil) { scrubbing = $0 } onCommit: { target in
                player.seek(to: target)
                scrubbing = nil
            }
            HStack(alignment: .top) {
                Text(clockTime(shown))
                Spacer()
                Button { showsRemaining.toggle() } label: {
                    Text(known ? end : "—").frame(minWidth: 44, minHeight: 44, alignment: .topTrailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!known)
                .accessibilityLabel(showsRemaining ? "Arată durata totală" : "Arată timpul rămas")
                .accessibilityValue(known ? end : "Durată necunoscută")
            }
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(Self.quiet)
            // The times sit right under the line; their tap areas reach into the free space below.
            .padding(.top, -8)
            .padding(.bottom, -16)
        }
    }

    private func controls(width: CGFloat) -> some View {
        let jump: CGFloat = width < 310 ? 44 : 56
        return VStack(spacing: 8) {
            HStack(spacing: 0) {
                if width >= 260 { previous; Spacer(minLength: 0) }
                control("gobackward.15", size: 26, frame: jump, label: "Înapoi 15 secunde") { player.skip(-15) }
                Spacer(minLength: 0)
                Button { player.togglePlay() } label: {
                    Group {
                        if player.isLoading {
                            ProgressView().tint(Self.playInk)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(Self.playInk)
                                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        }
                    }
                    .frame(width: 72, height: 72)
                    .background(.white, in: Circle())
                    .softShadow()
                }
                .disabled(player.isLoading)
                .accessibilityLabel(player.isLoading ? "Se încarcă" : player.isPlaying ? "Pauză" : "Pornește")
                Spacer(minLength: 0)
                control("goforward.15", size: 26, frame: jump, label: "Înainte 15 secunde") { player.skip(15) }
                if width >= 260 { Spacer(minLength: 0); next }
            }
            if width < 260 {
                HStack { previous; Spacer(); next }
            }
        }
        .buttonStyle(.plain)
    }

    private static let playInk = Color(hex: 0x11262D)

    private var previous: some View {
        control("backward.end.fill", size: 20, frame: 44,
                label: player.position <= 5 ? "Povestea anterioară" : "De la începutul poveștii") {
            Task { await player.previous() }
        }
        .disabled(!player.hasPrevious)
    }

    private var next: some View {
        control("forward.end.fill", size: 20, frame: 44,
                label: player.following.map { "Povestea următoare, \($0.title)" } ?? "Povestea următoare") {
            Task { await player.next() }
        }
        .disabled(!player.hasNext)
    }

    private func control(_ symbol: String, size: CGFloat, frame: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .medium))
                .frame(width: frame, height: frame).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func options(width: CGFloat) -> some View {
        let count = size.isAccessibilitySize ? 1 : (width < 320 || size >= .xLarge ? 3 : 5)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: count), spacing: 16) {
            SpeedMenu()
            SleepMenu()
            Button { reading = true } label: {
                OptionLabel(symbol: "book", caption: "Text")
            }
            .accessibilityLabel("Textul poveștii")
            optionLayout(size) {
                AirPlayButton().frame(width: 44, height: 44)
                if size.isAccessibilitySize {
                    Text("AirPlay").font(.headline).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: size.isAccessibilitySize ? .leading : .center)
            Button { queueOpen = true } label: {
                OptionLabel(symbol: player.shuffle ? "shuffle" : "music.note.list", caption: "Coadă", active: player.shuffle)
            }
            .accessibilityLabel("Coadă")
            .accessibilityValue(player.shuffle ? "Amestecat" : "La rând")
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
        return VStack(spacing: 16) {
            Spacer()
            Image(systemName: night ? "moon.fill" : "book.closed.fill")
                .font(.system(size: 92))
                .foregroundStyle(FamilyPalette.stories.accent)
                .frame(width: 120, height: 120)
                .accessibilityHidden(true)
            Text(!night ? "Sfârșit" : name.isEmpty ? "Noapte bună" : "Noapte bună, \(name)")
                .font(.ktLargeTitle)
                .multilineTextAlignment(.center)
            Text(why == .sleepMidway ? "„\(story.title)” te așteaptă de unde a rămas." : "Povestea s-a terminat.\nNe auzim data viitoare.")
                .font(.ktBody)
                .foregroundStyle(Self.quiet)
                .multilineTextAlignment(.center)
            if night, let waiting = player.queuedNext {
                // The timer stopped the evening before the end of "Urmează": the rest waits for next time.
                HStack(spacing: 8) {
                    StoryCover(story: waiting, cornerRadius: 8).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("RĂMÂNE ÎN COADĂ PENTRU DATA VIITOARE")
                            .font(.system(.footnote, weight: .bold))
                            .foregroundStyle(FamilyPalette.stories.muted)
                        Text(waiting.title).font(.ktCallout)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FamilyPalette.stories.surface))
            }
            VStack(spacing: 8) {
                Button("Înapoi la povești") { player.showsPlayer = false }
                    .buttonStyle(StoryActionStyle(primary: false))
                Button(why == .sleepMidway ? "Continuă" : "Ascultă din nou") { player.resume() }
                    .font(.ktBodyEmphasis)
                    .foregroundStyle(FamilyPalette.stories.accent).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            Spacer()
        }
        .padding(.horizontal, FamilyLayout.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A thin white timeline that thickens while held; drag anywhere on it.
private struct SeekBar: View {
    let value: Double
    let total: Double
    let held: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onChange: (Double) -> Void
    let onCommit: (Double) -> Void

    init(value: Double, total: Double, held: Bool, _ onChange: @escaping (Double) -> Void, onCommit: @escaping (Double) -> Void) {
        self.value = value; self.total = total; self.held = held; self.onChange = onChange; self.onCommit = onCommit
    }

    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width)
            let p = total > 0 ? min(1, max(0, value / total)) : 0
            ZStack(alignment: .leading) {
                Rectangle().fill(.white.opacity(0.28))
                Rectangle().fill(.white).frame(width: w * p)
            }
            .frame(height: held ? 10 : 5)
            .clipShape(Capsule())
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: held)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in onChange(target(v.location.x, w)) }
                .onEnded { v in onCommit(target(v.location.x, w)) })
        }
        .frame(height: 44)
        .disabled(total <= 0)
        .accessibilityElement()
        .accessibilityLabel("Unde suntem în poveste")
        .accessibilityValue(total > 0 ? "\(clockTime(value)) din \(clockTime(total))" : "Durată necunoscută")
        .accessibilityAdjustableAction { dir in
            onCommit(min(total, max(0, value + (dir == .increment ? 15 : -15))))
        }
    }

    private func target(_ x: CGFloat, _ w: CGFloat) -> Double {
        Double(min(1, max(0, x / w))) * total
    }
}

@MainActor private func optionLayout<Content: View>(_ size: DynamicTypeSize, @ViewBuilder content: () -> Content) -> some View {
    let layout = size.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: 4))
    return layout { content() }
}

/// Only the icon under the controls; VoiceOver reads the name, and the accessibility text sizes show it.
private struct OptionLabel: View {
    var symbol: String?
    var text: String?
    let caption: String
    var active = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        optionLayout(size) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 20, weight: .medium)) }
                else if let text { Text(text).font(.body.weight(.semibold)) }
            }
            .frame(minWidth: 44, minHeight: 44)
            if size.isAccessibilitySize {
                Text(caption).font(.headline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: size.isAccessibilitySize ? .leading : .center)
        .foregroundStyle(active ? FamilyPalette.stories.accent : .white)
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
        view.activeTintColor = UIColor(FamilyPalette.stories.accent)
        view.accessibilityLabel = "AirPlay"
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
