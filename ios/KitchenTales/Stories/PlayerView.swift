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

    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let story = player.current {
            Group {
                if let why = player.stopped {
                    ScrollView { stoppedPage(story, why).padding(.vertical, 28) }
                } else {
                    page(story)
                }
            }
            .foregroundStyle(FamilyPalette.stories.ink)
            .storyPaper()
            .kidQueueChoice()
            .onChange(of: story.id) { scrubbing = nil }
            .alert("Nu se poate reda", isPresented: .constant(player.failure != nil)) {
                Button("Reîncearcă") { Task { await player.retry() } }
                Button("Închide", role: .cancel) { player.close() }
            } message: { Text(player.failure ?? "") }
        }
    }

    /// The cover gives up room before the transport controls. Short screens can scroll all the way to the queue.
    static func coverSide(width: CGFloat, height: CGFloat, largeText: Bool) -> CGFloat {
        min(max(0, width - 48), largeText ? 150 : 300, max(96, height - (largeText ? 570 : 490)))
    }

    private func page(_ story: Story) -> some View {
        GeometryReader { geo in
            let side = Self.coverSide(width: geo.size.width, height: geo.size.height, largeText: size >= .xxLarge)
            ScrollView {
                VStack(spacing: 16) {
                    header(story)
                    StoryCover(story: story, cornerRadius: 22)
                        .frame(width: side, height: side)
                        .shadow(color: .black.opacity(0.16), radius: 10, y: 6)
                        .accessibilityHidden(true)
                    titleRow(story)
                    timeline
                    controls(width: geo.size.width - 40)
                    if player.sleepTimer != .never {
                        Text(Self.stopNote(player.sleepTimer))
                            .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                            .accessibilityHidden(true)
                    }
                    options(width: geo.size.width - 40)
                    PlayerNextLine { queueOpen = true }
                }
                .padding(.horizontal, FamilyLayout.gutter)
                .padding(.top, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $reading) { StoryTextSheet(story: story) }
        .sheet(isPresented: $queueOpen) { UpNextSheet() }
    }

    private func header(_ story: Story) -> some View {
        HStack(spacing: 8) {
            Button { player.showsPlayer = false } label: {
                Image(systemName: "chevron.down").font(.headline)
                    .frame(width: 44, height: 44)
                    .background(FamilyPalette.stories.secondarySurface, in: Circle())
            }
            .accessibilityLabel("Minimizează playerul")
            Text(StoryLibrary.folderOf(story))
                .font(.headline).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            if kid.active {
                Color.clear.frame(width: 44, height: 44)
            } else {
                StoryMoreMenu(story: story)
                    .background(FamilyPalette.stories.secondarySurface, in: Circle())
            }
        }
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
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.title).font(.ktTitle).accessibilityAddTraits(.isHeader)
                Text(Self.subtitle(s)).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !kid.active { FavoriteButton(story: s) }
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
        let known = total > 0 && !player.isLoading
        let end = showsRemaining ? "−\(clockTime(max(0, total - shown)))" : clockTime(total)
        return VStack(spacing: 0) {
            SeekBar(value: shown, total: total) { scrubbing = $0 } onCommit: { target in
                player.seek(to: target)
                scrubbing = nil
            }
            HStack {
                Text(clockTime(shown))
                Spacer()
                Button { showsRemaining.toggle() } label: {
                    Text(known ? end : "—").frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                }
                .buttonStyle(.plain)
                .disabled(!known)
                .accessibilityLabel(showsRemaining ? "Arată durata totală" : "Arată timpul rămas")
                .accessibilityValue(known ? end : "Durată necunoscută")
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(FamilyPalette.stories.muted)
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
                            ProgressView().tint(FamilyPalette.stories.onAccent)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(FamilyPalette.stories.onAccent)
                                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        }
                    }
                    .frame(width: 72, height: 72)
                    .background(FamilyPalette.stories.accent, in: Circle())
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

    private var previous: some View {
        control("backward.end", size: 19, frame: 44,
                label: player.position <= 5 ? "Povestea anterioară" : "De la începutul poveștii") {
            Task { await player.previous() }
        }
        .disabled(!player.hasPrevious)
    }

    private var next: some View {
        control("forward.end", size: 19, frame: 44,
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
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: count), spacing: 12) {
            SpeedMenu()
            SleepMenu()
            Button { reading = true } label: {
                OptionLabel(symbol: "book", caption: "Text")
            }
            .accessibilityLabel("Textul poveștii")
            optionLayout(size) {
                AirPlayButton().frame(width: 44, height: 44)
                Text("AirPlay").font(size.isAccessibilitySize ? .headline : .caption.bold())
                    .accessibilityHidden(true)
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
        return VStack(spacing: 18) {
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
                .foregroundStyle(FamilyPalette.stories.muted)
                .multilineTextAlignment(.center)
            if night, let waiting = player.queuedNext {
                // The timer stopped the evening before the end of "Urmează": the rest waits for next time.
                HStack(spacing: 10) {
                    StoryCover(story: waiting, cornerRadius: 6).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("RĂMÂNE ÎN COADĂ PENTRU DATA VIITOARE")
                            .font(.system(.caption2, weight: .bold))
                            .foregroundStyle(FamilyPalette.stories.muted)
                        Text(waiting.title).font(.ktCallout)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FamilyPalette.stories.surface))
            }
            VStack(spacing: 12) {
                Button("Înapoi la povești") { player.showsPlayer = false }
                    .font(.ktBodyEmphasis)
                    .padding(.horizontal, 22).frame(minHeight: 44)
                    .background(Capsule().fill(FamilyPalette.stories.accent.opacity(0.14)))
                Button(why == .sleepMidway ? "Continuă" : "Ascultă din nou") { player.resume() }
                    .font(.ktBodyEmphasis)
                    .foregroundStyle(FamilyPalette.stories.accent).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                Capsule().fill(FamilyPalette.stories.accent).frame(width: 8 + w * p, height: 4)
                Circle().fill(FamilyPalette.stories.accent).frame(width: 12, height: 12).offset(x: w * p + 2)
            }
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
        Double(min(1, max(0, (x - 8) / w))) * total
    }
}

@MainActor private func optionLayout<Content: View>(_ size: DynamicTypeSize, @ViewBuilder content: () -> Content) -> some View {
    let layout = size.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 2))
    return layout { content() }
}

private struct OptionLabel: View {
    var symbol: String?
    var text: String?
    let caption: String
    var active = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        optionLayout(size) {
            Group {
                if let symbol { Image(systemName: symbol).font(.system(size: 21, weight: .medium)) }
                else if let text { Text(text).font(.body.bold()) }
            }
            .frame(minWidth: 44, minHeight: 44)
            Text(caption)
                .font(size.isAccessibilitySize ? .headline : .caption.bold())
                .multilineTextAlignment(size.isAccessibilitySize ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: size.isAccessibilitySize ? .leading : .center)
        .foregroundStyle(active ? FamilyPalette.stories.accent : FamilyPalette.stories.ink)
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
        view.tintColor = UIColor(FamilyPalette.stories.ink)
        view.activeTintColor = UIColor(FamilyPalette.stories.accent)
        view.accessibilityLabel = "AirPlay"
        view.prioritizesVideoDevices = false
        return view
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
