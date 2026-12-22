import SwiftUI

/// "Săptămâna mea", as on the web: one column per day, three side by side starting with today.
/// Swipe sideways for other days; each column scrolls on its own. The month in the title jumps to
/// another day, the cart menu shops for the next 7 days, "Azi" brings today back, and the round ✦
/// proposes the week's dinners.
struct WeekView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [RecipeRoute] = []
    /// The first day on screen (its `RecipeText.dayKey`).
    @State private var visible: String? = RecipeText.dayKey(Date())
    @State private var adding: DayPick?
    @State private var picksDate = false
    @State private var jumpDate = Date()
    @State private var planning = LaunchOptions.screen?.hasPrefix("plan-week") == true
    @State private var days = WeekView.strip()

    /// The days you can swipe through: eight weeks back, half a year ahead, as on the web.
    static func strip(from now: Date = Date()) -> [Date] {
        let today = Calendar.current.startOfDay(for: now)
        return (-56..<182).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    private var todayKey: String { RecipeText.dayKey(Date()) }
    private var shownDay: Date { days.first { RecipeText.dayKey($0) == visible } ?? Date() }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 14) {
                header
                columns
            }
            .overlay(alignment: .bottom) { todayPill }
            .overlay(alignment: .bottomTrailing) { planButton }
            .ktKitchenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .recipeDestinations()
            .sheet(item: $adding) { pick in
                PickRecipeSheet(day: pick.day)
                    .environment(store)
                    .environment(kitchen)
            }
            .sheet(isPresented: $picksDate) { datePicker }
            .fullScreenCover(isPresented: $planning) {
                PlanWeekView(startStep: LaunchOptions.screen == "plan-week-result" ? 1 : 0)
            }
        }
        .onAppear {
            if LaunchOptions.screen == "week-add", adding == nil,
               let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) {
                adding = DayPick(day: tomorrow)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text("SĂPTĂMÂNA MEA").font(.ktLabel).tracking(1.4).foregroundStyle(Theme.accent)
                    .accessibilityLabel("Săptămâna mea")
                    .accessibilityAddTraits(.isHeader)
                monthButton
            }
            Spacer(minLength: 0)
            shopMenu
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private var monthButton: some View {
        Button { jumpDate = shownDay; picksDate = true } label: {
            HStack(spacing: 8) {
                Text(Self.monthTitle(shownDay))
                    .font(.ktTitle).foregroundStyle(Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.accent)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Alege o zi din calendar")
    }

    private var shopMenu: some View {
        Menu {
            Button { addWeekToList() } label: { Label("Pune în listă ce gătești în 7 zile", systemImage: "cart.badge.plus") }
            Button { kitchen.tab = .list } label: { Label("Vezi lista de cumpărături", systemImage: "list.bullet") }
            Button { planning = true } label: { Label("Propune cinele săptămânii", systemImage: "sparkles") }
        } label: {
            Image(systemName: "cart")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.surface).shadow(color: .black.opacity(0.1), radius: 4, y: 2))
        }
        .accessibilityLabel("Cumpărături")
    }

    /// "Decembrie 2026".
    static func monthTitle(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "LLLL yyyy"
        let s = f.string(from: day)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    // MARK: Columns

    /// Three days on screen; fewer when the text is very large.
    private var perScreen: CGFloat { typeSize.isAccessibilitySize ? 1.6 : 3 }

    private var columns: some View {
        GeometryReader { geo in
            let width = (geo.size.width / perScreen).rounded(.down)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        DayColumn(day: day, open: { path.append(.recipe($0)) }, add: { adding = DayPick(day: day) })
                            .frame(width: width, height: geo.size.height)
                            .id(RecipeText.dayKey(day))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $visible, anchor: .leading)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
        // The columns run on under the tab bar.
        .ignoresSafeArea(.container, edges: .bottom)
    }

    /// Away from today, a pill brings it back, like "Today" in Calendar.
    @ViewBuilder private var todayPill: some View {
        if let visible, visible != todayKey {
            Button {
                withAnimation(.snappy) { self.visible = todayKey }
            } label: {
                Label("Azi", systemImage: visible > todayKey ? "chevron.left" : "chevron.right")
                    .font(.kt(.subheadline, .bold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.surface).shadow(color: .black.opacity(0.18), radius: 10, y: 4))
            }
            .buttonStyle(.plain)
            .padding(.bottom, 20)
            .transition(.scale.combined(with: .opacity))
        }
    }

    private var planButton: some View {
        Button { planning = true } label: {
            Image(systemName: "sparkles")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Theme.accent).shadow(color: .black.opacity(0.25), radius: 8, y: 4))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 18)
        .padding(.bottom, 14)
        .accessibilityLabel("Propune cinele săptămânii")
    }

    private var datePicker: some View {
        NavigationStack {
            DatePicker("Ziua", selection: $jumpDate, in: (days.first ?? Date())...(days.last ?? Date()), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(Theme.accent)
                .padding(.horizontal)
                .navigationTitle("Sari la o zi")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Azi") { jump(to: Date()) } }
                    ToolbarItem(placement: .confirmationAction) { Button("Gata") { jump(to: jumpDate) } }
                }
        }
        .presentationDetents([.medium, .large])
        .environment(\.locale, Locale(identifier: "ro_RO"))
    }

    private func jump(to day: Date) {
        picksDate = false
        withAnimation(.snappy) { visible = RecipeText.dayKey(day) }
    }

    private func addWeekToList() {
        guard store.hasPlanToShop() else {
            kitchen.say("Nicio rețetă în următoarele 7 zile")
            return
        }
        Task {
            if let added = await store.addPlanToShopping() {
                Haptics.success()
                kitchen.say(KitchenModel.addedToList(added))
            } else {
                Haptics.warning()
                kitchen.say("Nu am putut pune în listă. Verifică internetul.")
            }
        }
    }
}

