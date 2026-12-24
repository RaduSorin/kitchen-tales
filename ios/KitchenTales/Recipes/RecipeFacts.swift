import SwiftUI

// A recipe's values per serving and its allergens, like src/lib/diet.ts and
// src/components/RecipeFacts.tsx: estimated by AI from the ingredients the first time the recipe
// is opened, then kept on the row (on this phone for another space's recipe).

struct Nutrition: Hashable, Sendable {
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var fiber: Double?
    var sugar: Double?
    var salt: Double?

    nonisolated static func parse(_ text: String?) -> Nutrition? {
        guard let text, let data = text.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let kcal = (raw["kcal"] as? NSNumber)?.doubleValue else { return nil }
        let n = { (k: String) in (raw[k] as? NSNumber)?.doubleValue }
        return Nutrition(kcal: kcal, protein: n("protein") ?? 0, carbs: n("carbs") ?? 0, fat: n("fat") ?? 0,
                         fiber: n("fiber"), sugar: n("sugar"), salt: n("salt"))
    }
}

struct AllergenHit: Hashable, Sendable {
    let key: String
    let from: [String]

    nonisolated static func parse(_ text: String?) -> [AllergenHit]? {
        guard let text, let data = text.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        return raw.compactMap { item in
            guard let key = item["key"] as? String, !key.isEmpty else { return nil }
            return AllergenHit(key: key, from: (item["from"] as? [Any])?.compactMap { $0 as? String } ?? [])
        }
    }
}

enum RecipeFactsText {
    /// The short names (DIET_ITEMS.short and OTHER in diet.ts).
    nonisolated static func label(_ key: String) -> String {
        let names = ["lactoza": "lactoză", "nuci": "nuci", "gluten": "gluten", "oua": "ouă", "arahide": "arahide",
                     "peste": "pește", "crustacee": "crustacee", "soia": "soia", "susan": "susan", "telina": "țelină",
                     "mustar": "muștar", "porc": "porc", "carne": "carne", "sulfiti": "sulfiți", "lupin": "lupin", "moluste": "moluște"]
        return names[key] ?? key
    }

    /// The keys shown in the allergen section.
    nonisolated static let euAllergens = ["gluten", "crustacee", "oua", "peste", "arahide", "soia", "lactoza", "nuci",
                                          "telina", "mustar", "susan", "sulfiti", "lupin", "moluste"]

    nonisolated static func allergenNames(_ hits: [AllergenHit]?) -> [String] {
        (hits ?? []).filter { euAllergens.contains($0.key) }.map { label($0.key) }
    }

    static func allergenSummary(_ hits: [AllergenHit]?) -> String {
        guard let hits else { return "Datele despre alergeni nu sunt disponibile." }
        let names = allergenNames(hits)
        return names.isEmpty ? "Analiza nu a identificat alergeni. Verifică etichetele produselor."
                             : "Alergeni identificați · " + names.joined(separator: ", ")
    }

    /// "22 g", "1,8 g" (grams() in diet.ts).
    nonisolated static func grams(_ n: Double?) -> String {
        guard let n else { return "–" }
        if n >= 10 { return "\(Int(n.rounded())) g" }
        let tenth = (n * 10).rounded() / 10
        let text = tenth == tenth.rounded() ? String(Int(tenth)) : String(tenth).replacingOccurrences(of: ".", with: ",")
        return "\(text) g"
    }

    /// What goes against the family's diet, strictest first (conflicts() in diet.ts).
    nonisolated static func conflicts(_ allergens: [AllergenHit]?, _ diet: Diet) -> [(rule: DietRule, from: [String])] {
        guard let allergens else { return [] }
        return diet.avoid.compactMap { rule -> (rule: DietRule, from: [String])? in
            let hits = allergens.filter { $0.key == rule.key || (rule.key == "carne" && ["peste", "crustacee", "moluste", "porc"].contains($0.key)) }
            guard !hits.isEmpty else { return nil }
            var seen = Set<String>()
            return (rule, hits.flatMap(\.from).filter { seen.insert($0).inserted })
        }
        .sorted { $0.rule.strict && !$1.rule.strict }
    }
}

