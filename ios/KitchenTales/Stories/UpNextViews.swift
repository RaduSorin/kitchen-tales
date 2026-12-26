import SwiftUI

// "Urmează" (the story queue): the long-press items, the line and the list in the player, the
// child's "Acum sau După?", the card on Acasă and the small number on queued covers.

// MARK: Long-press items

/// "Redă următoarea" and "Adaugă la coadă", at the top of a story's long-press menu.
/// In kid mode only "Adaugă la coadă" (the child's own, up to `UpNext.kidLimit`).
struct QueueMenuItems: View {
    let story: Story
    @Environment(StoryPlayer.self) private var player
    @Environment(KitchenModel.self) private var kitchen
    @Environment(KidMode.self) private var kid

    var body: some View {
        if player.current?.id != story.id {
            if !kid.active {
                Button { tell(player.playNext(story)) } label: {
                    Label("Redă următoarea", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
            }
            Button { tell(player.addToQueue(story, byKid: kid.active)) } label: {
                Label("Adaugă la coadă", systemImage: "text.line.last.and.arrowtriangle.forward")
            }
        }
    }

    private func tell(_ result: StoryPlayer.QueueResult) {
        kitchen.say(StoryPlayer.message(result, playing: player.current != nil))
    }
}

/// A small gold number on a cover that waits in "Urmează" (its place in the list).
struct QueuePlaceBadge: View {
    let id: String
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        if let place = player.upNext.place(of: id) {
            Text(place, format: .number)
                .font(.system(.footnote, weight: .bold))
                .foregroundStyle(FamilyPalette.stories.onAccent)
                .frame(minWidth: 18, minHeight: 18)
                .padding(.horizontal, 4)
                .background(Capsule().fill(FamilyPalette.stories.accent))
                .accessibilityLabel("În coadă, a \(place)-a")
        }
    }
}

// MARK: In the player

/// The line under the player's buttons: what plays next. Tap it for the whole list.
struct UpNextLine: View {
    @Environment(StoryPlayer.self) private var player
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 8) {
                if let next = player.following {
                    StoryCover(story: next, cornerRadius: 8).frame(width: 34, height: 34)
                } else {
                    Image(systemName: "moon.fill")
                        .foregroundStyle(FamilyPalette.stories.accent)
                        .frame(width: 34, height: 34)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.caption(player))
                        .font(.system(.footnote, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(FamilyPalette.stories.muted)
                    Text(player.following?.title ?? "Nimic după povestea asta")
                        .font(.system(.subheadline, weight: .semibold))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                if !player.upNext.isEmpty {
                    Label("\(player.upNext.count)", systemImage: "list.bullet")
                        .font(.system(.footnote, weight: .bold))
                        .foregroundStyle(FamilyPalette.stories.accent)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(FamilyPalette.stories.accent.opacity(0.16)))
                }
                Image(systemName: "chevron.up").font(.footnote.bold()).opacity(0.5)
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FamilyPalette.stories.secondarySurface))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.spoken(player))
        .accessibilityHint("Deschide lista Urmează")
        .sheet(isPresented: $open) { UpNextSheet() }
    }

    static func caption(_ player: StoryPlayer) -> String {
        guard let next = player.following else { return "URMEAZĂ" }
        if player.queuedNext?.id == next.id {
            let byKid = player.upNext.items.first { $0.id == next.id }?.byKid ?? false
            return byKid ? "URMEAZĂ · ALES DE COPIL" : "URMEAZĂ · ALES DE TINE"
        }
        return "URMEAZĂ · DIN DOSAR"
    }

    static func spoken(_ player: StoryPlayer) -> String {
        guard let next = player.following else { return "Nu urmează nicio poveste" }
        return "Urmează: \(next.title)"
    }
}

