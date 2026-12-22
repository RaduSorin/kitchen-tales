import Accessibility
import Combine
import SwiftUI
import UIKit

struct WeekView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var anchor: Date?
    @State private var today = Date()
    @State private var adding: DayPick?
    @State private var picksDate = false
    @State private var jumpDate = Date()
    @State private var writing = false
    @State private var planning = LaunchOptions.screen?.hasPrefix("plan-week") == true

    private var week: [Date] { RecipeText.weekDays(of: anchor ?? today) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                FamilyLoadNotice(state: store.planState, subject: "planul de mese") { await store.refresh() }
                    .disabled(writing)
                if store.planState.canDisplay {
                    weekContent
                }
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .padding(.bottom, FamilyLayout.section)
        }
        .background { FamilyPaper(palette: .kitchen).ignoresSafeArea() }
        .refreshable { if !writing { await store.refresh() } }
        .navigationTitle("Săptămâna mea")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { kitchen.homePath.append(RecipeRoute.list) } label: { Label("Cumpărături", systemImage: "basket") }
            }
        }
        .sheet(item: $adding) { pick in PickRecipeSheet(day: pick.day) }
        .sheet(isPresented: $picksDate) { datePicker }
        .fullScreenCover(isPresented: $planning) {
            PlanWeekView(startStep: LaunchOptions.screen == "plan-week-result" ? 2 : 0)
        }
        .onAppear {
            today = Date()
            if LaunchOptions.screen == "week-add", adding == nil,
               let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) {
                adding = DayPick(day: tomorrow)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = Date()
        }
    }

    private var weekContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(week, id: \.self) { date in
                PlanDayRow(day: date, today: Calendar.current.isDate(date, inSameDayAs: today)) {
                    adding = DayPick(day: date)
                }
                Divider()
            }
            PlanShoppingButton(adding: $writing)
                .padding(.top, 16)
            Button { planning = true } label: {
                Label("Propune cinele săptămânii", systemImage: "sparkles")
                    .font(.headline).foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 8)
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                arrow(-1)
                Button {
                    jumpDate = anchor ?? today
                    picksDate = true
                } label: {
                    Text(WeekText.range(week, relativeTo: today))
                        .font(.ktTitle2).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Alege o zi din calendar")
                arrow(1)
            }
            if !week.contains(where: { Calendar.current.isDate($0, inSameDayAs: today) }) {
                Button("Înapoi la azi") { anchor = nil }
                    .font(.headline).frame(minHeight: 44)
            }
        }
        .padding(.vertical, 4)
    }

    private func arrow(_ delta: Int) -> some View {
        let next = Calendar.current.date(byAdding: .day, value: 7 * delta, to: anchor ?? today)
        let bounds = Self.bounds(from: today)
        let dates = RecipeText.weekDays(of: next ?? today)
        return Button {
            if let next { anchor = min(max(next, bounds.lowerBound), bounds.upperBound) }
        } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .disabled(!dates.contains(where: { bounds.contains($0) }))
        .accessibilityLabel(delta < 0 ? "Săptămâna anterioară" : "Săptămâna următoare")
    }

    static func bounds(from now: Date) -> ClosedRange<Date> {
        let cal = Calendar.current
        let first = cal.startOfDay(for: now)
        return (cal.date(byAdding: .day, value: -56, to: first) ?? first)...(cal.date(byAdding: .day, value: 181, to: first) ?? first)
    }

    private var datePicker: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Ziua", selection: $jumpDate, in: Self.bounds(from: today), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding(.horizontal)
            }
            .background { FamilyPaper(palette: .kitchen).ignoresSafeArea() }
            .navigationTitle("Sari la o zi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Azi") { anchor = nil; picksDate = false } }
                ToolbarItem(placement: .confirmationAction) { Button("Gata") { anchor = jumpDate; picksDate = false } }
            }
        }
        .presentationDetents([.medium, .large])
        .environment(\.locale, Locale(identifier: "ro_RO"))
    }

    private struct DayPick: Identifiable {
        let day: Date
        var id: String { RecipeText.dayKey(day) }
    }
}