struct DayPick: Identifiable, Hashable {
    let day: Date
    var id: String { RecipeText.dayKey(day) }
}

/// One day: its name and round date on top, then its dishes as photo cards and a dashed "+".
private struct DayColumn: View {
    let day: Date
    let open: (String) -> Void
    let add: () -> Void
    @Environment(RecipeStore.self) private var store

    private var today: Bool { Calendar.current.isDateInToday(day) }
    private var past: Bool { day < Calendar.current.startOfDay(for: Date()) }

    var body: some View {
        VStack(spacing: 10) {
            dayHead
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(store.entries(on: day)) { entry in
                        if let r = store.recipe(entry.recipeId) {
                            PlannedCard(entry: entry, recipe: r, open: { open(r.id) })
                                .opacity(past ? 0.6 : 1)
                        }
                    }
                    addButton
                }
                // Room for the tab bar and the round ✦ over it.
                .padding(.bottom, 180)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 7)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.ink.opacity(0.1)).frame(width: 1).accessibilityHidden(true)
        }
    }

    private var dayHead: some View {
        VStack(spacing: 3) {
            Text(today ? "Azi · \(RecipeText.dayName(day))" : RecipeText.dayName(day))
                .font(.kt(.footnote, today ? .bold : .semibold))
                .foregroundStyle(today ? Theme.accent : Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(String(Calendar.current.component(.day, from: day)))
                .font(.ktTitle2)
                .foregroundStyle(today ? Theme.onAccent : Theme.text)
                .frame(minWidth: 44, minHeight: 44)
                .background(Circle().fill(today ? Theme.accent : .clear))
        }
        .opacity(past ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var addButton: some View {
        Button(action: add) {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(WeekText.addLabel(day, today: today))
    }
}

enum WeekText {
    static func addLabel(_ day: Date, today: Bool) -> String {
        "Adaugă o rețetă " + (today ? "azi" : RecipeText.dayName(day).lowercased())
    }

    /// "Resturi: Ciorbă de perișoare".
    static func cardTitle(_ title: String, leftovers: Bool) -> String {
        leftovers ? "Resturi: " + title : title
    }
}

/// A planned dish: square photo and title; tap opens it, ⋮ or a long press for the rest.
private struct PlannedCard: View {
    let entry: PlanEntry
    let recipe: Recipe
    let open: () -> Void
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: open) { photo }
                .buttonStyle(.plain)
                .accessibilityLabel(WeekText.cardTitle(recipe.title, leftovers: entry.leftovers))
            HStack(alignment: .top, spacing: 0) {
                titles
                Menu { menu } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 26, height: 44, alignment: .top)
                        .padding(.top, 8)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Opțiuni pentru \(recipe.title)")
            }
        }
        .contextMenu { menu }
    }

    private var photo: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { RecipePhoto(recipe: recipe, cornerRadius: 16) }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(WeekText.cardTitle(recipe.title, leftovers: entry.leftovers))
                .font(.ktSerif(.subheadline))
                .foregroundStyle(Theme.text)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            if let n = entry.servings, n != recipe.servings {
                Text(RecipeText.portions(n)).font(.ktCaption).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 2)
        // The photo above is the button; VoiceOver reads the title there.
        .accessibilityHidden(entry.servings == nil)
        .onTapGesture(perform: open)
    }

    @ViewBuilder private var menu: some View {
        Button(action: open) { Label("Deschide rețeta", systemImage: "book") }
        Button { kitchen.cook(recipe, servings: store.servings(of: entry)) } label: { Label("Gătește pas cu pas", systemImage: "play.fill") }
        Menu {
            ForEach([1, 2, 3, 4, 5, 6, 8, 10, 12], id: \.self) { n in
                Button { Task { await store.setServings(entry.id, n) } } label: {
                    if store.servings(of: entry) == n { Label("\(n) porții", systemImage: "checkmark") } else { Text(n == 1 ? "1 porție" : "\(n) porții") }
                }
            }
        } label: { Label("Porții: \(store.servings(of: entry).map(String.init) ?? "–")", systemImage: "person.2") }
        Menu {
            // Not the day it is already on.
            ForEach(PlanDays.days().filter { RecipeText.dayKey($0) != entry.day }, id: \.self) { day in
                Button(PlanDays.label(day)) {
                    Task {
                        if await store.movePlan(entry.id, to: day) { kitchen.say("Mutată: \(PlanDays.label(day).lowercased())") }
                    }
                }
            }
        } label: { Label("Mută în altă zi", systemImage: "arrow.left.arrow.right") }
        Button {
            kitchen.putOnList(recipe, servings: store.servings(of: entry), store: store)
        } label: { Label("Pune în listă", systemImage: "cart.badge.plus") }
        Button(role: .destructive) { Task { await store.removePlan(entry.id) } } label: {
            Label("Scoate din ziua asta", systemImage: "trash")
        }
    }
}