/// Keep family warnings above the shopping choices even on long recipes.
struct RecipeDietNotice: View {
    let recipe: Recipe
    @Environment(RecipeStore.self) private var store
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        let facts = store.facts(recipe)
        let diet = profile.settings.diet
        let conflicts = RecipeFactsText.conflicts(facts.allergens, diet)
        if !conflicts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Verifică ingredientele", systemImage: "exclamationmark.triangle")
                    .font(.headline).foregroundStyle(Theme.danger)
                ForEach(Array(conflicts.enumerated()), id: \.offset) { _, conflict in
                    let rule = conflict.rule
                    let who = rule.who.map { " (\($0))" } ?? ""
                    let source = conflict.from.isEmpty ? "" : " · " + conflict.from.joined(separator: ", ")
                    Text("\(rule.strict ? "Alergie" : "De evitat")\(who) · \(RecipeFactsText.label(rule.key))\(source)")
                        .font(.callout).foregroundStyle(Theme.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .ktCard(padding: 12)
        } else if !diet.avoid.isEmpty && facts.allergens == nil {
            Label("Datele despre alergeni nu sunt disponibile.", systemImage: "info.circle")
                .font(.callout).foregroundStyle(Theme.muted)
        }
    }
}

/// The values per portion in one row and the allergens as short labels, above the ingredients, as
/// on the web. A tap opens the full sheet.
struct RecipeFactsView: View {
    let recipe: Recipe
    let servings: Int?
    @Environment(RecipeStore.self) private var store
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dynamicTypeSize) private var size
    @State private var open = false
    @State private var attempted = false

    var body: some View {
        let facts = store.facts(recipe)
        let count = servings ?? recipe.servings ?? 1
        VStack(alignment: .leading, spacing: 12) {
            if let n = facts.nutrition {
                Button { open = true } label: {
                    VStack(spacing: 6) {
                        values(n)
                        Text("pe porție · atinge pentru detalii")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Valori nutriționale pe porție, deschide fișa")
                .accessibilityValue("\(Int(n.kcal.rounded())) kilocalorii, \(RecipeFactsText.grams(n.protein)) proteine, \(RecipeFactsText.grams(n.carbs)) carbohidrați, \(RecipeFactsText.grams(n.fat)) grăsimi")
                allergens(facts.allergens)
                    .sheet(isPresented: $open) {
                        NutritionSheet(nutrition: n, servings: max(1, count), allergens: facts.allergens,
                                       clashKeys: Set(RecipeFactsText.conflicts(facts.allergens, profile.settings.diet).map { $0.rule.key }))
                    }
            } else if store.analyzing.contains(recipe.id) {
                ProgressView("Calculez valorile nutriționale…").font(.callout)
            } else if attempted {
                Text("Estimările nutriționale nu sunt disponibile.").font(.footnote).foregroundStyle(Theme.muted)
                if LaunchOptions.demoAccount == nil {
                    Button("Reîncearcă") { Task { await store.analyze(recipe) } }
                        .frame(minHeight: 44)
                }
            }
        }
        .task(id: recipe.ingredients) {
            guard facts.nutrition == nil, !recipe.ingredients.isEmpty else { return }
            await store.analyze(recipe)
            attempted = true
        }
        .onAppear { if LaunchOptions.screen == "recipe-facts" { open = true } }
    }

    /// Four in a row; two by two when the text is large.
    private func values(_ n: Nutrition) -> some View {
        let items: [(value: String, label: String)] = [
            ("\(Int(n.kcal.rounded()))", "kcal"),
            (RecipeFactsText.grams(n.protein), "proteine"),
            (RecipeFactsText.grams(n.carbs), "carbohidrați"),
            (RecipeFactsText.grams(n.fat), "grăsimi")
        ]
        let count = size >= .xxLarge ? 2 : 4
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: count)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(0..<items.count, id: \.self) { i in
                cell(items[i].value, items[i].label)
                    .overlay(alignment: .leading) {
                        if i % count > 0 { Rectangle().fill(Theme.border).frame(width: 1) }
                    }
            }
        }
        .padding(.vertical, 12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.border))
    }

    private func cell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.ktTitle3).monospacedDigit().foregroundStyle(Theme.text)
            Text(label).font(.footnote).foregroundStyle(Theme.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.75)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }

    /// Short labels; a whole sentence only when there is nothing to list.
    @ViewBuilder private func allergens(_ hits: [AllergenHit]?) -> some View {
        let names = RecipeFactsText.allergenNames(hits)
        if names.isEmpty {
            Text(RecipeFactsText.allergenSummary(hits)).font(.footnote).foregroundStyle(Theme.muted)
        } else {
            WrapLayout(spacing: 8) {
                Text("Alergeni").font(.subheadline).foregroundStyle(Theme.muted)
                    .padding(.vertical, 5)
                ForEach(names, id: \.self) { name in
                    Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Theme.surface2, in: Capsule())
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(RecipeFactsText.allergenSummary(hits))
        }
    }
}