/// The same sleep boundary is shown in the player and spoken by VoiceOver.
struct PlayerNextLine: View {
    let open: () -> Void
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let next = player.following
        let left = player.storiesUntilStop
        let title = Self.title(next, left: left) + Self.tail(next, left: left)
        Button(action: open) {
            HStack(spacing: 8) {
                if !size.isAccessibilitySize {
                    if let next, left != 0 {
                        StoryCover(story: next, cornerRadius: 8).frame(width: 32, height: 32)
                    } else {
                        Image(systemName: left == 0 ? "moon.fill" : "music.note.list")
                            .foregroundStyle(FamilyPalette.stories.accent).frame(width: 32, height: 32)
                    }
                }
                words(title, next: next != nil && left != 0)
                Image(systemName: "chevron.up").font(.footnote.weight(.semibold)).opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .overlay(alignment: .top) {
                Capsule().fill(.white.opacity(0.45)).frame(width: 36, height: 5).offset(y: -4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Self.lead(next, left: left) + title)
        .accessibilityHint("Deschide coada de redare")
    }

    /// "Urmează Peter Pan" on one line; the title goes under it when the text is large.
    private func words(_ title: String, next: Bool) -> some View {
        let large = size >= .xLarge
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            if next { Text("Urmează").font(.ktFootnote).opacity(0.85).fixedSize() }
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(large ? nil : 1)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func lead(_ next: Story?, left: Int?) -> String {
        guard next != nil, left != 0 else { return "" }
        return "Urmează: "
    }

    static func title(_ next: Story?, left: Int?) -> String {
        if left == 0 { return "Se oprește după povestea asta" }
        return next?.title ?? "Nimic după povestea asta"
    }

    static func tail(_ next: Story?, left: Int?) -> String {
        guard next != nil, left == 1 else { return "" }
        return " · apoi se oprește"
    }
}

/// "Urmează" as a sheet, from the stories home. In the player the same list is pulled up from its
/// bottom line (`PlayerQueue`).
struct UpNextSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            UpNextList()
                .storyPaper()
                .navigationTitle("Urmează")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Gata") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) { ClearQueueButton() }
                }
        }
        .presentationDetents([.large])
    }
}

/// Empties "Urmează" after a question; only for a grown-up, and only when something waits.
struct ClearQueueButton: View {
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid
    @State private var confirming = false

    var body: some View {
        if !kid.active && !player.queuedStories.isEmpty {
            Button(role: .destructive) { confirming = true } label: {
                Label("Golește coada", systemImage: "trash").labelStyle(.iconOnly)
            }
            .confirmationDialog("Golești coada de redare?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Golește coada", role: .destructive) { player.clearQueue() }
            } message: { Text("Povestea de acum va continua.") }
        } else {
            Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
        }
    }
}

struct UpNextList: View {
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid

