import Foundation

/// The web app's text helpers for recipes, ported one to one: scaling an ingredient line to
/// other servings (src/lib/scale.ts), the timer hidden in a step (src/lib/cooking.ts), search
/// that finds "2 cepe" from "ceapa" (src/lib/format.ts) and the week's dates (src/lib/plan.ts).
enum RecipeText {
    // MARK: Formatting

    /// 45 → "45 min", 90 → "1 h 30", 120 → "2 h"
    static func formatMinutes(_ m: Int) -> String {
        if m < 60 { return "\(m) min" }
        let h = m / 60, rest = m % 60
        return rest > 0 ? "\(h) h \(rest)" : "\(h) h"
    }

    /// 702 → "11:42", 3725 → "1:02:05"
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    /// Lines that are headings ("Pentru sos:") rather than things to buy or tick.
    static func isHeading(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasSuffix(":")
    }

    // MARK: Scaling

    private static let fractions: [String: Double] = ["¼": 0.25, "½": 0.5, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3]
    private static let nice: [(Double, String)] = [(0.25, "¼"), (0.5, "½"), (0.75, "¾"), (1.0 / 3, "⅓"), (2.0 / 3, "⅔")]
    nonisolated(unsafe) private static let lead = try! NSRegularExpression(
        pattern: #"^\s*(?:(\d+)\s+(\d+)/(\d+)|(\d+)/(\d+)|(\d+(?:[.,]\d+)?)\s*([¼½¾⅓⅔])?|([¼½¾⅓⅔]))"#)
    nonisolated(unsafe) private static let range = try! NSRegularExpression(pattern: #"^\s*[-–]\s*(\d+(?:[.,]\d+)?)"#)
    nonisolated(unsafe) private static let word = try! NSRegularExpression(pattern: #"^(\s*)(\p{L}+)"#)
    nonisolated(unsafe) private static let size = try! NSRegularExpression(pattern: #"^(\s+)(mare|mari)\b"#)
    /// A word at the start that may be an amount ("o lingură", "două cepe"), with the word after it.
    nonisolated(unsafe) private static let wordLead = try! NSRegularExpression(pattern: #"^\s*(\p{L}+)(?=\s+(\p{L}+))"#)

    /// Amounts written as words. Not "un pic" or "o jumătate de", which are not scaled.
    private static let wordAmounts: [String: Double] = [
        "o": 1, "un": 1, "una": 1, "doi": 2, "două": 2, "trei": 3, "patru": 4, "cinci": 5, "șase": 6, "șapte": 7,
        "opt": 8, "nouă": 9, "zece": 10,
    ]
    private static let notAmounts: Set<String> = ["pic", "picuț", "sfert", "jumătate"]

    /// Lower case, with "ş"/"ţ" (cedilla, older keyboards) as "ș"/"ț".
    private static func ro(_ w: String) -> String {
        w.lowercased().replacingOccurrences(of: "ş", with: "ș").replacingOccurrences(of: "ţ", with: "ț")
    }

    private static let units: [(String, String)] = [
        ("cană", "căni"), ("ceașcă", "cești"), ("lingură", "linguri"), ("linguriță", "lingurițe"), ("pahar", "pahare"),
        ("legătură", "legături"), ("felie", "felii"), ("bucată", "bucăți"), ("cățel", "căței"), ("conservă", "conserve"),
        ("plic", "plicuri"), ("pachet", "pachete"), ("fir", "fire"), ("frunză", "frunze"), ("vârf", "vârfuri"),
        ("praf", "prafuri"), ("mână", "mâini"),
    ]
    /// Units counted whole: a range of them is rounded out to whole pieces ("2-3 căței" × ½ → "1-2 căței").
    private static let whole: Set<String> = ["cățel", "bucată", "felie", "conservă", "plic", "pachet", "fir", "frunză", "legătură"]
    private static let nouns: [(String, String)] = [
        ("ou", "ouă"), ("ceapă", "cepe"), ("morcov", "morcovi"), ("cartof", "cartofi"), ("roșie", "roșii"), ("lămâie", "lămâi"),
        ("măr", "mere"), ("pară", "pere"), ("dovlecel", "dovlecei"), ("castravete", "castraveți"), ("vânătă", "vinete"),
        ("portocală", "portocale"), ("banană", "banane"), ("gălbenuș", "gălbenușuri"), ("albuș", "albușuri"), ("piept", "piepți"),
    ]

    /// The groups of the first match at the start of `text` (nil where a group did not take part).
    private static func match(_ re: NSRegularExpression, _ text: String) -> (whole: String, groups: [String?])? {
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let groups = (1..<m.numberOfRanges).map { i -> String? in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        return (ns.substring(with: m.range), groups)
    }

    /// 1.5 → "1,5", 2.0 → "2", like JavaScript's String(n) with a Romanian comma.
    private static func decimal(_ n: Double) -> String {
        n == n.rounded() ? String(Int(n)) : String(n).replacingOccurrences(of: ".", with: ",")
    }

    private static func number(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

    /// The amount at the start of a line; `max` is the upper end of a range like "2-3".
    static func parseQuantity(_ line: String) -> (value: Double, max: Double?, rest: String)? {
        guard let m = match(lead, line), !m.whole.trimmingCharacters(in: .whitespaces).isEmpty else { return wordQuantity(line) }
        let g = m.groups
        let value: Double
        if let a = g[0], let b = g[1], let c = g[2] { value = number(a) + number(b) / number(c) }
        else if let a = g[3], let b = g[4] { value = number(a) / number(b) }
        else if let a = g[5] { value = number(a) + (g[6].flatMap { fractions[$0] } ?? 0) }
        else if let f = g[7] { value = fractions[f] ?? 0 }
        else { return nil }
        guard value > 0, value.isFinite else { return nil }
        let rest = String(line.dropFirst(m.whole.count))
        guard let r = match(range, rest), let top = r.groups[0] else { return (value, nil, rest) }
        let max = number(top)
        // "3-2" is not an amount we understand (a code, a date): leave the line as it is.
        return max > value ? (value, max, String(rest.dropFirst(r.whole.count))) : nil
    }

    /// "o lingură zahăr" → 1 and " lingură zahăr".
    private static func wordQuantity(_ line: String) -> (value: Double, max: Double?, rest: String)? {
        guard let m = match(wordLead, line), let w = m.groups[0], let next = m.groups[1],
              let value = wordAmounts[ro(w)], !notAmounts.contains(ro(next)) else { return nil }
        return (value, nil, String(line.dropFirst(m.whole.count)))
    }

    static func formatQuantity(_ amount: Double) -> String {
        if amount >= 10 { return String(Int(amount.rounded())) }
        let n = max(0.25, amount)
        var whole = Int(n.rounded(.down))
        var best: (Double, String) = (0, "")
        for c in [(0.0, ""), (1.0, "")] + nice where abs(n - Double(whole) - c.0) < abs(n - Double(whole) - best.0) { best = c }
        if best.0 == 1 { whole += 1; best = (0, "") }
        if best.1.isEmpty { return String(max(whole, 1)) }
        return whole > 0 ? "\(whole) \(best.1)" : best.1
    }

    /// "3 cană" → "3 căni", "1 ouă" → "1 ou", "1 ½ lingură" → "1 ½ linguri"; "1000 g" → "1 kg", "1500 ml" → "1,5 l".
    private static func tidyUnit(_ amount: Double, _ rest: String) -> (amount: String?, rest: String) {
        guard let m = match(word, rest), let space = m.groups[0], let w = m.groups[1] else { return (nil, rest) }
        let after = String(rest.dropFirst(m.whole.count))
        let lower = ro(w)
        if (lower == "g" || lower == "ml") && amount >= 1000 {
            let big = (amount / 1000 * 100).rounded() / 100
            return (decimal(big), "\(space)\(lower == "g" ? "kg" : "l")\(after)")
        }
        for (one, many) in units where lower == one || lower == many {
            let want = amount > 1 ? many : one
            return (nil, "\(space)\(want)\(after)")
        }
        for (one, many) in nouns where lower == one || lower == many {
            let plural = amount > 1
            var tail = after
            if let s = match(size, after), let gap = s.groups[0] {
                tail = "\(gap)\(plural ? "mari" : "mare")\(after.dropFirst(s.whole.count))"
            }
            return (nil, "\(space)\(plural ? many : one)\(tail)")
        }
        return (nil, rest)
    }

    /// Whether the line's unit (or the thing itself, "ou", "ceapă") is counted in whole pieces.
    private static func countedWhole(_ rest: String) -> Bool {
        guard let m = match(word, rest), let w = m.groups[1] else { return false }
        let lower = ro(w)
        return units.contains { whole.contains($0.0) && (lower == $0.0 || lower == $0.1) }
            || nouns.contains { lower == $0.0 || lower == $0.1 }
    }

    /// "500 g carne" × 1.5 → "750 g carne"
    static func scaleIngredient(_ line: String, factor: Double) -> String {
        guard factor != 1, let q = parseQuantity(line) else { return line }
        var rest = q.rest.hasPrefix(" ") || q.rest.isEmpty ? q.rest : " " + q.rest
        var lo = q.value * factor
        var hi = q.max.map { $0 * factor }
        if let top = hi, countedWhole(rest) {
            lo = max(1, (lo + 1e-9).rounded(.down))
            let up = max(lo, (top - 1e-9).rounded(.up))
            hi = up == lo ? nil : up
        }
        let t = tidyUnit(hi ?? lo, rest)
        rest = t.rest
        if let amount = t.amount {
            if hi == nil { return amount + rest }
            return decimal((lo / 10).rounded() / 100) + "-" + amount + rest
        }
        let amount = hi.map { "\(formatQuantity(lo))-\(formatQuantity($0))" } ?? formatQuantity(lo)
        return amount + rest
    }

    // MARK: Timers in steps

    private static let wordNumbers: [String: Double] = [
        "o": 1, "un": 1, "una": 1, "doua": 2, "doi": 2, "trei": 3, "patru": 4, "cinci": 5, "sase": 6, "sapte": 7, "opt": 8,
        "noua": 9, "zece": 10, "cincisprezece": 15, "douazeci": 20, "treizeci": 30, "patruzeci": 40,
    ]
    nonisolated(unsafe) private static let duration = try! NSRegularExpression(
        pattern: #"(\d+(?:[.,]\d+)?|[a-z]+)(?:\s*(?:-|–|sau)\s*(\d+(?:[.,]\d+)?))?\s*(?:de\s+)?(ore|ora|h|minute|minut|min|secunde|secunda|sec)\b"#)

    /// Total seconds of the durations mentioned in a step, or 0. Ranges use the upper bound.
    static func detectDuration(_ text: String) -> Int {
        let t = norm(text)
        if t.contains("jumatate de ora") { return 1800 }
        let ns = t as NSString
        var total = 0.0
        for m in duration.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
            let first = ns.substring(with: m.range(at: 1))
            let raw = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : first
            let n = raw.first?.isNumber == true ? number(raw) : (wordNumbers[raw] ?? 0)
            guard n > 0 else { continue }
            let unit = ns.substring(with: m.range(at: 3))
            let seconds: Double = ["ore", "ora", "h"].contains(unit) ? 3600 : ["secunde", "secunda", "sec"].contains(unit) ? 1 : 60
            total += n * seconds
        }
        return Int(total.rounded())
    }

    // MARK: Search

    /// Lowercase without diacritics: "Ciorbă" → "ciorba".
    static func norm(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "ro")).lowercased()
    }

    private static let endings = ["urilor", "elor", "ilor", "ului", "urile", "uri", "ele", "lor", "ul", "le", "ii", "i", "e", "a", "u"]

    /// A rough Romanian stem, so "ceapă" and "cepe" both become "cep".
    static func stem(_ word: String) -> String {
        var s = String(norm(word).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        for e in endings where s.hasSuffix(e) && s.count - e.count >= 2 {
            s = String(s.dropLast(e.count))
            break
        }
        return s.replacingOccurrences(of: "ea", with: "e").replacingOccurrences(of: "oa", with: "o").replacingOccurrences(of: "a", with: "e")
    }

    /// The text's word is the query's word, or starts with it ("cart" finds "cartofi"). Not the
    /// other way round: then the short "care" (stem "cer") matched the query "cartofi" ("certof").
    private static func sameWord(text: String, query: String) -> Bool {
        text == query || (query.count >= 3 && text.hasPrefix(query))
    }

    /// True when every word of the query is in the text, as typed or as another form of it.
    static func matches(_ text: String, query: String) -> Bool {
        let words = norm(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return true }
        let t = norm(text)
        let stems = t.split { !$0.isLetter && !$0.isNumber }.map { stem(String($0)) }
        return words.allSatisfy { w in t.contains(w) || stems.contains { sameWord(text: $0, query: stem(w)) } }
    }

    // MARK: Days

    /// "2026-11-11", the local day.
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Monday to Sunday of the week `date` is in.
    static func weekDays(of date: Date, calendar: Calendar = .current) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day) // 1 = Sunday
        let monday = calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: day) ?? day
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
    }

    /// "azi", "ieri", "acum 5 zile", "acum 3 săptămâni", "acum 2 luni", "acum un an" (recipeLog.ts).
    static func since(_ dayKey: String, now: Date = Date(), calendar: Calendar = .current) -> String {
        let parts = dayKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let then = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return "" }
        let days = Int((calendar.startOfDay(for: now).timeIntervalSince(then) / 86400).rounded())
        if days <= 0 { return "azi" }
        if days == 1 { return "ieri" }
        if days < 7 { return "acum \(days) zile" }
        let weeks = Int((Double(days) / 7).rounded())
        if days < 30 { return weeks == 1 ? "acum o săptămână" : "acum \(weeks) săptămâni" }
        let months = Int((Double(days) / 30).rounded())
        if days < 365 { return months == 1 ? "acum o lună" : "acum \(months) luni" }
        let years = Int((Double(days) / 365).rounded())
        return years == 1 ? "acum un an" : "acum \(years) ani"
    }

    /// L, Ma, Mi, J, V, S, D (Monday first).
    static let dayLetters = ["L", "Ma", "Mi", "J", "V", "S", "D"]

    /// "Luni", "Marți"…, for the day menus.
    static func dayName(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "EEEE"
        let s = f.string(from: date)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}

// MARK: Cooking mode

/// Which ingredients a step is about (the web's ingredientsForStep in src/lib/cooking.ts).
extension RecipeText {
    /// Amounts, containers and sizes: never what an ingredient is called.
    private static let stopWords: Set<String> = Set("""
        de cu si la din pentru sau al ale in mare mari mic mica mici mediu medie medii proaspat proaspata proaspete tocat tocata tocate \
        ras rasa copt copti coapta coapte dupa gust buc bucati bucata g gr kg ml l lg lgt lingura linguri lingurita lingurite cana cani pahar pahare \
        praf varf mana catel catei felie felii pachet plic plicuri legatura legaturi buchet conserva conserve cutie borcan litru litri \
        fir fire frunza frunze foaie foie cub cuburi cubulete rondele radacina suc zeama esenta extract aprox circa cca
        """.split(separator: " ").map(String.init))

    /// Cuts and shapes: the step may name them or what they are made of ("piept de pui": pieptul, puiul).
    private static let pieces: Set<String> = ["piept", "pulp", "file", "fileur", "muschi", "cotlet", "carn", "fulg"]

    /// One key for all the forms of words whose endings do not simply come off.
    private static let wordForms: [String: String] = {
        let forms: [String: [String]] = [
            "ou": ["ou", "oul", "oului", "oua", "ouale", "oualor"],
            "mar": ["mar", "marul", "mere", "merele", "merelor"],
            "para": ["para", "pere", "perele", "perelor"],
            "varz": ["verze", "verzei", "verzele"],
            "vanat": ["vinete", "vinetele", "vinetei"],
            "dovlecel": ["dovlecel", "dovlecelul", "dovlecei", "dovleceii", "dovleceilor"],
        ]
        var map: [String: String] = [:]
        for (key, words) in forms { for w in words { map[w] = key } }
        for key in ["ardei", "ulei", "usturoi"] {
            for end in ["", "i", "ul", "ului", "le", "lor", "uri"] { map[key + end] = key }
        }
        return map
    }()
    private static let nounEndings = ["urilor", "urile", "ului", "elor", "ilor", "uri", "lor", "ul", "le", "ua", "ea", "a", "e", "i", "o", "u"]

    /// All forms of a noun land on one key: "ceapă", "cepe" and "cepele" on "cep".
    private static func wordKey(_ word: String) -> String {
        if let form = wordForms[word] { return form }
        var w = word
        while let end = nounEndings.first(where: { w.hasSuffix($0) && w.count - $0.count >= 3 }) {
            w = String(w.dropLast(end.count))
        }
        // "apă" and "ape" are too short for the rule above.
        if w.count == 3, w.hasSuffix("a") || w.hasSuffix("e") { w = String(w.dropLast()) }
        return w.replacingOccurrences(of: "ea", with: "e").replacingOccurrences(of: "oa", with: "o")
    }

    /// In a step, "peste" is not "pește", "pui" (you put) is not a chicken and "nu mai e roșie" is not a tomato.
    private static func hasOtherMeaning(_ word: String, after before: String) -> Bool {
        switch word {
        case "peste": return true
        case "pui": return before != "de" && before != "cu"
        case "rosie": return before != "o"
        default: return false
        }
    }

    /// The words that can name an ingredient, as keys. "Praf de copt" counts as one word, so the
    /// "copt" of "hârtie de copt" is not baking powder.
    private static func nameKeys(_ text: String, isStep: Bool) -> [String] {
        let fish = text.replacingOccurrences(of: "pe[șş]te", with: "pestele", options: [.regularExpression, .caseInsensitive])
        let plain = norm(fish)
            .replacingOccurrences(of: #"\bpraf(ul|ului|uri)? de copt\b"#, with: "prafdecopt", options: .regularExpression)
            .replacingOccurrences(of: #"\b(hartie|hartia|hartiei|foaie|foaia|tava|tavi) de copt\b"#, with: " ", options: .regularExpression)
        let words = plain.split { !("a"..."z").contains($0) }.map(String.init)
        var keys: [String] = []
        for (i, w) in words.enumerated() where w.count >= 2 && !stopWords.contains(w) {
            let before = i > 0 ? words[i - 1] : ""
            if isStep && hasOtherMeaning(w, after: before) { continue }
            keys.append(wordKey(w))
        }
        return keys
    }

    private struct IngredientName {
        let heads: [String]
        let detail: String?
    }

    /// What an ingredient line is called: "1 plic zahăr vanilat" → zahăr, with the detail vanilat.
    private static func ingredientNames(_ line: String) -> [IngredientName] {
        if isHeading(line) { return [] }
        let amount = parseQuantity(line)
        let text = (amount?.rest ?? line).replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
        // "sare și piper", "sare, piper" name two things; after an amount the rest only describes ("2 cepe, tăiate").
        let named = amount == nil ? text : String(text.prefix { $0 != "," })
        let separator = amount == nil ? #",|/|\s(?:și|şi|si|sau)\s"# : #"\ssau\s"#
        let parts = named.replacingOccurrences(of: separator, with: "\n", options: [.regularExpression, .caseInsensitive])
            .split(separator: "\n").map(String.init)
        return parts.compactMap { part -> IngredientName? in
            let keys = nameKeys(part, isStep: false)
            guard let head = keys.first else { return nil }
            let next = keys.count > 1 ? keys[1] : nil
            if let next, pieces.contains(head) { return IngredientName(heads: [head, next], detail: nil) }
            return IngredientName(heads: [head], detail: next)
        }
    }

    /// Ingredient lines that a step mentions, in any form of the word ("ceapa" finds "2 cepe mari").
    static func ingredientsForStep(_ step: String, _ ingredients: [String]) -> [String] {
        let words = nameKeys(step, isStep: true)
        let names = ingredients.map { ingredientNames($0) }
        var found: Set<Int> = []
        for (at, word) in words.enumerated() {
            var lines: [(line: Int, detail: String?)] = []
            for (line, xs) in names.enumerated() {
                for name in xs where name.heads.contains(word) { lines.append((line: line, detail: name.detail)) }
            }
            // With both "zahăr" and "zahăr vanilat" on the list, each mention goes to the one it names.
            let next = at + 1 < words.count ? words[at + 1] : nil
            let exact = lines.filter { $0.detail != nil && $0.detail == next }
            let bare = lines.filter { $0.detail == nil }
            let chosen = !exact.isEmpty ? exact : !bare.isEmpty ? bare : lines
            for x in chosen { found.insert(x.line) }
        }
        return ingredients.enumerated().filter { found.contains($0.offset) }.map(\.element)
    }

    /// What a line is called, without its amount: the key that survives "300 g făină" → "350 g făină".
    private static func lineName(_ line: String) -> String {
        let text = (parseQuantity(line)?.rest ?? line).replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
        return nameKeys(text, isStep: false).joined(separator: " ")
    }

    /// The lines picked by hand for a step that the recipe still has, also when their amount changed since.
    private static func pickedLines(_ picked: [String], _ ingredients: [String]) -> [String] {
        let moved = Set(picked.filter { !ingredients.contains($0) }.map { lineName($0) }.filter { !$0.isEmpty })
        return ingredients.filter { picked.contains($0) || moved.contains(lineName($0)) }
    }

    /// A step's ingredients: the ones picked in the editor, else the ones its text mentions.
    static func stepLines(_ step: String, _ ingredients: [String], picked: [String]?) -> [String] {
        guard let picked else { return ingredientsForStep(step, ingredients) }
        return pickedLines(picked, ingredients)
    }

    /// One entry of `Recipe.stepIngredients`: "" = found from the text, else a JSON list of lines.
    static func parsePicked(_ entry: String) -> [String]? {
        guard !entry.isEmpty else { return nil }
        return try? JSONDecoder().decode([String].self, from: Data(entry.utf8))
    }

    /// The entry to save; "" when the pick is what the text gives anyway.
    static func formatPicked(_ step: String, _ ingredients: [String], picked: [String]?) -> String {
        guard let picked else { return "" }
        let lines = pickedLines(picked, ingredients)
        if lines == ingredientsForStep(step, ingredients) { return "" }
        guard let data = try? JSONEncoder().encode(lines) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private static let unitWords: Set<String> = Set("""
        g gr kg ml l lg lgt litru litri lingura linguri lingurita lingurite cana cani pahar pahare catel catei felie felii \
        buc bucata bucati plic plicuri pachet pachete legatura legaturi conserva conserve fir fire varf
        """.split(separator: " ").map(String.init))

    /// The short name on a label: "10 g praf de copt" → "praf de copt", "2 cepe mari, tocate" → "cepe mari".
    static func shortIngredient(_ line: String) -> String {
        let amount = parseQuantity(line)
        var text = (amount?.rest ?? line)
            .replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+după gust\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        if amount != nil { text = String(text.prefix { $0 != "," }) }
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        if amount != nil, words.count > 1, let firstWord = words.first, let lastWord = words.last {
            let first = norm(firstWord).replacingOccurrences(of: ".", with: "")
            // "praf de sare" is an amount of salt, "praf de copt" is a thing.
            let isUnit = unitWords.contains(first) || (first == "praf" && norm(lastWord) != "copt")
            if isUnit { words.removeFirst(words[1] == "de" && words.count > 2 ? 2 : 1) }
        }
        return words.isEmpty ? line.trimmingCharacters(in: .whitespaces) : words.joined(separator: " ")
    }
}
