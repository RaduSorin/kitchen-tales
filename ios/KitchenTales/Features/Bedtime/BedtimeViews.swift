import SwiftUI

/// Profil › Copilul › "Ora de culcare": the time, the days, the reminder and what happens during
/// the routine (concept part B, screen 1).
struct BedtimeSettingsView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(StoryStore.self) private var stories
    @Environment(AreaModel.self) private var area
    @Environment(\.profileNight) private var night
    @Bindable private var bedtime = Bedtime.shared
    @State private var denied = false
    private var palette: FamilyPalette { night ? .stories : .kitchen }

    var body: some View {
        let name = profile.settings.childName
        ProfilePage(title: "Ora de culcare") {
            Section {
                Toggle("Rutina de seară", isOn: Binding(get: { bedtime.settings.enabled }, set: { on in turn(on) }))
                if bedtime.settings.enabled {
                    DatePicker("Ora", selection: bedtime.clock, displayedComponents: .hourAndMinute)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Zilele").font(.ktBody)
                        BedtimeDays(palette: palette)
                    }
                    .padding(.vertical, 4)
                    Picker("Memento înainte", selection: $bedtime.settings.reminderMinutes) {
                        ForEach(Bedtime.reminderChoices, id: \.self) { m in Text(m == 0 ? "la ora fixă" : "\(m) min").tag(m) }
                    }
                }
            } header: {
                header("Rutina")
            } footer: {
                Text(denied ? "Notificările sunt oprite pentru Bucătăria. Pornește-le din Configurări ca să primești mementoul."
                     : "\(name.isEmpty ? "Copilul" : name) primește un memento pe ecranul blocat, apoi ecranul de noapte cu poveștile la rând.")
            }
            .profileRows(night)

            if bedtime.settings.enabled {
                Section {
                    Picker("Povești la rând", selection: $bedtime.settings.stories) {
                        ForEach(Bedtime.storyChoices, id: \.self) { n in Text("\(n)").tag(n) }
                    }
                    Picker("Din dosarul", selection: $bedtime.settings.folder) {
                        Text("Favorite").tag(String?.none)
                        ForEach(stories.allFolders, id: \.self) { folder in Text(folder).tag(String?.some(folder)) }
                    }
                    Toggle("Mod copil cât merge", isOn: $bedtime.settings.kidMode)
                        .disabled(!profile.settings.hasPin)
                    Toggle("Pornește cu modul Somn", isOn: $bedtime.settings.withSleepFocus)
                } header: {
                    header("În timpul rutinei")
                } footer: {
                    Text(profile.settings.hasPin
                         ? "Pentru modul Somn: Configurări › Concentrare › Somn › Filtre de concentrare › Bucătăria."
                         : "Modul copil cere un PIN (mai sus, în Copilul). Pentru modul Somn: Configurări › Concentrare › Somn › Filtre › Bucătăria.")
                }
                .profileRows(night)

                Section {
                    Button { Task { await area.openNight() } } label: { Label("Încearcă acum ecranul de noapte", systemImage: "moon.stars.fill") }
                        .buttonStyle(.ktPrimaryWide)
                }
                .listRowBackground(Color.clear)
            }
        }
    }

    private func turn(_ on: Bool) {
        bedtime.settings.enabled = on
        guard on else { return }
        Task { denied = !(await bedtime.requestPermission()) }
    }

    private func header(_ text: String) -> some View {
        Text(text).textCase(nil).font(.ktTitle3).foregroundStyle(palette.ink)
    }
}

/// The seven days share the row, so each one keeps a full 44 pt target on a small phone too.
struct BedtimeDays: View {
    var palette: FamilyPalette = .kitchen
    private let bedtime = Bedtime.shared

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Bedtime.dayLetters, id: \.weekday) { day in
                let on = bedtime.settings.days.contains(day.weekday)
                Button {
                    if on { bedtime.settings.days.remove(day.weekday) } else { bedtime.settings.days.insert(day.weekday) }
                    Haptics.select()
                } label: {
                    Text(day.letter).font(.ktBodyEmphasis)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(on ? palette.onAccent : palette.ink)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(on ? palette.accent : palette.secondarySurface))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

extension Bedtime {
    /// The hour and minute as the date a time picker works with.
    var clock: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: self.settings.hour, minute: self.settings.minute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            self.settings.hour = c.hour ?? 20
            self.settings.minute = c.minute ?? 30
        })
    }
}

/// The night screen (concept part B, screen 3): the moon, "Noapte bună, Ana", three big steps the
/// child ticks, tonight's stories and one button. The light goes down while it shows.
struct BedtimeNightView: View {
    @Environment(StoryStore.self) private var stories
    @Environment(ProfileStore.self) private var profile
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area
    @Environment(\.dismiss) private var dismiss
    @Bindable private var bedtime = Bedtime.shared