    var body: some View {
        List {
            FamilySections(palette: .stories, items: [false, true], selection: player.shuffle,
                           label: { $0 ? "Amestecat" : "La rând" }) { player.shuffle = $0 }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            nowSection
            chosenSection
            folderSection
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .onAppear {
            if store.phase == .loaded { player.forgetMissing(Set(store.allStories.map(\.id))) }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.ktTitle3).foregroundStyle(FamilyPalette.stories.ink)
            .textCase(nil).accessibilityAddTraits(.isHeader)
    }

    private var upcoming: [Story] { player.queuedStories.map(\.story) + player.folderAfter(limit: 5) }

    /// The story after which the player stops by itself (the sleep timer), nil when it is the one
    /// playing now or not in the list.
    private var stopsAfter: String? {
        let list = upcoming
        guard let n = player.storiesUntilStop, n > 0, n <= list.count else { return nil }
        return list[n - 1].id
    }

    private var stopsNow: Bool { player.storiesUntilStop == 0 }

    private var stopNote: String? {
        SleepTimer.note(player.sleepTimer, storiesLeft: player.storiesUntilStop, left: player.sleepLeft)
    }

    @ViewBuilder private var nowSection: some View {
        if let current = player.current {
            Section {
                VStack(spacing: 16) {
                    HStack {
                        QueueRow(story: current, note: player.duration > 0 ? "\(clockTime(player.remaining)) rămase" : nil,
                                 moon: stopsNow, current: true)
                        Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                            .foregroundStyle(FamilyPalette.stories.accent)
                            .accessibilityLabel(player.isPlaying ? "Se redă" : "În pauză")
                    }
                    if player.duration > 0 {
                        StoryProgressLine(value: player.position / player.duration, height: 5)
                    }
                }
                .listRowBackground(FamilyPalette.stories.surface)
            } header: {
                heading("Acum")
            } footer: {
                if let stopNote { Text(stopNote).foregroundStyle(FamilyPalette.stories.muted) }
            }
        }
    }

    @ViewBuilder private var chosenSection: some View {
        let chosen = player.queuedStories
        let stop = stopsAfter
        let canMove = !kid.active && chosen.count == player.upNext.count && chosen.count > 1
        Section {
            if chosen.isEmpty && player.folderAfter(limit: 1).isEmpty {
                Text("Ține apăsat pe o poveste și alege „Adaugă la coadă”.")
                    .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                    .listRowBackground(Color.clear)
            }
            ForEach(chosen) { item in
                Button { Task { await player.playFromQueue(item.story, store: store) } } label: {
                    QueueRow(story: item.story, note: item.byKid ? "Ales de copil" : nil,
                             moon: stop == item.story.id, handle: canMove)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .deleteDisabled(kid.active && !item.byKid)
                .moveDisabled(!canMove)
                .accessibilityActions {
                    if canMove, let i = chosen.firstIndex(where: { $0.story.id == item.story.id }) {
                        if i > 0 {
                            Button("Mută mai sus") { player.moveInQueue(from: IndexSet(integer: i), to: i - 1) }
                        }
                        if i + 1 < chosen.count {
                            Button("Mută mai jos") { player.moveInQueue(from: IndexSet(integer: i), to: i + 2) }
                        }
                    }
                }
            }
            .onDelete { offsets in
                for i in offsets where chosen.indices.contains(i) && (!kid.active || chosen[i].byKid) {
                    player.removeFromQueue(chosen[i].story.id)
                }
            }
            .onMove { offsets, destination in
                if canMove { player.moveInQueue(from: offsets, to: destination) }
            }
        } header: {
            if !chosen.isEmpty || player.folderAfter(limit: 1).isEmpty { heading("În continuare") }
        } footer: {
            if kid.active { Text(Self.kidNote(player.upNext.kidCount)) }
        }
    }

    @ViewBuilder private var folderSection: some View {
        let rest = player.folderAfter(limit: 5)
        let stop = stopsAfter
        if !rest.isEmpty {
            Section {
                ForEach(rest) { story in
                    QueueRow(story: story, note: nil, moon: stop == story.id)
                        .listRowBackground(Color.clear)
                }
            } header: {
                heading(player.queuedStories.isEmpty ? "În continuare" : Self.folderTitle(player))
            }
        }
    }

    static func folderTitle(_ player: StoryPlayer) -> String {
        let name = player.queue.first.map(StoryLibrary.folderOf) ?? ""
        let base = name.isEmpty ? "Apoi, de la sine" : "Apoi din \(name)"
        return player.shuffle ? base + " · amestecat" : base
    }

    static func kidNote(_ chosen: Int) -> String {
        let left = max(0, UpNext.kidLimit - chosen)
        if left == 0 { return "Ai ales toate poveștile pentru acum." }
        return left == 1 ? "Mai poți alege o poveste." : "Mai poți alege \(left) povești."
    }
}

private struct QueueRow: View {
    let story: Story
    let note: String?
    let moon: Bool
    var current = false
    var handle = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(spacing: 16) {
            if !size.isAccessibilitySize {
                StoryCover(story: story, cornerRadius: 12)
                    .frame(width: current ? 66 : 56, height: current ? 66 : 56)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(story.title).font(.ktBodyEmphasis).foregroundStyle(FamilyPalette.stories.ink)
                let detail = current ? note ?? story.minutesLabel ?? "" : Self.detail(story, note: note)
                if !detail.isEmpty {
                    Text(detail).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if moon {
                Image(systemName: "moon.fill").foregroundStyle(FamilyPalette.stories.accent)
                    .accessibilityLabel("Aici se oprește")
            }
            if handle {
                Image(systemName: "line.3.horizontal").foregroundStyle(FamilyPalette.stories.muted)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    static func detail(_ story: Story, note: String?) -> String {
        [note, story.minutesLabel].compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: Kid mode: "Acum sau După?"

extension View {
    /// In kid mode, a story tapped while another one plays asks "Acum sau După?".
    func kidQueueChoice() -> some View { modifier(KidQueueChoice()) }
}

private struct KidQueueChoice: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(StoryPlayer.self) private var player
    @Environment(KitchenModel.self) private var kitchen

    func body(content: Content) -> some View {
        content.accessibilityHidden(player.pendingChoice != nil).overlay {
            if let choice = player.pendingChoice {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                        .onTapGesture { player.pendingChoice = nil }
                    KidChoiceCard(story: choice.story, full: !player.upNext.kidHasRoom) { now in
                        Task {
                            let result = await player.answer(choice, now: now)
                            if let result { kitchen.say(StoryPlayer.message(result, playing: true)) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .accessibilityAction(.escape) { player.pendingChoice = nil }
                }
                .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: player.pendingChoice?.id)
    }
}

private struct KidChoiceCard: View {
    @Environment(\.dynamicTypeSize) private var size
    let story: Story
    let full: Bool
    let choose: (Bool) -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            choices
            ScrollView { choices }
        }
        .frame(maxWidth: 360)
    }

    private var choices: some View {
        VStack(spacing: 16) {
            if !size.isAccessibilitySize {
                StoryCover(story: story, cornerRadius: 16).frame(width: 140, height: 140)
            }
            Text(story.title)
                .font(.custom(AppFont.kidsHeavy, size: 22, relativeTo: .title2))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Când o asculți?")
                .font(.custom(AppFont.kidsSemibold, size: 18, relativeTo: .headline))
                .foregroundStyle(FamilyPalette.stories.muted)
            FamilyLayout.row(size) {
                big("play.fill", "Acum", primary: true) { choose(true) }
                big("moon.fill", "După", primary: false) { choose(false) }
                    .disabled(full)
                    .opacity(full ? 0.4 : 1)
            }
        }
        .foregroundStyle(FamilyPalette.stories.ink)
        .padding(16)
        .frame(maxWidth: 360)
        .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: 24))
    }

    private func big(_ symbol: String, _ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button { action() } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 30, weight: .bold))
                Text(title).font(.custom(AppFont.kidsHeavy, size: 20, relativeTo: .title3))
            }
            .foregroundStyle(primary ? FamilyPalette.stories.onAccent : FamilyPalette.stories.accent)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(primary ? FamilyPalette.stories.accent : FamilyPalette.stories.secondarySurface))
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: Acasă

/// On Acasă while nothing plays: the stories waiting in "Urmează", ready to start at bedtime.
struct QueueTonightCard: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @State private var open = false

    var body: some View {
        let list = player.queuedStories.map(\.story)
        if player.current == nil, let first = list.first {
            FamilyLayout.row(size) {
                Button { open = true } label: {
                    HStack(spacing: 16) {
                        StoryCover(story: first, cornerRadius: 12).frame(width: 52, height: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.heading(list))
                                .font(.system(.footnote, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(FamilyPalette.stories.accent)
                            Text(Self.titles(list))
                                .font(.ktBodyEmphasis)
                                .foregroundStyle(FamilyPalette.stories.ink)
                                .lineLimit(size.isAccessibilitySize ? nil : 2)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { Task { await player.playQueue(store: store) } } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(FamilyPalette.stories.onAccent)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(FamilyPalette.stories.accent))
                }
                .accessibilityLabel("Pornește coada")
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FamilyPalette.stories.accent.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(FamilyPalette.stories.accent.opacity(0.3)))
            .sheet(isPresented: $open) { UpNextSheet() }
        }
    }

    static func heading(_ list: [Story]) -> String {
        let minutes = Int((list.compactMap(\.durationSec).reduce(0, +) / 60).rounded())
        let count = list.count == 1 ? "1 POVESTE" : "\(list.count) POVEȘTI"
        return minutes > 0 ? "COADA TA · \(count) · \(minutes) MIN" : "COADA TA · \(count)"
    }

    static func titles(_ list: [Story]) -> String {
        list.prefix(3).map(\.title).joined(separator: ", ") + (list.count > 3 ? "…" : "")
    }
}
