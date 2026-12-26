import Accessibility
import Combine
import SwiftUI
import UIKit

/// "Săptămâna mea": one column per day, three side by side starting with today. Swipe sideways for
/// other days; each column scrolls on its own. The month under the title jumps to another day,
/// "Azi" brings today back.
struct WeekView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dynamicTypeSize) private var size
    @State private var today = Date()
    @State private var days = WeekView.strip(from: Date())
    /// The first day on screen (its `RecipeText.dayKey`).
    @State private var visible: String? = RecipeText.dayKey(Date())
    @State private var adding: DayPick?
    @State private var picksDate = false
    @State private var jumpDate = Date()
    @State private var writing = false
    @State private var planning = LaunchOptions.screen?.hasPrefix("plan-week") == true

    /// The planned dish under the finger, and the day it would land on.
    @State private var carried: String?
    @State private var landing: String?
    @State private var carriedX: CGFloat = 0
    @State private var edgeSide = 0
    @State private var turning: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var todayKey: String { RecipeText.dayKey(today) }
    private var shownDay: Date { days.first { RecipeText.dayKey($0) == visible } ?? today }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            FamilyLoadNotice(state: store.planState, subject: "planul de mese") { await store.refresh() }
                .disabled(writing)
                .padding(.horizontal, FamilyLayout.gutter)
            if store.planState.canDisplay { columns } else { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) { todayPill }
        .paperGround()
        .navigationTitle("Săptămâna mea")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { bar }
        .sheet(item: $adding) { pick in PickRecipeSheet(day: pick.day) }
        .sheet(isPresented: $picksDate) { datePicker }
        .fullScreenCover(isPresented: $planning) {
            PlanWeekView(startStep: LaunchOptions.screen == "plan-week-result" ? 2 : 0)
        }
        .onAppear {
            newDay()
            if LaunchOptions.screen == "week-add", adding == nil,
               let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) {
                adding = DayPick(day: tomorrow)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            newDay()
        }
    }

    /// After midnight the strip moves on; someone looking at "Azi" stays on today.
    private func newDay() {
        let now = Date()
        let key = RecipeText.dayKey(now)
        guard key != todayKey else { return }
        let onToday = visible == todayKey
        today = now
        days = Self.strip(from: now)
        if onToday { visible = key }
    }

    // MARK: Header

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        // The title is in the page, larger; the bar keeps only its buttons.
        ToolbarItem(placement: .principal) {
            Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { planning = true } label: { Label("Propune cinele săptămânii", systemImage: "sparkles") }
            Menu {
                PlanShoppingButton(adding: $writing, inMenu: true)
                Button { kitchen.homePath.append(RecipeRoute.list) } label: {
                    Label("Vezi lista de cumpărături", systemImage: "checklist")
                }
            } label: { Label("Cumpărături", systemImage: "basket") }
            .disabled(writing)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Săptămâna mea").font(.ktLargeTitle).foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            Button {
                jumpDate = shownDay
                picksDate = true
            } label: {
                HStack(spacing: 4) {
                    Text(WeekText.month(shownDay)).font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down").font(.footnote.bold()).accessibilityHidden(true)
                }
                .foregroundStyle(Theme.accent)
                .frame(minHeight: FamilyLayout.target)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Alege o zi din calendar")
        }
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.bottom, 8)
    }

    // MARK: Columns

    /// Three whole days; fewer when the text is larger, so names stay readable.
    static func perScreen(_ size: DynamicTypeSize) -> Int {
        if size.isAccessibilitySize { return 1 }
        return size >= .xLarge ? 2 : 3
    }

    /// The strip's margin and each column's own padding. They are equal, so the neighbouring days end
    /// exactly at the screen's edge instead of showing a sliver of cut letters.
    static let edge: CGFloat = 8

    private var columns: some View {
        GeometryReader { geo in
            let count = CGFloat(Self.perScreen(size))
            let width = max(1, (geo.size.width - 2 * Self.edge) / count)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        DayColumn(day: day, today: today, landing: landing == RecipeText.dayKey(day),
                                  lift: { carried = $0 }, add: { adding = DayPick(day: day) })
                            .frame(width: width, height: geo.size.height)
                            .id(RecipeText.dayKey(day))
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, Self.edge, for: .scrollContent)
            .scrollPosition(id: $visible, anchor: .leading)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .onDrop(of: [.plainText], delegate: WeekDrop(accepts: { carried != nil },
                                                         moved: { carry(to: $0, page: geo.size.width) },
                                                         left: letGo,
                                                         dropped: { land($0, page: geo.size.width) }))
        }
        // The columns run on under the tab bar.
        .ignoresSafeArea(.container, edges: .bottom)
    }

    // MARK: Moving a dish with the finger

    /// The column under a point: 0 for the first one on screen.
    nonisolated static func column(at x: CGFloat, page: CGFloat, count: Int) -> Int {
        guard page > 0, count > 0 else { return 0 }
        return min(count - 1, max(0, Int(x / (page / CGFloat(count)))))
    }

    /// -1 at the left edge, 1 at the right one: the days turn while a dish is held there.
    nonisolated static func edgeSide(_ x: CGFloat, page: CGFloat) -> Int {
        x < 36 ? -1 : x > page - 36 ? 1 : 0
    }

    private func day(at x: CGFloat, page: CGFloat) -> Date? {
        guard let first = days.firstIndex(where: { RecipeText.dayKey($0) == visible }) else { return nil }
        let i = first + Self.column(at: x, page: page, count: Self.perScreen(size))
        return days.indices.contains(i) ? days[i] : nil
    }

    private func carry(to x: CGFloat, page: CGFloat) {
        carriedX = x
        let key = day(at: x, page: page).map { RecipeText.dayKey($0) }
        if key != landing {
            landing = key
            Haptics.select()
        }
        let side = Self.edgeSide(x, page: page)
        guard side != edgeSide else { return }
        edgeSide = side
        turning?.cancel()
        turning = side == 0 ? nil : Task {
            while true {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                turn(side, page: page)
            }
        }
    }

    private func turn(_ side: Int, page: CGFloat) {
        guard let first = days.firstIndex(where: { RecipeText.dayKey($0) == visible }), days.indices.contains(first + side) else { return }
        withAnimation(reduceMotion ? nil : .snappy) { visible = RecipeText.dayKey(days[first + side]) }
        landing = day(at: carriedX, page: page).map { RecipeText.dayKey($0) }
    }

    private func letGo() {
        turning?.cancel()
        turning = nil
        edgeSide = 0
        landing = nil
    }

    private func land(_ x: CGFloat, page: CGFloat) -> Bool {
        let target = day(at: x, page: page)
        let id = carried
        letGo()
        carried = nil
        guard let id, let target, let entry = store.plan.first(where: { $0.id == id }),
              entry.day != RecipeText.dayKey(target) else { return false }
        let before = days.first { RecipeText.dayKey($0) == entry.day }
        Haptics.tap()
        Task { await move(id, to: target, back: before) }
        return true
    }

    /// The message offers the way back while it shows.
    private func move(_ id: String, to target: Date, back: Date?) async {
        guard await store.movePlan(id, to: target) else { sayFailed(); return }
        let text = "Mutată: " + PlanDayMenu<EmptyView>.label(target).lowercased()
        guard let back else { kitchen.say(text); return }
        kitchen.say(text) {
            Task { if !(await store.movePlan(id, to: back)) { sayFailed() } }
        }
    }

    private func sayFailed() { kitchen.say("Nu am putut salva schimbarea. Încearcă din nou.") }

    /// Away from today, a pill brings it back.
    @ViewBuilder private var todayPill: some View {
        if let visible, visible != todayKey, store.planState.canDisplay {
            Button { withAnimation(.snappy) { self.visible = todayKey } } label: {
                Label("Azi", systemImage: visible > todayKey ? "chevron.left" : "chevron.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 16)
                    .frame(minHeight: FamilyLayout.target)
                    .background(Capsule().fill(Theme.surface).softShadow())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Înapoi la azi")
            .padding(.bottom, 16)
        }
    }

    /// Eight weeks back and half a year ahead.
    static func bounds(from now: Date) -> ClosedRange<Date> {
        let cal = Calendar.current
        let first = cal.startOfDay(for: now)
        return (cal.date(byAdding: .day, value: -56, to: first) ?? first)...(cal.date(byAdding: .day, value: 181, to: first) ?? first)
    }

    /// The days you can swipe through, the same as in the calendar.
    static func strip(from now: Date) -> [Date] {
        let cal = Calendar.current
        let first = cal.startOfDay(for: now)
        return (-56...181).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
    }

    private func jump(to day: Date) {
        picksDate = false
        withAnimation(.snappy) { visible = RecipeText.dayKey(day) }
    }

    private var datePicker: some View {
        NavigationStack {
            ScrollView {
                DatePicker("Ziua", selection: $jumpDate, in: Self.bounds(from: today), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding(.horizontal)
            }
            .paperGround()
            .navigationTitle("Sari la o zi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Azi") { jump(to: today) } }
                ToolbarItem(placement: .confirmationAction) { Button("Gata") { jump(to: jumpDate) } }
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

/// Follows a dish carried over the days.
private struct WeekDrop: DropDelegate {
    let accepts: () -> Bool
    let moved: (CGFloat) -> Void
    let left: () -> Void
    let dropped: (CGFloat) -> Bool

    func validateDrop(info: DropInfo) -> Bool { accepts() }
    func dropEntered(info: DropInfo) { moved(info.location.x) }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        moved(info.location.x)
        return DropProposal(operation: .move)
    }
    func dropExited(info: DropInfo) { left() }
    func performDrop(info: DropInfo) -> Bool { dropped(info.location.x) }
}

/// One day: its name and number over a line (in the accent for today), its dishes and "+ Adaugă".
private struct DayColumn: View {
    let day: Date
    let today: Date
    /// A carried dish would land here.
    let landing: Bool
    let lift: (String) -> Void
    let add: () -> Void
    @Environment(RecipeStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isToday: Bool { Calendar.current.isDate(day, inSameDayAs: today) }
    private var name: String { isToday ? "Azi" : RecipeText.dayName(day) }

    var body: some View {
        VStack(spacing: 16) {
            head
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(store.entries(on: day)) { entry in
                        if let recipe = store.recipe(entry.recipeId) {
                            PlannedCard(entry: entry, recipe: recipe, lift: lift, add: add)
                        }
                    }
                    addButton
                }
                .animation(reduceMotion ? nil : .snappy(duration: 0.34), value: store.entries(on: day).map(\.id))
                // Room for the tab bar and the "Azi" pill.
                .padding(.bottom, 170)
            }
            .scrollIndicators(.hidden)
            .refreshable { await store.refresh() }
        }
        .padding(.horizontal, WeekView.edge)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.accent.opacity(landing ? 0.12 : 0))
                .animation(.easeOut(duration: 0.15), value: landing)
        }
    }

    private var head: some View {
        let number = Calendar.current.component(.day, from: day)
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(name).font(.headline.bold())
                    .foregroundStyle(isToday ? Theme.accent : Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Text("\(number)").font(.subheadline).foregroundStyle(Theme.muted)
            }
            Rectangle().fill(isToday ? Theme.accent : Theme.border).frame(height: 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(WeekText.date(day))")
        .accessibilityAddTraits(.isHeader)
    }

    private var addButton: some View {
        Button(action: add) {
            Label("Adaugă", systemImage: "plus")
                .font(.subheadline.bold())
                .foregroundStyle(Theme.accent)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background {
                    RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
                        .strokeBorder(Theme.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(WeekText.addLabel(day, today: isToday))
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

    /// "Decembrie 2026".
    static func month(_ day: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "LLLL yyyy"
        let s = f.string(from: day)
        return s.prefix(1).uppercased() + s.dropFirst()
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
        HStack(spacing: 16) {
            if !size.isAccessibilitySize {
                RecipePhoto(recipe: recipe, cornerRadius: 12)
                    .frame(width: edge, height: edge)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                if !hint.isEmpty { Text(hint).font(.ktFootnote).foregroundStyle(Theme.muted) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// A planned dish: photo, name on at most two lines and time. Tap opens it; held, it can be
/// carried to another day. The dots or a long press change the portions or take it out.
private struct PlannedCard: View {
    let entry: PlanEntry
    let recipe: Recipe
    let lift: (String) -> Void
    let add: () -> Void
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dynamicTypeSize) private var size

    private var zoom: String { "plan-" + entry.id }
    private func open() { kitchen.homePath.append(RecipeRoute.recipe(recipe.id, from: zoom)) }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: open) { dish }
                .buttonStyle(PressableStyle())
                .contextMenu { menu }
                .onDrag {
                    lift(entry.id)
                    return NSItemProvider(object: recipe.title as NSString)
                } preview: {
                    RecipePhoto(recipe: recipe, cornerRadius: 16).frame(width: 120, height: 120)
                }
            Menu { menu } label: {
                Image(systemName: "ellipsis")
                    .rotationEffect(.degrees(90))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(FamilyPalette.kitchen.photoInk)
                    .frame(width: 30, height: 30)
                    .background(FamilyPalette.coverIvory, in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Opțiuni pentru \(recipe.title)")
        }
    }

    private var dish: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { RecipePhoto(recipe: recipe, cornerRadius: 16) }
                .recipeZoomSource(zoom, cornerRadius: 16)
                .padding(.bottom, 4)
            Text(WeekText.cardTitle(recipe.title, leftovers: entry.leftovers))
                .font(.subheadline.bold())
                .lineLimit(size.isAccessibilitySize ? nil : 2)
                .multilineTextAlignment(.leading)
            if let time = RecipeTile.time(recipe) {
                HStack(spacing: 4) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    Text(time)
                }
                .font(.footnote)
            }
        }
        .foregroundStyle(Theme.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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
        } label: { Label("Pune în listă", systemImage: "basket") }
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
                VStack(alignment: .leading, spacing: 16) {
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
                        .padding(.top, 8)
                    Text(filter == .leftovers
                         ? "Mesele din ziua precedentă nu adaugă ingrediente la cumpărături."
                         : "Poți adăuga mai multe rețete în aceeași zi.")
                        .font(.ktFootnote).foregroundStyle(Theme.muted)
                    results
                }
                .padding(.horizontal, FamilyLayout.gutter)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .paperGround()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { dismiss() } label: { Label(doneLabel, systemImage: "checkmark") }
                    .buttonStyle(EditorBigButtonStyle())
                    .disabled(pending != nil)
                    .padding(.horizontal, FamilyLayout.gutter)
                    .padding(.top, 24).padding(.bottom, 8)
                    .background { FamilyFade() }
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
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 16))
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