    private static let steps = [("Pijama", "tshirt.fill"), ("Dinți", "mouth.fill"), ("În pat", "bed.double.fill")]

    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let list = tonight
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let first = list.first {
                        let edge: CGFloat = size.isAccessibilitySize ? 118 : 198
                        StoryCover(story: first, cornerRadius: 24)
                            .frame(width: edge, height: edge)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                    Text(greeting).font(.ktTitle).accessibilityAddTraits(.isHeader)
                    routine
                    if list.isEmpty {
                        Text("Nu sunt povești disponibile pentru seara asta.")
                            .foregroundStyle(FamilyPalette.stories.muted)
                    } else {
                        Text("Poveștile de seară").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                        Text(subtitle(list)).font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, story in
                            plannedStory(story, number: index + 1)
                        }
                        Button { start(list) } label: { Label("Pornește poveștile", systemImage: "play.fill") }
                            .buttonStyle(StoryActionStyle())
                    }
                }
                .foregroundStyle(FamilyPalette.stories.ink)
                .padding(FamilyLayout.gutter)
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .storyPaper()
            .navigationTitle("Noapte bună")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: close) { Label("Închide", systemImage: "xmark") }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .onAppear { bedtime.dim(true) }
        .onDisappear { if !StoryPlayer.shared.isPlaying { bedtime.dim(false) } }
    }

    private var routine: some View {
        FamilyLayout.row(size) {
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, step in
                let on = bedtime.ticked.contains(i)
                Button {
                    if on { bedtime.ticked.remove(i) } else { bedtime.ticked.insert(i); Haptics.success() }
                } label: {
                    Label(step.0, systemImage: on ? "checkmark" : step.1)
                        .font(.subheadline.bold())
                        .foregroundStyle(on ? FamilyPalette.stories.onAccent : FamilyPalette.stories.ink)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(on ? FamilyPalette.stories.accent : FamilyPalette.stories.secondarySurface,
                                    in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func plannedStory(_ story: Story, number: Int) -> some View {
        HStack(spacing: 16) {
            if !size.isAccessibilitySize {
                StoryCover(story: story, cornerRadius: 12).frame(width: 56, height: 56)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(story.title).font(.headline)
                let meta = detail(story)
                if !meta.isEmpty { Text(meta).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted) }
            }
            Spacer(minLength: 0)
            Text("\(number)").font(.headline.monospacedDigit()).foregroundStyle(FamilyPalette.stories.accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(number), \(story.title), \(detail(story))")
    }

    private var startsKidMode: Bool { bedtime.settings.kidMode && profile.settings.hasPin && !kid.active }

    private var tonight: [Story] {
        let folders = startsKidMode ? profile.settings.kidFolders : stories.kidFolders
        let available = StoryLibrary.permitted(stories.stories, folders: folders)
        let plan = Bedtime.tonight(available, folder: bedtime.settings.folder, count: bedtime.settings.stories,
                                   last: PlaybackMemory.lastStoryId, played: PlaybackMemory.played, position: PlaybackMemory.position)
        return Bedtime.playbackOrder(plan, queuedIDs: StoryPlayer.shared.upNext.ids, available: available)
    }

    private var greeting: String {
        let name = profile.settings.childName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Noapte bună" : "Noapte bună, \(name)"
    }

    private func subtitle(_ list: [Story]) -> String {
        let count = list.count == 1 ? "o poveste" : "\(list.count) povești"
        let length = Bedtime.lengthLabel(list)
        return length.isEmpty ? count : "\(count) · \(length)"
    }

    private func detail(_ story: Story) -> String {
        let pos = PlaybackMemory.position(story.id)
        let minutes = story.minutesLabel ?? ""
        if pos > 5, story.id == PlaybackMemory.lastStoryId { return [minutes, "continuă de la \(clockTime(pos))"].filter { !$0.isEmpty }.joined(separator: " · ") }
        return minutes
    }

    private func start(_ list: [Story]) {
        guard let first = list.first else { return }
        let player = StoryPlayer.shared
        if startsKidMode {
            stories.kidFolders = profile.settings.kidFolders
            player.useLibrary(stories)
            let minutes = Int((list.compactMap(\.durationSec).reduce(0, +) / 60).rounded()) + 10
            kid.start(minutes: max(profile.settings.kidMinutes, minutes))
        }
        player.shuffle = false
        player.sleepTimer = .stories(max(1, list.count))
        area.current = .stories
        bedtime.showsNight = false
        Task {
            trackBadge(.bedtime)
            await player.play(first, queue: list, store: stories)
            // Let the night screen go away before the player opens over it.
            try? await Task.sleep(for: .milliseconds(600))
            player.showsPlayer = true
        }
    }

    private func close() {
        bedtime.dim(false)
        bedtime.showsNight = false
        dismiss()
    }
}