/// "Valori nutriționale": a ring of the macros, fibre, sugar, salt and the allergen list.
private struct NutritionSheet: View {
    let nutrition: Nutrition
    let servings: Int
    let allergens: [AllergenHit]?
    @Environment(\.dynamicTypeSize) private var size
    let clashKeys: Set<String>
    @State private var whole = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let k = whole ? Double(servings) : 1
        let n = nutrition
        let total = max(1, n.protein * 4 + n.carbs * 4 + n.fat * 9)
        let parts = [(n.protein * 4 / total, Theme.accent), (n.carbs * 4 / total, Color(hex: 0xE08A5A)), (n.fat * 9 / total, Color(hex: 0x8FB6E0))]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if servings > 1 {
                        Picker("Cât arătăm", selection: $whole) {
                            Text("O porție").tag(false)
                            Text(RecipeDetailView.portions(servings)).tag(true)
                        }
                        .pickerStyle(.menu)
                        .frame(minHeight: 44)
                    }
                    FamilyLayout.row(size) {
                        if size.isAccessibilitySize {
                            Text("\(Int((n.kcal * k).rounded())) kcal").font(.title2.bold())
                        } else {
                            ZStack {
                                Circle().stroke(Theme.surface2, lineWidth: 15)
                                ForEach(0..<3, id: \.self) { i in
                                    let start = parts[..<i].reduce(0) { $0 + $1.0 }
                                    Circle().trim(from: start, to: start + parts[i].0)
                                        .stroke(parts[i].1, lineWidth: 15)
                                        .rotationEffect(.degrees(-90))
                                }
                                VStack(spacing: 0) {
                                    Text("\(Int((n.kcal * k).rounded()))").font(.ktTitle2)
                                    Text("kcal").font(.system(.caption, weight: .bold)).foregroundStyle(Theme.muted)
                                }
                            }
                            .frame(width: 120, height: 120)
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            macro("Proteine", n.protein * k, parts[0].1)
                            macro("Carbohidrați", n.carbs * k, parts[1].1)
                            macro("Grăsimi", n.fat * k, parts[2].1)
                        }
                    }
                    FamilyLayout.row(size) {
                        more("Fibre", n.fiber.map { $0 * k })
                        more("Zaharuri", n.sugar.map { $0 * k })
                        more("Sare", n.salt.map { $0 * k })
                    }
                    Text("Alergeni").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                    let shown = (allergens ?? []).filter { RecipeFactsText.euAllergens.contains($0.key) }
                    if shown.isEmpty {
                        Text(RecipeFactsText.allergenSummary(allergens)).foregroundStyle(Theme.muted)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(shown.enumerated()), id: \.offset) { _, item in
                                row(RecipeFactsText.label(item.key), item.from.joined(separator: ", "),
                                    clash: clashKeys.contains(item.key))
                            }
                        }
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                    }
                    Text("Estimări generate din ingrediente. Verifică etichetele produselor pentru alergeni.")
                        .font(.ktFootnote).foregroundStyle(Theme.muted)
                }
                .padding(16)
            }
            .background { FamilyPaper(palette: .kitchen).ignoresSafeArea() }
            .navigationTitle("Valori nutriționale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Gata") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func macro(_ name: String, _ value: Double, _ color: Color) -> some View {
        FamilyLayout.row(size) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(name).font(.ktCallout).foregroundStyle(Theme.text)
            Spacer()
            Text(RecipeFactsText.grams(value)).font(.ktBodyEmphasis).monospacedDigit().foregroundStyle(Theme.text)
        }
    }

    private func more(_ name: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(.caption, weight: .semibold)).foregroundStyle(Theme.muted)
            Text(RecipeFactsText.grams(value)).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.ink.opacity(0.05)))
    }

    private func row(_ title: String, _ detail: String, clash: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.ktCallout).foregroundStyle(clash ? Theme.danger : Theme.text)
                if !detail.isEmpty { Text(detail).font(.ktCaption).foregroundStyle(Theme.muted) }
            }
            Spacer()
            if clash { Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.danger).accessibilityLabel("De evitat") }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 0.5) }
    }
}
