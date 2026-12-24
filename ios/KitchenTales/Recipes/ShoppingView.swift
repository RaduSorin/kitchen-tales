import Accessibility
import SwiftUI

struct ShoppingView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @AppStorage("kt-shopping-by-recipe") private var byRecipe = false
    @State private var newText = ""
    @State private var confirm: Clear?
    @State private var basketOpen = false
    @State private var editing: ShoppingRow?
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
                if !doneRows.isEmpty { basketSection(doneRows) }
            }
        }
        // Plain, with the cards drawn here: the system's grouped list has its own margins and corners.
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .paperGround()
        .refreshable { if !busy { await store.refresh() } }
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
        .safeAreaInset(edge: .bottom, spacing: 0) { addBar }
        .sheet(item: $editing) { row in ShoppingEditor(row: row) }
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

    /// "6 de luat · 3 în coș" as a title, with a line that fills as the basket does.
    private func summary(_ toBuy: Int, _ inBasket: Int) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(Self.summaryTitle(toBuy)).font(.ktLargeTitle).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(inBasket) în coș").font(.ktFootnote).foregroundStyle(Theme.muted)
                }
                .monospacedDigit()
                Capsule().fill(Theme.surface2).frame(height: 4)
                    .overlay {
                        Theme.accent.scaleEffect(x: Self.progress(toBuy: toBuy, inBasket: inBasket), anchor: .leading)
                    }
                    .clipShape(Capsule())
                    .accessibilityHidden(true)
            }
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

    private var addBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            if addFailed {
                Text("Produsul nu s-a salvat. Încearcă din nou.")
                    .font(.ktFootnote).foregroundStyle(Theme.danger)
            }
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
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border).allowsHitTesting(false))
        }
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.vertical, 8)
        .background(Theme.background)
    }

    @ViewBuilder private func basketSection(_ rows: [ShoppingRow]) -> some View {
        Button { basketOpen.toggle() } label: {
            HStack {
                Text("În coș · \(rows.count)").font(.ktTitle2)
                Spacer()
                Image(systemName: basketOpen ? "chevron.up" : "chevron.down")
            }
            .foregroundStyle(Theme.text)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityValue(basketOpen ? "deschis" : "închis")
        .bareRow(top: 16, bottom: 0)
        if basketOpen {
            cardRows(rows, showsSources: false)
            Button("Golește coșul") { confirm = .basket }
                .buttonStyle(.ktSecondaryWide).disabled(busy)
                .bareRow(top: 8, bottom: 8)
        }
    }

    private func row(_ row: ShoppingRow, showsSources: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                FamilyCheck(checked: row.checked, label: row.text,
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
            if !(await store.setChecked(row.ids, !row.checked)) {
                if row.checked { basketOpen = true }
                failed.formUnion(row.ids)
                AccessibilityNotification.Announcement("Bifa pentru \(row.text) nu s-a salvat. Poți reîncerca.").post()
            }
        }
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
        editing = row
    }

    private func delete(_ row: ShoppingRow) {
        remove(row.ids, message: "Am șters \(row.text)")
    }

    private func remove(_ ids: [String], message: String) {
        guard !busy else { return }
        writing = true
        Task {
            defer { writing = false }
            if await store.removeShopping(ids) {
                failed.subtract(ids)
                kitchen.say(message)
            } else {
                kitchen.say("Nu am putut șterge. Verifică internetul.")
            }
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