/// "+" on a day: search the recipes, quick filters, and a + per recipe; the sheet stays open so
/// you can put several on the same day.
struct PickRecipeSheet: View {
    let day: Date
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var added: Set<String> = []

    enum Filter: String, CaseIterable { case all = "Toate", favorites = "Favorite", quick = "Rapide", leftovers = "Resturi" }

    private var previousDay: Date { Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day }

    private var list: [Recipe] {
        let found = store.search(query, category: nil)
        switch filter {
        case .all: return found
        case .favorites: return found.filter { store.isFavorite($0.id) }
        case .quick: return found.filter { ($0.minutes ?? 999) <= 30 }
        case .leftovers:
            let yesterday = Set(store.entries(on: previousDay).map(\.recipeId))
            return found.filter { yesterday.contains($0.id) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(list) { r in row(r) }
                } header: {
                    chips.textCase(nil).padding(.bottom, 4)
                }
                if list.isEmpty {
                    Text(filter == .leftovers ? "Nimic planificat în ziua dinainte." : "Nicio rețetă nu se potrivește.")
                        .font(.ktCallout).foregroundStyle(Theme.muted)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { PaperBackground() }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Caută o rețetă")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Gata") { dismiss() }.foregroundStyle(Theme.accent) } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var title: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "EEEE, d MMMM"
        let s = f.string(from: day)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases, id: \.self) { f in
                    Button {
                        Haptics.select()
                        filter = f
                    } label: {
                        Text(f.rawValue)
                            .font(.kt(.subheadline, .semibold))
                            .foregroundStyle(filter == f ? Theme.background : Theme.text)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(Capsule().fill(filter == f ? Theme.text : Theme.surface2))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func row(_ r: Recipe) -> some View {
        HStack(spacing: 12) {
            RecipePhoto(recipe: r, cornerRadius: 8).frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.title).font(.kt(.callout, .semibold)).foregroundStyle(Theme.text).lineLimit(2)
                Text(hint(r)).font(.ktFootnote).foregroundStyle(Theme.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { plan(r) } label: {
                Image(systemName: added.contains(r.id) ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 26))
                    .foregroundStyle(Theme.accent)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(added.contains(r.id) ? "Pusă în ziua asta" : "Pune \(r.title) în ziua asta")
        }
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(Theme.border)
    }

    /// "35 min · gătită acum 2 săpt. · deja joi"
    private func hint(_ r: Recipe) -> String {
        var parts: [String] = []
        if let m = r.minutes { parts.append(RecipeText.formatMinutes(m)) }
        if let last = store.lastCooked(r.id) { parts.append("gătită \(RecipeText.since(last))") }
        let week = RecipeText.weekDays(of: day)
        if let planned = week.first(where: { d in store.entries(on: d).contains { $0.recipeId == r.id } }) {
            parts.append(Calendar.current.isDate(planned, inSameDayAs: day) ? "deja în ziua asta" : "deja \(RecipeText.dayName(planned).lowercased())")
        }
        return parts.joined(separator: " · ")
    }

    private func plan(_ r: Recipe) {
        guard !added.contains(r.id) else { return }
        Task {
            if await store.planRecipe(r, on: day, leftovers: filter == .leftovers) {
                Haptics.success()
                added.insert(r.id)
            } else {
                kitchen.say("Nu am putut pune în plan. Verifică internetul.")
            }
        }
    }
}