/// Shopping always starts today, independently of the week on screen.
struct PlanShoppingButton: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var start = Date()
    @Binding var adding: Bool
    var inMenu = false

    var body: some View {
        let range = WeekText.range(RecipeText.shoppingDays(from: start), relativeTo: start)
        Group {
            if inMenu {
                Button { add() } label: { Label("Pune în listă · \(range)", systemImage: "calendar.badge.plus") }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Button(action: add) {
                        Label(adding ? "Se adaugă…" : "Pune în listă · \(range)", systemImage: "basket")
                    }
                    .buttonStyle(EditorBigButtonStyle())
                    .disabled(adding)
                    Text("Următoarele 7 zile, fără mesele din resturi.")
                        .font(.ktFootnote).foregroundStyle(Theme.muted)
                }
            }
        }
        .onAppear { start = Date() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            start = Date()
        }
    }

    private func add() {
        let date = start
        guard !adding else { return }
        guard store.hasPlanToShop(from: date) else {
            kitchen.say("Nu sunt ingrediente de cumpărat pentru următoarele 7 zile")
            return
        }
        adding = true
        Task {
            defer { adding = false }
            if let count = await store.addPlanToShopping(from: date) {
                Haptics.success()
                kitchen.say(count == 0 ? "Ingredientele sunt deja în listă" : "Am pus \(count) ingrediente în listă")
            } else {
                kitchen.say("Nu am putut pune în listă. Verifică internetul.")
            }
        }
    }
}

private struct PlanDayRow: View {
    let day: Date
    let today: Bool
    let add: () -> Void
    @Environment(RecipeStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let entries = store.entries(on: day).filter { store.recipe($0.recipeId) != nil }
        FamilyLayout.row(size) {
            dayLabel
            VStack(alignment: .leading, spacing: 4) {
                ForEach(entries) { entry in
                    if let recipe = store.recipe(entry.recipeId) {
                        PlannedCard(entry: entry, recipe: recipe, add: add)
                    }
                }
                if entries.isEmpty {
                    Button(action: add) {
                        Label("Adaugă o rețetă", systemImage: "plus")
                            .font(.subheadline.bold()).foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(WeekText.addLabel(day, today: today))
                }
            }
        }
        .padding(.vertical, 7)
        .padding(.leading, 4)
        .background(today ? Theme.accentSoft : .clear, in: RoundedRectangle(cornerRadius: 16))
    }

    private var dayLabel: some View {
        let name = today ? "Azi" : RecipeText.dayName(day)
        let number = Calendar.current.component(.day, from: day)
        return Group {
            if size.isAccessibilitySize {
                Text("\(name), \(WeekText.date(day))").font(.headline)
            } else {
                VStack(spacing: 2) {
                    Text(String(name.prefix(3))).font(.ktFootnote).foregroundStyle(Theme.muted)
                    Text("\(number)").font(.headline)
                }
                .frame(minWidth: 38)
            }
        }
        .foregroundStyle(Theme.text)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(WeekText.date(day))")
        .accessibilityAddTraits(.isHeader)
    }
}

enum WeekText {
    static func range(_ days: [Date], relativeTo today: Date) -> String {
        guard let start = days.first, let end = days.last else { return "" }
        let cal = Calendar.current
        let month = cal.isDate(start, equalTo: end, toGranularity: .month)
        let year = cal.isDate(start, equalTo: end, toGranularity: .year)
        let thisYear = cal.isDate(end, equalTo: today, toGranularity: .year)
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = month ? "d" : year ? "d MMM" : "d MMM yyyy"
        let first = f.string(from: start)
        f.dateFormat = (month ? "d MMMM" : "d MMM") + (!year || !thisYear ? " yyyy" : "")
        return (first + (month ? "–" : " – ") + f.string(from: end)).replacingOccurrences(of: ".", with: "")
    }

    static func addLabel(_ day: Date, today: Bool) -> String {
        "Adaugă o rețetă " + (today ? "azi" : RecipeText.dayName(day).lowercased())
    }

    /// "35 min · 4 porții".
    static func cardMeta(minutes: Int?, servings: Int?) -> String {
        [minutes.map(RecipeText.formatMinutes), servings.map { $0 == 1 ? "1 porție" : "\($0) porții" }].compactMap { $0 }.joined(separator: " · ")
    }

