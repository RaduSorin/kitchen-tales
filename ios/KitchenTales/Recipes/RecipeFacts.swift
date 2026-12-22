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

    /// The 14 allergens on EU food labels, for "nu conține".
    nonisolated static let euAllergens = ["gluten", "crustacee", "oua", "peste", "arahide", "soia", "lactoza", "nuci",
                                          "telina", "mustar", "susan", "sulfiti", "lupin", "moluste"]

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

/// The readable values of "this clashes" and "this is kept", by day and in the evening.
enum RecipeFactsColor {
    static let clash = Color(light: 0xA3400F, dark: 0xFFB08A)
    static let kept = Color(light: 0x2F6B45, dark: 0x9FD3B4)
}

/// What clashes with the family's diet, above everything else on the recipe's page.
struct RecipeClashNotice: View {
    let recipe: Recipe
    @Environment(RecipeStore.self) private var store
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        let list = RecipeFactsText.conflicts(store.facts(recipe).allergens, profile.settings.diet)
        if let first = list.first {
            let strict = first.rule.strict
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(strict ? RecipeFactsColor.clash : Theme.accent)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(strict ? RecipeFactsColor.clash.opacity(0.18) : Theme.accent.opacity(0.16)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Conține \(list.map { RecipeFactsText.label($0.rule.key) }.joined(separator: ", "))")
                        .font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                    Text(list.map { c in
                        "\(c.rule.strict ? "Alergie" : "Evitați")\(c.rule.who.map { " (\($0))" } ?? ""): \(RecipeFactsText.label(c.rule.key))\(c.from.isEmpty ? "" : ", din \(c.from.joined(separator: ", "))")."
                    }.joined(separator: " "))
                    .font(.ktCallout).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(strict ? RecipeFactsColor.clash.opacity(0.1) : Theme.accent.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(strict ? RecipeFactsColor.clash.opacity(0.4) : Theme.accent.opacity(0.3)))
        }
    }
}

/// The Valori tab: the values strip (tap: the full card), what clashes with the family's
/// diet, and the allergen chips.
struct RecipeFactsView: View {
    let recipe: Recipe
    @Environment(RecipeStore.self) private var store
    @Environment(ProfileStore.self) private var profile
    @State private var open = LaunchOptions.screen == "recipe-facts"
    /// Asked once already, so without values there is nothing more to wait for.
    @State private var asked = false

    var body: some View {
        let facts = store.facts(recipe)
        let busy = store.analyzing.contains(recipe.id)
        let diet = profile.settings.diet
        VStack(alignment: .leading, spacing: 12) {
            if let n = facts.nutrition {
                Button { open = true } label: { strip(n) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Valori nutriționale pe porție, deschide fișa")
                allergenLine(facts.allergens, diet)
                    .font(.kt(.caption))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, -4)
            } else if busy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Calculez valorile nutriționale…").font(.ktCallout).foregroundStyle(Theme.muted)
                }
            } else if recipe.ingredients.isEmpty {
                Text("Fără ingrediente nu pot calcula valorile.").font(.ktCallout).foregroundStyle(Theme.muted)
            } else if asked {
                Text("Nu am putut calcula valorile acum. Verifică internetul și deschide din nou rețeta.")
                    .font(.ktCallout).foregroundStyle(Theme.muted)
            }
        }
        .task(id: recipe.id) {
            guard facts.nutrition == nil, !recipe.ingredients.isEmpty else { return }
            await store.analyze(recipe)
            asked = true
        }
        .sheet(isPresented: $open) {
            if let n = facts.nutrition {
                NutritionSheet(recipe: recipe, nutrition: n, allergens: (facts.allergens ?? []).filter { RecipeFactsText.euAllergens.contains($0.key) },
                               clashKeys: Set(RecipeFactsText.conflicts(facts.allergens, diet).map { $0.rule.key }))
            }
        }
    }

    private func strip(_ n: Nutrition) -> some View {
        HStack(spacing: 0) {
            cell("\(Int(n.kcal.rounded()))", "kcal")
            divider
            cell(RecipeFactsText.grams(n.protein), "proteine")
            divider
            cell(RecipeFactsText.grams(n.carbs), "carbohidrați")
            divider
            cell(RecipeFactsText.grams(n.fat), "grăsimi")
        }
        .padding(.vertical, 6)
    }

    private var divider: some View { Rectangle().fill(Theme.ink.opacity(0.08)).frame(width: 1, height: 34) }

    private func cell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.ktSerif(.headline)).monospacedDigit()
                .foregroundStyle(Theme.text)
            Text(label).font(.kt(.caption, .semibold)).foregroundStyle(Theme.muted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    /// "pe porție · Alergeni: ouă, țelină" as one quiet line: allergens that clash with the
    /// family's rules in orange, the rules the recipe keeps ("fără lactoză") in green.
    private func allergenLine(_ allergens: [AllergenHit]?, _ diet: Diet) -> Text {
        // Pork and meat are kept for the family's rules, but they are not allergens: the 14 only.
        let list = (allergens ?? []).filter { RecipeFactsText.euAllergens.contains($0.key) }
        let clash = RecipeFactsText.conflicts(allergens, diet)
        let lead = "pe porție" + (recipe.servings.map { ", din \($0)" } ?? "")
        var line = Text(lead).foregroundStyle(Theme.muted)
        guard allergens != nil || !diet.avoid.isEmpty else { return line }
        line = line + Text(" · Alergeni: ").foregroundStyle(Theme.muted)
        if list.isEmpty {
            line = line + Text("niciunul din cei 14").foregroundStyle(RecipeFactsColor.kept)
        }
        for (i, a) in list.enumerated() {
            let hit = clash.contains { $0.rule.key == a.key || $0.from.contains { a.from.contains($0) } }
            if i > 0 { line = line + Text(", ").foregroundStyle(Theme.text) }
            line = line + Text(RecipeFactsText.label(a.key))
                .font(.kt(.caption, .semibold))
                .foregroundStyle(hit ? RecipeFactsColor.clash : Theme.text)
        }
        for r in diet.avoid where !clash.contains(where: { $0.rule.key == r.key }) {
            let kept = " · fără " + RecipeFactsText.label(r.key)
            line = line + Text(kept).foregroundStyle(RecipeFactsColor.kept)
        }
        return line
    }
}

