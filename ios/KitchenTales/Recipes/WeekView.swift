import SwiftUI

/// Săptămâna ("Revista"): a large title with the week's dates under it, a strip of seven days
/// (swipe it for another week, tap a day to jump to it), then every day with its dishes and
/// "Adaugă o rețetă", and one button that puts the days on screen on the shopping list. The ✦ in
/// the bar proposes the week's dinners.
struct WeekView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var path: [RecipeRoute] = []
    @State private var week = 0
    @State private var adding: DayPick?
    @State private var planning = LaunchOptions.screen?.hasPrefix("plan-week") == true

    /// A week back to eight weeks ahead.
    private static let weeks = Array(-1...8)

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(Self.range(days(week)).uppercased(with: Locale(identifier: "ro")))
                            .font(.ktLabel).tracking(0.8)
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 20)
                            .padding(.top, -10)
                        strip { day in withAnimation(.snappy) { proxy.scrollTo(RecipeText.dayKey(day), anchor: .top) } }
                        VStack(alignment: .leading, spacing: 26) {
                            ForEach(days(week), id: \.self) { day in
                                DaySection(day: day, add: { adding = DayPick(day: day) })
                                    .id(RecipeText.dayKey(day))
                            }
                            let ahead = Self.ahead(days(week))
                            if !ahead.isEmpty {
                                Button { addToList(ahead) } label: {
                                    Label(Self.listTitle(ahead), systemImage: "cart.badge.plus")
                                }
                                .buttonStyle(.ktSecondaryWide)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 24)
                }
            }
            .ktKitchenBackground()
            .navigationTitle("Săptămâna")
            .toolbar {
                if week != 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Săptămâna asta") { withAnimation(.snappy) { week = 0 } }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { planning = true } label: { Image(systemName: "sparkles") }
                        .accessibilityLabel("Propune cinele săptămânii")
                }
            }
            .recipeDestinations()
            .sheet(item: $adding) { pick in
                PickRecipeSheet(day: pick.day)
                    .environment(store)
                    .environment(kitchen)
            }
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

    private func days(_ offset: Int) -> [Date] {
        let base = Calendar.current.date(byAdding: .day, value: offset * 7, to: Date()) ?? Date()
        return RecipeText.weekDays(of: base)
    }

    // MARK: Strip

    private func strip(jump: @escaping (Date) -> Void) -> some View {
        TabView(selection: $week) {
            ForEach(Self.weeks, id: \.self) { offset in
                HStack(spacing: 0) {
                    ForEach(Array(days(offset).enumerated()), id: \.offset) { i, day in
                        Button { Haptics.select(); jump(day) } label: { stripDay(day, letter: Self.letters[i]) }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 12)
                .tag(offset)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: 70)
        .sensoryFeedback(.selection, trigger: week)
    }

    private static let letters = ["L", "M", "M", "J", "V", "S", "D"]

    private func stripDay(_ day: Date, letter: String) -> some View {
        let today = Calendar.current.isDateInToday(day)
        let planned = !store.entries(on: day).isEmpty
        return VStack(spacing: 6) {
            Text(letter).font(.system(.caption, weight: .semibold)).foregroundStyle(Theme.muted)
            Text("\(Calendar.current.component(.day, from: day))")
                .font(.system(.body, weight: today ? .bold : .medium))
                .foregroundStyle(today ? Theme.onAccent : Theme.text)
                .frame(width: 38, height: 38)
                .background(Circle().fill(today ? Theme.accent : .clear))
            Circle().fill(planned && !today ? Theme.accent : .clear).frame(width: 4, height: 4)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.stripLabel(day, planned: planned))
    }

    /// "Marți 1, planificată".
    static func stripLabel(_ day: Date, planned: Bool) -> String {
        let name = RecipeText.dayName(day) + " " + String(Calendar.current.component(.day, from: day))
        return planned ? name + ", planificată" : name
    }

    /// "30 noiembrie – 6 decembrie".
    static func range(_ days: [Date]) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "d MMMM"
        return "\(f.string(from: first)) – \(f.string(from: last))"
    }

    /// The days of a week from today on (the past ones need no shopping).
    static func ahead(_ days: [Date], from now: Date = Date()) -> [Date] {
        let today = Calendar.current.startOfDay(for: now)
        return days.filter { $0 >= today }
    }

    /// "Pune 22–28 dec în listă", "Pune 29 dec – 4 ian în listă".
    static func listTitle(_ days: [Date]) -> String {
        guard let first = days.first, let last = days.last else { return "Pune în listă" }
        let cal = Calendar.current
        let end = DaySection.date(last)
        if cal.isDate(first, inSameDayAs: last) { return "Pune \(end) în listă" }
        if cal.component(.month, from: first) == cal.component(.month, from: last) {
            return "Pune \(cal.component(.day, from: first))–\(end) în listă"
        }
        return "Pune \(DaySection.date(first)) – \(end) în listă"
    }

    private func addToList(_ days: [Date]) {
        guard store.hasPlanToShop(on: days) else {
            kitchen.say("Nu ai nimic planificat în zilele astea")
            return
        }
        Task {
            if let added = await store.addPlanToShopping(on: days) {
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

/// One day: "Marți, azi" in serif over an ink line, then its dishes as rows and "Adaugă o rețetă".
private struct DaySection: View {
    let day: Date
    let add: () -> Void
    @Environment(RecipeStore.self) private var store

    var body: some View {
        let today = Calendar.current.isDateInToday(day)
        let past = day < Calendar.current.startOfDay(for: Date())
        let entries = store.entries(on: day)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.title(day, today: today))
                    .font(.ktTitle2)
                    .foregroundStyle(past ? Theme.muted : today ? Theme.accent : Theme.text)
                Spacer()
                Text(Self.date(day)).font(.ktFootnote).foregroundStyle(Theme.muted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 8)
            Rectangle().fill(past ? Theme.border : Theme.text).frame(height: 1).accessibilityHidden(true)
            ForEach(entries) { entry in
                if let r = store.recipe(entry.recipeId) {
                    PlannedRow(entry: entry, recipe: r)
                    PageRule()
                }
            }
            if past {
                if entries.isEmpty {
                    Text("Nimic gătit").font(.ktCallout).foregroundStyle(Theme.muted).padding(.vertical, 12)
                }
            } else {
                addButton(today: today)
            }
        }
    }

    private func addButton(today: Bool) -> some View {
        Button(action: add) {
            Label("Adaugă o rețetă", systemImage: "plus")
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.addLabel(day, today: today))
    }

    static func addLabel(_ day: Date, today: Bool) -> String {
        "Adaugă o rețetă " + (today ? "azi" : RecipeText.dayName(day).lowercased())
    }

    /// "Marți, azi" or "Miercuri".
    static func title(_ day: Date, today: Bool) -> String {
        today ? RecipeText.dayName(day) + ", azi" : RecipeText.dayName(day)
    }

    static func date(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "d MMM"
        return f.string(from: d).replacingOccurrences(of: ".", with: "")
    }
}

/// A planned dish: photo, title and servings; tap opens it, ⋯ or a long press for the rest.
private struct PlannedRow: View {
    let entry: PlanEntry
    let recipe: Recipe
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: RecipeRoute.recipe(recipe.id)) {
                HStack(spacing: 12) {
                    RecipePhoto(recipe: recipe, cornerRadius: 8).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(recipe.title).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                            .multilineTextAlignment(.leading)
                        if !detail.isEmpty {
                            Text(detail).font(.ktFootnote)
                                .foregroundStyle(entry.leftovers ? Theme.accent : Theme.muted)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu { menu } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Opțiuni pentru \(recipe.title)")
        }
        .padding(.vertical, 10)
        .contextMenu { menu }
    }

    private var detail: String {
        if entry.leftovers { return "Resturi · nu trebuie gătit" }
        var parts: [String] = []
        if let m = recipe.minutes { parts.append(RecipeText.formatMinutes(m)) }
        if let s = store.servings(of: entry) { parts.append(RecipeText.portions(s)) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var menu: some View {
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
            .background(Theme.background)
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
                            .font(.system(.subheadline, weight: .semibold))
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
                Text(r.title).font(.system(.callout, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(2)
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