    /// "22 dec".
    static func date(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "d MMM"
        return f.string(from: day).replacingOccurrences(of: ".", with: "")
    }

    /// "Resturi: Ciorbă de perișoare".
    static func cardTitle(_ title: String, leftovers: Bool) -> String {
        leftovers ? "Resturi: " + title : title
    }
}

private struct PlanRecipeLabel: View {
    let recipe: Recipe
    let title: String
    let hint: String
    var edge: CGFloat = 48
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(spacing: 12) {
            if !size.isAccessibilitySize {
                RecipePhoto(recipe: recipe, cornerRadius: 12)
                    .frame(width: edge, height: edge)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                if !hint.isEmpty { Text(hint).font(.ktFootnote).foregroundStyle(Theme.muted) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

private struct PlannedCard: View {
    let entry: PlanEntry
    let recipe: Recipe
    let add: () -> Void
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    private func open() { kitchen.homePath.append(RecipeRoute.recipe(recipe.id)) }

    var body: some View {
        HStack(spacing: 2) {
            Button(action: open) {
                PlanRecipeLabel(recipe: recipe, title: WeekText.cardTitle(recipe.title, leftovers: entry.leftovers),
                                hint: WeekText.cardMeta(minutes: recipe.minutes, servings: store.servings(of: entry)))
            }
            .buttonStyle(PressableStyle())
            .contextMenu { menu }
            Menu { menu } label: {
                Image(systemName: "ellipsis").foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Opțiuni pentru \(recipe.title)")
        }
    }

    private func failed() { kitchen.say("Nu am putut salva schimbarea. Încearcă din nou.") }

    @ViewBuilder private var menu: some View {
        Button(action: add) { Label("Adaugă o rețetă", systemImage: "plus") }
        Button(action: open) { Label("Deschide rețeta", systemImage: "book") }
        Button { kitchen.cook(recipe, servings: store.servings(of: entry)) } label: { Label("Gătește pas cu pas", systemImage: "play.fill") }
        Menu {
            ForEach([1, 2, 3, 4, 5, 6, 8, 10, 12], id: \.self) { n in
                Button { Task { if !(await store.setServings(entry.id, n)) { failed() } } } label: {
                    let count = n == 1 ? "1 porție" : "\(n) porții"
                    if store.servings(of: entry) == n { Label(count, systemImage: "checkmark") } else { Text(count) }
                }
            }
        } label: { Label("Porții: \(store.servings(of: entry).map(String.init) ?? "–")", systemImage: "person.2") }
        Menu {
            // Not the day it is already on.
            ForEach(PlanDayMenu<EmptyView>.days().filter { RecipeText.dayKey($0) != entry.day }, id: \.self) { day in
                Button(PlanDayMenu<EmptyView>.label(day)) {
                    Task {
                        if await store.movePlan(entry.id, to: day) { kitchen.say("Mutată: \(PlanDayMenu<EmptyView>.label(day).lowercased())") } else { failed() }
                    }
                }
            }
        } label: { Label("Mută în altă zi", systemImage: "arrow.left.arrow.right") }
        Button {
            Task {
                if let added = await store.addToShopping(recipe, servings: store.servings(of: entry)) {
                    kitchen.say(added == 0 ? "Sunt deja în listă" : "Am pus \(added) ingrediente în listă")
                } else { failed() }
            }
        } label: { Label("Pune în listă", systemImage: "cart.badge.plus") }
        Button(role: .destructive) { Task { if !(await store.removePlan(entry.id)) { failed() } } } label: {
            Label("Scoate din ziua asta", systemImage: "trash")
        }
    }
}

/// "+" on a day: search the recipes, quick filters, and a + per recipe; the sheet stays open so
/// you can put several on the same day.
struct PickRecipeSheet: View {
    let day: Date
    @Environment(RecipeStore.self) private var store
    @State private var failed: String?
    @State private var pending: String?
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
        case .quick: return found.filter { RecipeListView.isQuick($0.minutes) }
        case .leftovers:
            let yesterday = Set(store.entries(on: previousDay).map(\.recipeId))
            return found.filter { yesterday.contains($0.id) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    search
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Filter.allCases, id: \.self) { f in
                                FamilyFilter(title: f.rawValue, selected: filter == f) { filter = f }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    Text("Alege pentru \(RecipeText.dayName(day).lowercased())")
                        .font(.ktTitle2).foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 6)
                    Text(filter == .leftovers
                         ? "Mesele din ziua precedentă nu adaugă ingrediente la cumpărături."
                         : "Poți adăuga mai multe rețete în aceeași zi.")
                        .font(.ktFootnote).foregroundStyle(Theme.muted)
                    results
                }
                .padding(.horizontal, FamilyLayout.gutter)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { FamilyPaper(palette: .kitchen).ignoresSafeArea() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { dismiss() } label: { Label(doneLabel, systemImage: "checkmark") }
                    .buttonStyle(EditorBigButtonStyle())
                    .disabled(pending != nil)
                    .padding(.horizontal, FamilyLayout.gutter)
                    .padding(.vertical, 8)
                    .background(Theme.background)
            }
        }
        .interactiveDismissDisabled(pending != nil)
        .presentationDragIndicator(.visible)
    }

    private var doneLabel: String {
        switch added.count {
        case 0: "Gata"
        case 1: "Gata · 1 rețetă"
        default: "Gata · \(added.count) rețete"
        }
    }

    private var search: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted).accessibilityHidden(true)
            TextField("Rețetă sau ingredient", text: $query).submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Șterge căutarea")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var results: some View {
        let recipes = list
        if recipes.isEmpty {
            Text(filter == .leftovers && query.isEmpty ? "Nimic planificat în ziua dinainte." : "Nicio rețetă nu se potrivește.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
        } else {
            LazyVStack(spacing: 8) {
                ForEach(recipes) { r in
                    row(r)
                    Divider()
                }
            }
        }
    }

    private func row(_ r: Recipe) -> some View {
        let picked = added.contains(r.id)
        let meta = hint(r)
        return VStack(alignment: .leading) {
            Button { plan(r) } label: {
                HStack(spacing: 8) {
                    PlanRecipeLabel(recipe: r, title: r.title, hint: meta, edge: 54)
                    if pending == r.id {
                        ProgressView().frame(width: 44, height: 44)
                    } else {
                        Image(systemName: picked ? "checkmark" : "plus")
                            .foregroundStyle(picked ? Theme.onAccent : Theme.accent)
                            .frame(width: 44, height: 44)
                            .background(picked ? Theme.accent : Theme.surface2, in: Circle())
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(picked ? "Pusă în ziua asta, \(r.title)" : "Pune \(r.title) în ziua asta")
            .accessibilityValue(meta)
            .accessibilityAddTraits(picked ? .isSelected : [])
            .disabled(picked || pending != nil)
            if failed == r.id {
                Text("Nu s-a salvat. Atinge din nou rețeta pentru a reîncerca.")
                    .font(.ktCallout).foregroundStyle(Theme.danger)
            }
        }
    }

    private var title: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "EEEE, d MMMM"
        let s = f.string(from: day)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    private func hint(_ r: Recipe) -> String {
        var parts = [WeekText.cardMeta(minutes: r.minutes, servings: r.servings)].filter { !$0.isEmpty }
        if let last = store.lastCooked(r.id) { parts.append("gătită \(RecipeText.since(last))") }
        let week = RecipeText.weekDays(of: day)
        if let planned = week.first(where: { d in store.entries(on: d).contains { $0.recipeId == r.id } }) {
            parts.append(Calendar.current.isDate(planned, inSameDayAs: day) ? "deja în ziua asta" : "deja \(RecipeText.dayName(planned).lowercased())")
        }
        return parts.joined(separator: " · ")
    }

    private func plan(_ r: Recipe) {
        guard pending == nil, !added.contains(r.id) else { return }
        let leftovers = filter == .leftovers
        pending = r.id
        failed = nil
        Task {
            defer { pending = nil }
            if await store.planRecipe(r, on: day, leftovers: leftovers) {
                Haptics.success()
                added.insert(r.id)
            } else {
                failed = r.id
                AccessibilityNotification.Announcement("Nu am putut adăuga \(r.title) în plan. Încearcă din nou.").post()
            }
        }
    }
}