/// "Valori nutriționale": a ring of the macros, fibre, sugar, salt and the allergen list.
private struct NutritionSheet: View {
    let recipe: Recipe
    let nutrition: Nutrition
    let allergens: [AllergenHit]
    let clashKeys: Set<String>
    @State private var whole = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let k = whole ? Double(recipe.servings ?? 1) : 1
        let n = nutrition
        let total = max(1, n.protein * 4 + n.carbs * 4 + n.fat * 9)
        let parts = [(n.protein * 4 / total, Theme.accent), (n.carbs * 4 / total, Color(hex: 0xE08A5A)), (n.fat * 9 / total, Color(hex: 0x8FB6E0))]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let s = recipe.servings, s > 1 {
                        Picker("Cât arătăm", selection: $whole) {
                            Text("O porție").tag(false)
                            Text("Toată rețeta (\(s))").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    HStack(spacing: 24) {
                        ZStack {
                            Circle().stroke(Theme.surface2, lineWidth: 15)
                            ForEach(0..<3, id: \.self) { i in
                                let start = parts[..<i].reduce(0) { $0 + $1.0 }
                                Circle().trim(from: start, to: start + parts[i].0)
                                    .stroke(parts[i].1, lineWidth: 15)
                                    .rotationEffect(.degrees(-90))
                            }
                            VStack(spacing: 0) {
                                Text("\(Int((n.kcal * k).rounded()))").font(.ktSerif(.title, .regular))
                                Text("kcal").font(.kt(.caption, .bold)).foregroundStyle(Theme.muted)
                            }
                        }
                        .frame(width: 120, height: 120)
                        // Half of the ring's line is drawn outside its frame.
                        .padding(7.5)
                        VStack(alignment: .leading, spacing: 10) {
                            macro("Proteine", n.protein * k, parts[0].1)
                            macro("Carbohidrați", n.carbs * k, parts[1].1)
                            macro("Grăsimi", n.fat * k, parts[2].1)
                        }
                    }
                    HStack(spacing: 0) {
                        more("Fibre", n.fiber.map { $0 * k })
                        more("Zaharuri", n.sugar.map { $0 * k })
                        more("Sare", n.salt.map { $0 * k })
                    }
                    .padding(.vertical, 12)
                    .overlay(alignment: .top) { PageRule() }
                    .overlay(alignment: .bottom) { PageRule() }
                    SectionHeading(title: "Alergeni")
                    VStack(spacing: 0) {
                        ForEach(allergens, id: \.key) { a in
                            row(RecipeFactsText.label(a.key), a.from.joined(separator: ", "), "conține", clash: clashKeys.contains(a.key))
                        }
                        let absent = RecipeFactsText.euAllergens.filter { k in !allergens.contains { $0.key == k } }
                        if !absent.isEmpty {
                            row(absent.prefix(4).map(RecipeFactsText.label).joined(separator: ", ") + (absent.count > 4 ? " și încă \(absent.count - 4)" : ""),
                                "", "nu conține", clash: false, faint: true)
                        }
                    }
                    .padding(.top, -14)
                    Text("Estimate din ingrediente. La o alergie severă, verifică și eticheta produselor.")
                        .font(.ktFootnote).foregroundStyle(Theme.muted)
                }
                .padding(20)
            }
            .background { PaperBackground() }
            .navigationTitle("Valori nutriționale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Gata") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func macro(_ name: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(name).font(.ktCallout).foregroundStyle(Theme.text)
            Spacer()
            Text(RecipeFactsText.grams(value)).font(.ktBodyEmphasis).monospacedDigit().foregroundStyle(Theme.text)
        }
    }

    private func more(_ name: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.kt(.caption, .semibold)).foregroundStyle(Theme.muted)
            Text(RecipeFactsText.grams(value)).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ title: String, _ detail: String, _ state: String, clash: Bool, faint: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.ktCallout).foregroundStyle(clash ? RecipeFactsColor.clash : faint ? Theme.muted : Theme.text)
                if !detail.isEmpty { Text(detail).font(.ktCaption).foregroundStyle(Theme.muted) }
            }
            Spacer()
            Text(state).font(.kt(.subheadline, .bold))
                .foregroundStyle(faint ? Theme.muted : clash ? RecipeFactsColor.clash : Theme.text)
        }
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) { PageRule() }
    }
}
