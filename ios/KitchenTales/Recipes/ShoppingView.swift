import Accessibility
import SwiftUI

/// What is still to buy, by aisle or by recipe. A ticked product flies into the basket at the
/// bottom, which opens over the list.
struct ShoppingView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @AppStorage("kt-shopping-by-recipe") private var byRecipe = false
    @State private var newText = ""
    @State private var confirm: Clear?
    @State private var basketOpen = false
    @State private var editing: ShoppingRow?
    @State private var editingInBasket: ShoppingRow?
    @State private var confirmsBasket = false
    /// Ticked a moment ago: the row shows its tick before it leaves.
    @State private var ticking = Set<String>()
    @State private var flights: [ShoppingFlight] = []
    @State private var places = ShoppingPlaces()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pending = Set<String>()
    @State private var failed = Set<String>()
    @State private var writing = false
    @State private var addFailed = false
    @FocusState private var typing: Bool

    enum Clear { case basket, all }

    private var open: [ShoppingLine] { store.shopping.filter { !$0.checked } }
    private var basket: [ShoppingLine] { store.shopping.filter(\.checked) }
    private var canAdd: Bool { !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var busy: Bool { writing || !pending.isEmpty }

    var body: some View {
        let openRows = ShoppingMerge.rows(open)
        let doneRows = ShoppingMerge.rows(basket)
        list(openRows, doneRows)
        .navigationTitle("Cumpărături")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !openRows.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareText) { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Trimite lista")
                }
            }
            if !store.shopping.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { moreMenu.disabled(busy) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { addBar(inBasket: doneRows.count) }
        .overlay { flying }
        .sheet(item: $editing) { row in ShoppingEditor(row: row) }
        .sheet(isPresented: $basketOpen) { basketSheet(doneRows) }
        .onChange(of: doneRows.isEmpty) { _, none in if none { basketOpen = false } }
        .confirmationDialog(confirm == .all ? "Golești toată lista?" : "Golești coșul (\(doneRows.count))?",
                            isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
                            titleVisibility: .visible, presenting: confirm) { action in
            Button(action == .all ? "Da, golește tot" : "Da, golește", role: .destructive) {
                remove((action == .all ? store.shopping : basket).map(\.id),
                       message: action == .all ? "Am golit lista" : "Am golit coșul")
            }
        } message: { action in
            Text(action == .all ? "Se șterge toată lista, pe toate telefoanele." : "Se șterge ce ai bifat.")
        }
    }

    private func list(_ openRows: [ShoppingRow], _ doneRows: [ShoppingRow]) -> some View {
        List {
            if store.shoppingState != .ready {
                FamilyLoadNotice(state: store.shoppingState, subject: "lista de cumpărături") { await store.refresh() }
                    .disabled(busy)
                    .bareRow(top: 8, bottom: 8)
            }
            if store.shopping.isEmpty {
                if store.shoppingState == .ready { empty }
            } else {
                summary(openRows.count, doneRows.count)
                ForEach(groups(openRows), id: \.title) { group in
                    if !group.title.isEmpty { groupTitle(group.title) }
                    cardRows(group.rows, showsSources: !byRecipe)
                }
            }
        }
        // Plain, with the cards drawn here: the system's grouped list has its own margins and corners.
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: openRows.map(\.id))
        .paperGround()
        .refreshable { if !busy { await store.refresh() } }
    }

    /// "6 de luat" as a title, with a line that fills as the basket does.
    private func summary(_ toBuy: Int, _ inBasket: Int) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Self.summaryTitle(toBuy)).font(.ktLargeTitle).foregroundStyle(Theme.text)
                    .monospacedDigit()
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(toBuy)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Capsule().fill(Theme.surface2).frame(height: 4)
                    .overlay {
                        Theme.accent.scaleEffect(x: Self.progress(toBuy: toBuy, inBasket: inBasket), anchor: .leading)
                    }
                    .clipShape(Capsule())
                    .accessibilityHidden(true)
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.4), value: toBuy)
            .accessibilityElement(children: .combine)
            if toBuy > 0 {
                FamilySections(items: [false, true], selection: byRecipe, label: { $0 ? "Pe rețete" : "Pe raioane" }) {
                    byRecipe = $0
                }
            }
        }
        .bareRow(top: 8, bottom: 0)
    }

    static func summaryTitle(_ toBuy: Int) -> String { toBuy == 0 ? "Ai luat tot!" : "\(toBuy) de luat" }

    /// How much of the list is in the basket, 0 to 1.
    nonisolated static func progress(toBuy: Int, inBasket: Int) -> Double {
        let all = toBuy + inBasket
        return all > 0 ? Double(inBasket) / Double(all) : 0
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title).font(.ktTitle2).foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .bareRow(top: 24, bottom: 8)
    }

    private func cardRows(_ rows: [ShoppingRow], showsSources: Bool) -> some View {
        ForEach(rows) { item in
            row(item, showsSources: showsSources)
                .listRowBackground(ShoppingCardRow(first: item.id == rows.first?.id, last: item.id == rows.last?.id))
        }
    }

    private func addBar(inBasket: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if addFailed {
                Text("Produsul nu s-a salvat. Încearcă din nou.")
                    .font(.ktFootnote).foregroundStyle(Theme.danger)
            }
            HStack(spacing: 8) {
                addField
                if inBasket > 0 && !typing { basketPill(inBasket) }
            }
        }
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.vertical, 8)
        // The list fades out under the floating field instead of stopping at a bar.
        .background {
            LinearGradient(colors: [Theme.background.opacity(0), Theme.background], startPoint: .top, endPoint: .center)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var addField: some View {
        HStack(spacing: 4) {
            if typing {
                Button { typing = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Ascunde tastatura")
                .accessibilityIdentifier("shopping.dismissKeyboard")
            } else {
                Image(systemName: "plus")
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 8)
                    .accessibilityHidden(true)
            }
            TextField("Adaugă un produs", text: $newText)
                .accessibilityLabel("Adaugă un produs")
                .accessibilityIdentifier("shopping.newProduct")
                .font(.ktBody).foregroundStyle(Theme.text)
                .focused($typing)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .submitLabel(.done)
                .onSubmit {
                    if canAdd { add() } else { typing = false }
                }
                .onChange(of: newText) { addFailed = false }
            if canAdd {
                Button(action: add) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 34)).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(busy)
                .accessibilityLabel(addFailed ? "Reîncearcă" : "Adaugă")
                .accessibilityIdentifier("shopping.add")
            }
        }
        .padding(.horizontal, 4)
        .frame(minHeight: 52)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.border).allowsHitTesting(false))
        .softShadow()
    }

    /// "În coș · 3" as a round button by the thumb. A tap or a pull upwards opens the basket.
    private func basketPill(_ count: Int) -> some View {
        Button { basketOpen = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "basket.fill")
                Text("\(count)").monospacedDigit()
                    .contentTransition(reduceMotion ? .identity : .numericText(value: Double(count)))
            }
            .font(.headline)
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.border).allowsHitTesting(false))
            .softShadow()
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .animation(reduceMotion ? nil : .bouncy(duration: 0.35), value: count)
        .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { drag in
            if drag.translation.height < -16 { basketOpen = true }
        })
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { places.basket = $0 }
        .accessibilityLabel("În coș · \(count)")
        .accessibilityHint("Arată ce ai luat")
    }

    private func basketSheet(_ rows: [ShoppingRow]) -> some View {
        NavigationStack {
            List {
                cardRows(rows, showsSources: false)
                Button("Golește coșul") { confirmsBasket = true }
                    .buttonStyle(.ktSecondaryWide).disabled(busy)
                    .bareRow(top: 16, bottom: 8)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: rows.map(\.id))
            .paperGround()
            .navigationTitle("În coș")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Gata") { basketOpen = false } }
            }
            .sheet(item: $editingInBasket) { row in ShoppingEditor(row: row) }
            .confirmationDialog("Golești coșul (\(rows.count))?", isPresented: $confirmsBasket, titleVisibility: .visible) {
                Button("Da, golește", role: .destructive) { remove(basket.map(\.id), message: "Am golit coșul") }
            } message: { Text("Se șterge ce ai bifat.") }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// The names on their way to the basket, over the list.
    private var flying: some View {
        GeometryReader { geo in
            let page = geo.frame(in: .global)
            ForEach(flights) { flight in
                ShoppingFlightView(flight: flight, page: page) { flights.removeAll { $0.id == flight.id } }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func row(_ row: ShoppingRow, showsSources: Bool) -> some View {
        let checked = row.checked || !ticking.isDisjoint(with: row.ids)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                FamilyCheck(checked: checked, label: row.text,
                            hint: row.checked ? "Scoate din coș" : "Pune în coș") { tick(row) }
                    .accessibilityValue(row.checked ? "În coș" : "De luat")
                    .disabled(writing || !pending.isDisjoint(with: row.ids))
                product(row, showsSources: showsSources)
            }
            if !failed.isDisjoint(with: row.ids) {
                Text("Bifa nu s-a salvat.").font(.ktFootnote).foregroundStyle(Theme.danger)
                Button("Reîncearcă") { tick(row) }
                    .font(.headline).frame(minHeight: 44)
                    .buttonStyle(.borderless)
                    .accessibilityHint(row.text)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { places.rows[row.id] = $0 }
        // The 24 pt circle sits in a 44 pt target, 10 pt from its edge: 22 puts it 16 pt into the card.
        .listRowInsets(EdgeInsets(top: 8, leading: 22, bottom: 8, trailing: 32))
        .listRowSeparator(.hidden)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { delete(row) } label: { Label("Șterge", systemImage: "trash") }
                .disabled(busy)
            Button { edit(row) } label: { Label("Editează", systemImage: "pencil") }
                .tint(Theme.accent).disabled(busy)
        }
        .contextMenu {
            Button { edit(row) } label: { Label("Editează", systemImage: "pencil") }
                .disabled(busy)
            Button(role: .destructive) { delete(row) } label: { Label("Șterge", systemImage: "trash") }
                .disabled(busy)
        }
    }

    private func product(_ row: ShoppingRow, showsSources: Bool) -> some View {
        let sources = row.sources.joined(separator: " · ")
        return Button { edit(row) } label: {
            VStack(alignment: .leading, spacing: 4) {
                IngredientLabel(text: row.text, ticked: row.checked)
                if row.sources.count > (showsSources ? 0 : 1) {
                    Text(sources).font(.ktFootnote).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(busy)
        .accessibilityLabel("Editează \(row.text)")
        .accessibilityValue(sources)
        .accessibilityAction(named: "Șterge \(row.text)") { delete(row) }
    }

    private var empty: some View {
        VStack(spacing: 16) {
            Text("Lista e goală.").font(.ktTitle2).foregroundStyle(Theme.text)
            Text("Adaugă un produs mai jos sau alege „Pune în listă” dintr-o rețetă.")
                .font(.ktCallout).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            if store.planState.canDisplay { PlanShoppingButton(adding: $writing).disabled(busy) }
        }
        .frame(maxWidth: .infinity)
        .bareRow(top: 40, bottom: 40)
    }

    private var moreMenu: some View {
        Menu {
            PlanShoppingButton(adding: $writing, inMenu: true)
            if !basket.isEmpty {
                Button { confirm = .basket } label: { Label("Golește coșul", systemImage: "basket") }
            }
            Button(role: .destructive) { confirm = .all } label: { Label("Golește toată lista", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("Opțiuni listă")
    }

    private func groups(_ rows: [ShoppingRow]) -> [(title: String, rows: [ShoppingRow])] {
        if byRecipe {
            let many = "Pentru mai multe rețete"
            var order: [String] = []
            var map: [String: [ShoppingRow]] = [:]
            for r in rows {
                let first = store.shopping.first { $0.id == r.ids.first }
                let k = r.sources.count > 1 ? many : r.sources.first ?? (first?.recipeId != nil ? "Rețetă" : "")
                if map[k] == nil { order.append(k) }
                map[k, default: []].append(r)
            }
            let rank: (String) -> Int = { $0.isEmpty ? 0 : $0 == many ? 1 : 2 }
            let sorted = order.enumerated().sorted { a, b in
                rank(a.element) != rank(b.element) ? rank(a.element) < rank(b.element) : a.offset < b.offset
            }.map(\.element)
            return sorted.map { k in (title: k.isEmpty && order.count > 1 ? "Altele" : k, rows: map[k] ?? []) }
        }
        let grouped = Dictionary(grouping: rows) { ShoppingAisles.aisleOf($0.text) }
        return grouped.sorted { ShoppingAisles.order($0.key) < ShoppingAisles.order($1.key) }
            .map { (title: ShoppingAisles.name($0.key), rows: $0.value) }
    }

    /// The list as text, by aisle, for WhatsApp or Messages.
    private var shareText: String {
        let grouped = Dictionary(grouping: ShoppingMerge.rows(open)) { ShoppingAisles.aisleOf($0.text) }
        let parts = grouped.sorted { ShoppingAisles.order($0.key) < ShoppingAisles.order($1.key) }.map { key, rows in
            ShoppingAisles.name(key) + ":\n" + rows.map { "• \($0.text)" }.joined(separator: "\n")
        }
        return (["Cumpărături"] + parts).joined(separator: "\n\n")
    }

    // MARK: Actions

    private func tick(_ row: ShoppingRow) {
        guard !writing, pending.isDisjoint(with: row.ids) else { return }
        Haptics.select()
        failed.subtract(row.ids)
        pending.formUnion(row.ids)
        Task {
            defer { pending.subtract(row.ids) }
            await leave(row)
            if !(await store.setChecked(row.ids, !row.checked)) {
                failed.formUnion(row.ids)
                AccessibilityNotification.Announcement("Bifa pentru \(row.text) nu s-a salvat. Poți reîncerca.").post()
            }
        }
    }

    /// The tick shows for a moment, then the name flies off as the row closes.
    private func leave(_ row: ShoppingRow) async {
        guard !row.checked, !reduceMotion else { return }
        ticking.formUnion(row.ids)
        try? await Task.sleep(for: .milliseconds(220))
        ticking.subtract(row.ids)
        if let from = places.rows[row.id] { flights.append(ShoppingFlight(text: row.text, from: from, to: places.basket)) }
    }

    private func add() {
        let text = newText
        guard !busy, canAdd else { return }
        typing = true
        writing = true
        addFailed = false
        Task {
            defer { writing = false }
            if await store.addShoppingText(text) {
                if newText == text { newText = "" }
                Haptics.tap()
            } else {
                if newText == text {
                    addFailed = true
                    AccessibilityNotification.Announcement("Nu am putut adăuga \(text).").post()
                } else {
                    kitchen.say("Nu am putut adăuga \(text).")
                }
            }
        }
    }

    private func edit(_ row: ShoppingRow) {
        guard !busy else { return }
        typing = false
        if basketOpen { editingInBasket = row } else { editing = row }
    }

    private func delete(_ row: ShoppingRow) {
        let lines = store.shopping.filter { row.ids.contains($0.id) }
        let at = store.shopping.firstIndex { row.ids.contains($0.id) } ?? 0
        remove(row.ids, message: "Am șters \(row.text)") {
            Task {
                if !(await store.restoreShopping(lines, at: at)) { kitchen.say("Nu am putut aduce înapoi \(row.text).") }
            }
        }
    }

    private func remove(_ ids: [String], message: String, undo: (@MainActor () -> Void)? = nil) {
        guard !busy else { return }
        writing = true
        Task {
            defer { writing = false }
            if await store.removeShopping(ids) {
                failed.subtract(ids)
                kitchen.say(message, undo: undo)
            } else {
                kitchen.say("Nu am putut șterge. Verifică internetul.")
            }
        }
    }
}

/// Where the rows and the basket are on screen. Not observed: only a flight reads it.
@MainActor private final class ShoppingPlaces {
    var rows: [String: CGRect] = [:]
    var basket: CGRect?
}

private struct ShoppingFlight: Identifiable {
    let id = UUID()
    let text: String
    let from: CGRect
    /// Nil before anything was in the basket: then the corner where the basket shows up.
    let to: CGRect?
}

/// A product's name on its way into the basket: quicker down than across, so the path bends.
private struct ShoppingFlightView: View {
    let flight: ShoppingFlight
    let page: CGRect
    let landed: () -> Void
    @State private var across = false
    @State private var down = false

    var body: some View {
        let start = CGPoint(x: flight.from.midX - page.minX, y: flight.from.midY - page.minY)
        let end = flight.to.map { CGPoint(x: $0.midX - page.minX, y: $0.midY - page.minY) }
            ?? CGPoint(x: page.width - 56, y: page.height - 36)
        Text(flight.text)
            .font(.ktBodyEmphasis).foregroundStyle(Theme.text).lineLimit(1)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Theme.surface, in: Capsule())
            .softShadow()
            .frame(maxWidth: 260)
            .scaleEffect(down ? 0.3 : 1)
            .opacity(down ? 0.2 : 1)
            .offset(x: across ? end.x - start.x : 0)
            .offset(y: down ? end.y - start.y : 0)
            .position(start)
            .onAppear {
                withAnimation(.easeOut(duration: 0.45)) { across = true }
                withAnimation(.easeIn(duration: 0.45)) { down = true } completion: { landed() }
            }
    }
}

private extension View {
    /// A list row without a card, on the page margin.
    func bareRow(top: CGFloat, bottom: CGFloat) -> some View {
        self.listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: top, leading: FamilyLayout.gutter, bottom: bottom, trailing: FamilyLayout.gutter))
    }
}

/// The part of a card behind one row: rounded at the ends of the group, with a hairline between rows.
private struct ShoppingCardRow: View {
    let first: Bool
    let last: Bool

    var body: some View {
        let top: CGFloat = first ? Theme.Radius.card : 0
        let bottom: CGFloat = last ? Theme.Radius.card : 0
        UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                               bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
            .fill(Theme.surface)
            .overlay(alignment: .bottom) {
                if !last { Rectangle().fill(Theme.border).frame(height: 0.5).padding(.horizontal, 16) }
            }
            .padding(.horizontal, FamilyLayout.gutter)
    }
}

/// A draft stays separate from the optimistic list until the user explicitly saves.
private struct ShoppingEditor: View {
    let row: ShoppingRow
    @Environment(RecipeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @State private var saving = false
    @State private var failed = false
    @FocusState private var focused: Bool

    init(row: ShoppingRow) {
        self.row = row
        _draft = State(initialValue: row.text)
    }

    private var canSave: Bool {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return !saving && !trimmed.isEmpty && trimmed != row.text
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if row.ids.count > 1 {
                        Text("Acest produs combină \(row.ids.count) poziții. Salvarea le înlocuiește cu una singură și păstrează doar sursa primei poziții.")
                            .font(.ktCallout).foregroundStyle(Theme.text)
                        if !row.sources.isEmpty {
                            Text(row.sources.joined(separator: " · ")).font(.ktFootnote).foregroundStyle(Theme.muted)
                        }
                    }
                    TextField("Produs și cantitate", text: $draft, axis: .vertical)
                        .font(.ktBody).foregroundStyle(Theme.text).focused($focused)
                        .disabled(saving)
                        .accessibilityIdentifier("shopping.edit.product")
                        .ktCard()
                    if failed {
                        Text("Modificarea nu s-a salvat. Încearcă din nou.").foregroundStyle(Theme.danger)
                    }
                    Button(saving ? "Se salvează…" : "Salvează", action: save)
                        .buttonStyle(EditorBigButtonStyle()).disabled(!canSave)
                }
                .padding(FamilyLayout.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .paperGround()
            .navigationTitle("Editează produsul")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() }.disabled(saving) }
            }
            .keyboardDoneButton()
            .onAppear { focused = true }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard canSave else { return }
        saving = true
        failed = false
        Task {
            defer { saving = false }
            if await store.renameShopping(row.ids, to: draft) { dismiss() }
            else {
                failed = true
                AccessibilityNotification.Announcement("Modificarea nu s-a salvat.").post()
            }
        }
    }
}
