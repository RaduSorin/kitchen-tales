import SwiftUI

/// Acasă on the recipes side, style B "Caiet de familie": the side menu as the navigation title
/// ("Caietul de rețete ⌄") with today's date in handwriting, today's dish as a polaroid with a
/// family note on a sticky note (swipe for the one being cooked or the newest), Gătește and
/// Planifică or Pune în listă, then the rest of the week, ideas when today is empty, tonight's story and the
/// notebook's categories, all as grouped lists.
struct RecipesHomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var path: [RecipeRoute] = []
    @State private var heroPage: String?
    @State private var scrolled = false
    @State private var showsNew = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 2) {
                        AreaSwitchTitle(title: "Caietul de rețete")
                        Text(NotebookDate.today())
                            .font(.ktHand)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 20)
                    if store.recipes.isEmpty {
                        emptyState
                    } else {
                        hero
                        VStack(alignment: .leading, spacing: 24) {
                            RestOfWeek()
                            if store.today.isEmpty { TodayIdeasGroup() }
                            TonightStory()
                            categories
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 24)
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 50 } action: { _, now in scrolled = now }
            .scrollIndicators(.hidden)
            .ktKitchenBackground()
            .refreshable { await store.refresh() }
            .navigationTitle("Caietul de rețete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    AreaSwitchTitle(title: "Caietul de rețete", large: false)
                        .opacity(scrolled ? 1 : 0)
                        .allowsHitTesting(scrolled)
                        // Invisible until the page scrolls: not a second, unseen button for VoiceOver.
                        .accessibilityHidden(!scrolled)
                }
                ToolbarItem(placement: .topBarTrailing) { RoundPlusButton(label: "Rețetă nouă") { showsNew = true } }
                ToolbarItem(placement: .topBarTrailing) { ProfileButton() }
            }
            .recipeDestinations()
        }
        .fullScreenCover(isPresented: $showsNew) {
            RecipeEditorScreen(recipe: nil, server: store.server) { saved in
                showsNew = false
                if let saved { path.append(.recipe(saved.id)) }
            }
        }
        .task {
            if ["recipe", "cook", "cook-ingredients", "recipe-delete", "recipe-steps", "recipe-notes", "recipe-facts"].contains(LaunchOptions.screen), let first = store.recipes.first, path.isEmpty {
                path = [.recipe(first.id)]
            }
            if ["search", "search-results"].contains(LaunchOptions.screen), path.isEmpty { path = [.search] }
        }
    }

    // MARK: Hero

    private var hero: some View {
        let slides = store.heroSlides
        let current = slides.first { $0.id == heroPage } ?? slides.first
        return VStack(alignment: .leading, spacing: 18) {
            TabView(selection: $heroPage) {
                ForEach(Array(slides.enumerated()), id: \.element.id) { i, slide in
                    HeroPolaroid(slide: slide, tilt: i.isMultiple(of: 2) ? -2 : 1.5) {
                        path.append(.recipe(slide.recipe.id))
                    }
                    .tag(Optional(slide.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: slides.count > 1 ? .automatic : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .interactive))
            .frame(height: 330)
            if let r = current?.recipe {
                HStack(spacing: 10) {
                    Button { kitchen.cook(r) } label: {
                        Label(current?.primary ?? "Gătește", systemImage: "play.fill")
                    }
                    .buttonStyle(.ktPrimary)
                    .accessibilityLabel(Self.spoken(current?.primary ?? "Gătește", r))
                    secondAction(current?.kind, r)
                }
                .padding(.horizontal, 20)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: heroPage)
    }

    /// The photo already opens the recipe, so the second button does the next useful thing: the
    /// shopping for a dish that is planned or cooking, a day for any other.
    @ViewBuilder private func secondAction(_ kind: HeroSlide.Kind?, _ r: Recipe) -> some View {
        switch kind {
        case .planned, .cooking:
            Button("Pune în listă") { putOnList(r) }
                .buttonStyle(.ktSecondary)
                .accessibilityLabel(Self.spoken("Pune în listă", r))
        default:
            Button("Planifică") { kitchen.plan(r) }
                .buttonStyle(.ktSecondary)
                .accessibilityLabel(Self.spoken("Planifică", r))
        }
    }

    /// What a hero button says to VoiceOver: the word on it and which recipe it is about.
    static func spoken(_ word: String, _ r: Recipe) -> String { "\(word): \(r.title)" }

    private func putOnList(_ r: Recipe) {
        Task {
            if let added = await store.addToShopping(r) {
                Haptics.success()
                kitchen.say(added == 0 ? "Sunt deja în listă" : "Am pus \(added) ingrediente în listă")
            } else {
                Haptics.warning()
                kitchen.say("Nu am putut pune în listă. Verifică internetul.")
            }
        }
    }

    // MARK: Categories

    @ViewBuilder private var categories: some View {
        if !store.categories.isEmpty {
            NotebookGroup(title: "Caietul tău") {
                ForEach(Array(store.categories.enumerated()), id: \.element.name) { i, group in
                    if i > 0 { NotebookDivider(inset: 68) }
                    NavigationLink(value: RecipeRoute.category(group.name)) {
                        HStack(spacing: 12) {
                            if let first = group.recipes.first {
                                RecipePhoto(recipe: first, cornerRadius: 8).frame(width: 40, height: 40)
                            }
                            Text(group.name).font(.ktBody).foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(group.recipes.count)").font(.ktCallout).foregroundStyle(Theme.muted).monospacedDigit()
                            RowChevron()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 100)
            switch store.phase {
            case .loading, .idle:
                ProgressView().tint(Theme.accent)
                Text("Se încarcă rețetele…").font(.ktCallout).foregroundStyle(Theme.muted)
            case .failed(let message):
                EmptyStateView(symbol: "wifi.exclamationmark", title: "Nu am putut încărca", message: message)
                Button("Încearcă din nou") { Task { await store.refresh() } }.buttonStyle(.ktPrimary)
            case .loaded:
                EmptyStateView(symbol: "fork.knife", title: "Caietul e gol",
                               message: "Adaugă prima rețetă cu +: o scrii, o iei dintr-un link sau o faci cu AI.")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

// MARK: - Hero

/// Today's dish as a polaroid, with the caption in handwriting and the recipe's first note on a
/// sticky note at its corner.
private struct HeroPolaroid: View {
    let slide: HeroSlide
    let tilt: Double
    let open: () -> Void

    var body: some View {
        let r = slide.recipe
        Button(action: open) {
            Polaroid(caption: Self.caption(slide), tilt: tilt) {
                RecipePhoto(recipe: r, cornerRadius: 0)
                    .frame(width: 250, height: 200)
            }
            .overlay(alignment: .bottomTrailing) {
                if let note = r.stickyNote {
                    StickyNote(text: note, tilt: 4, width: 124)
                        .offset(x: 70, y: -26)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 30)
            .padding(.trailing, 60)
            .padding(.vertical, 14)
        }
        .buttonStyle(PressScale())
        .recipeContextMenu(r)
        .accessibilityLabel("\(r.title), \(slide.eyebrow)")
    }

    /// "ciorbă de perișoare · azi".
    static func caption(_ slide: HeroSlide) -> String {
        let title = slide.recipe.title.lowercased(with: Locale(identifier: "ro"))
        let when: String = switch slide.kind {
        case .cooking(let step): "pasul \(step + 1)"
        case .planned: "azi"
        case .newest: "nouă"
        case .fromBook: ""
        }
        return when.isEmpty ? title : "\(title) · \(when)"
    }
}

// MARK: - The rest of the week

/// "Restul săptămânii": the next days with their first dish, or "Nimic plănuit" and Alege.
private struct RestOfWeek: View {
    @Environment(RecipeStore.self) private var store
    @State private var adding: DayPick?

    var body: some View {
        let days = Self.nextDays()
        NotebookGroup(title: "Restul săptămânii") {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                if i > 0 { NotebookDivider() }
                row(day)
            }
        }
        .sheet(item: $adding) { pick in PickRecipeSheet(day: pick.day) }
    }

    @ViewBuilder private func row(_ day: Date) -> some View {
        let dishes = store.entries(on: day).compactMap { store.recipe($0.recipeId) }
        let name = RecipeText.dayName(day)
        if let first = dishes.first {
            NavigationLink(value: RecipeRoute.recipe(first.id)) {
                HStack(spacing: 12) {
                    dayLabel(name)
                    Text(Self.dishes(dishes))
                        .font(.ktBody).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 4)
                    RowChevron()
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .recipeContextMenu(first)
        } else {
            HStack(spacing: 12) {
                dayLabel(name)
                Text("Nimic plănuit").font(.ktBody).foregroundStyle(Theme.muted)
                Spacer(minLength: 4)
                Button("Alege") { adding = DayPick(day: day) }
                    .font(.ktBodyEmphasis)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Alege ceva pentru \(name.lowercased(with: Locale(identifier: "ro")))")
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
        }
    }

    private func dayLabel(_ name: String) -> some View {
        Text(name)
            .font(.system(.body, design: .serif).italic())
            .foregroundStyle(Theme.text)
            .frame(width: 88, alignment: .leading)
    }

    /// "Ciorbă de perișoare", or "Ciorbă de perișoare +1" when the day has more.
    static func dishes(_ list: [Recipe]) -> String {
        guard let first = list.first else { return "" }
        return list.count > 1 ? "\(first.title) +\(list.count - 1)" : first.title
    }

    /// Tomorrow to Sunday; on a Saturday or Sunday, the next three days.
    static func nextDays(from now: Date = Date()) -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let week = RecipeText.weekDays(of: today).filter { $0 > today }
        if week.count >= 2 { return week }
        return (1...3).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }
}

// MARK: - Ideas

/// Nothing planned today: three dishes from the notebook, each with "+ Azi".
private struct TodayIdeasGroup: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var round = 0

    var body: some View {
        let list = TodayIdeas.ideas(store.recipes, logs: store.logsById, exclude: store.plannedThisWeek, round: round)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                NotebookGroup(title: "Idei pentru azi", trailing: "nimic în plan") {
                    ForEach(Array(list.enumerated()), id: \.offset) { i, idea in
                        if i > 0 { NotebookDivider(inset: 68) }
                        HStack(spacing: 12) {
                            NavigationLink(value: RecipeRoute.recipe(idea.recipe.id)) {
                                HStack(spacing: 12) {
                                    RecipePhoto(recipe: idea.recipe, cornerRadius: 8).frame(width: 40, height: 40)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(idea.recipe.title).font(.ktBody).foregroundStyle(Theme.text).lineLimit(1)
                                        Text(idea.why).font(.ktFootnote).foregroundStyle(Theme.muted).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Button {
                                Task { if await store.planRecipe(idea.recipe, on: Date()) { kitchen.say("\(idea.recipe.title) e în meniul de azi") } }
                            } label: {
                                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Pune \(idea.recipe.title) în meniul de azi")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    }
                }
                Button { withAnimation(.snappy) { round += 1 } } label: {
                    Label("Alte idei", systemImage: "arrow.clockwise")
                }
                .font(.ktCallout.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
            }
        }
    }
}

// MARK: - Tonight's story

/// "Pentru Matei, diseară": tonight's story on the recipes side, the one paused halfway or a
/// different one each day; tap plays it.
private struct TonightStory: View {
    @Environment(StoryStore.self) private var stories
    @Environment(StoryPlayer.self) private var player
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        let child = profile.settings.childName.isEmpty ? "cei mici" : profile.settings.childName
        if let pick = Self.pick(stories.stories) {
            NotebookGroup(title: Self.kicker(pick.resume, child: child)) {
                Button {
                    Task { await player.play(pick.story, store: stories) }
                    player.showsPlayer = true
                } label: {
                    HStack(spacing: 12) {
                        StoryCover(story: pick.story, cornerRadius: 8)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pick.story.title)
                                .font(.system(.body, design: .serif).italic())
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            Text([pick.resume ? "Continuă" : "Ascultă", pick.story.minutesLabel].compactMap { $0 }.joined(separator: " · "))
                                .font(.ktFootnote)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "play.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    static func kicker(_ resume: Bool, child: String) -> String {
        resume ? "Ați rămas la jumătate" : "Povestea zilei pentru \(child)"
    }

    static func pick(_ list: [Story]) -> (story: Story, resume: Bool)? {
        guard !list.isEmpty else { return nil }
        let last = PlaybackMemory.lastStoryId.flatMap { id in list.first { $0.id == id } }
        if let last, PlaybackMemory.position(last.id) > 5 { return (last, true) }
        let day = Int(Date().timeIntervalSince1970 / 86400)
        let pool = list.count > 1 ? list.filter { $0.id != last?.id } : list
        return (pool[day % pool.count], false)
    }
}
