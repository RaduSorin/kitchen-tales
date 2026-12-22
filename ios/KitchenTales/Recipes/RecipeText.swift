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

    /// Display only. Preserve the scaled line verbatim for speech, sharing and shopping.
    static func ingredientColumns(_ line: String) -> (name: String, amount: String?) {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback: (String, String?) = (text, nil)
        guard let q = parseQuantity(text) else {
            let suffix = " după gust"
            if ro(text).hasSuffix(suffix), text.count > suffix.count {
                return (String(text.dropLast(suffix.count)), String(text.suffix(suffix.count - 1)))
            }
            return fallback
        }
        let count = text.count - q.rest.count
        var amount = String(text.prefix(count)).trimmingCharacters(in: .whitespaces)
        var name = q.rest.trimmingCharacters(in: .whitespaces)
        guard let token = name.split(whereSeparator: \.isWhitespace).first, token.first?.isLetter == true else {
            return fallback
        }
        let unit = ro(String(token)).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if ["mg", "g", "gr", "kg", "ml", "cl", "dl", "l", "buc", "litru", "litri", "grame"].contains(unit)
            || units.contains(where: { $0.0 == unit || $0.1 == unit }) {
            amount += " " + String(token)
            name = String(name.dropFirst(token.count)).trimmingCharacters(in: .whitespaces)
            if ro(name).hasPrefix("de ") { name = String(name.dropFirst(3)).trimmingCharacters(in: .whitespaces) }
        } else if q.rest.first?.isWhitespace != true && text.prefix(count).last?.isWhitespace != true {
            // Unknown suffix attached to a number, e.g. "2x400g".
            return fallback
        }
        guard !name.isEmpty else { return fallback }
        return (name, amount)
    }

    static func servingFactor(base: Int?, selected: Int?) -> Double {
        guard let base, let selected, base > 0, selected > 0 else { return 1 }
        return Double(selected) / Double(base)
    }

    static func shoppingIngredients(_ lines: [String], excluding: Set<Int> = []) -> [String] {
        lines.enumerated().compactMap { index, line in
            let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !excluding.contains(index), !text.isEmpty, !isHeading(text) else { return nil }
            return text
        }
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

    static func shoppingDays(from date: Date, calendar: Calendar = .current) -> [Date] {
        let start = calendar.startOfDay(for: date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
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

/// Which ingredients and appliances a step is about (the web's recipeMarks in src/lib/cooking.ts).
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

    private struct Token {
        let word: String
        let range: NSRange
    }

    /// Text without diacritics and capitals, with where each of its UTF-16 units sits in the original.
    private struct PlainText {
        let text: String
        let at: [Int]

        init(_ original: String) {
            var plain = ""
            var at: [Int] = []
            var offset = 0
            for ch in original {
                let one = String(ch)
                let n = ch.isASCII ? one.lowercased() : RecipeText.norm(one)
                for _ in n.utf16 { at.append(offset) }
                plain += n
                offset += one.utf16.count
            }
            at.append(offset)
            text = plain
            self.at = at
        }

        /// A range of the plain text, in the original.
        func original(_ r: NSRange) -> NSRange {
            NSRange(location: at[r.location], length: at[r.location + r.length] - at[r.location])
        }

        func matches(_ regex: NSRegularExpression) -> [NSRange] {
            regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)).map(\.range)
        }
    }

    private static func pattern(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }

    /// "Praf de copt" is one word, so the "copt" of "hârtie de copt" is not baking powder.
    nonisolated(unsafe) private static let token = pattern(
        #"\bpraf(?:ul|ului|uri)? de copt\b|\b(?:hartie|hartia|hartiei|foaie|foaia|tava|tavi) de copt\b|[a-z]+"#)

    private static func tokens(_ text: String) -> [Token] {
        let plain = PlainText(text)
        let ns = plain.text as NSString
        var out: [Token] = []
        for r in plain.matches(token) {
            var word = ns.substring(with: r)
            let range = plain.original(r)
            if word.hasSuffix(" de copt") {
                if !word.hasPrefix("praf") { continue }
                word = "prafdecopt"
            } else if word == "peste" {
                let said = (text as NSString).substring(with: range).lowercased().precomposedStringWithCanonicalMapping
                if said == "pește" || said == "peşte" { word = "pestele" }
            }
            out.append(Token(word: word, range: range))
        }
        return out
    }

    private static func canName(_ word: String) -> Bool { word.count >= 2 && !stopWords.contains(word) }

    /// The words of an ingredient line that can name it, as keys.
    private static func nameKeys(_ text: String) -> [String] {
        tokens(text).filter { canName($0.word) }.map { wordKey($0.word) }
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
            let keys = nameKeys(part)
            guard let head = keys.first else { return nil }
            let next = keys.count > 1 ? keys[1] : nil
            if let next, pieces.contains(head) { return IngredientName(heads: [head, next], detail: nil) }
            return IngredientName(heads: [head], detail: next)
        }
    }

    /// Small words inside a name: "coaja de lămâie" is one mark when the line is "coaja unei lămâi".
    private static let joiners: Set<String> = ["de", "cu", "din", "la", "unei", "unui"]

    private struct RecipeNames {
        let names: [[IngredientName]]
        let keys: [Set<String>]

        init(_ ingredients: [String]) {
            names = ingredients.map { RecipeText.ingredientNames($0) }
            keys = ingredients.map { RecipeText.isHeading($0) ? [] : Set(RecipeText.nameKeys($0)) }
        }
    }

    /// The ingredients a step names by word.
    private static func namedMarks(_ step: String, _ ingredients: [String], _ recipe: RecipeNames) -> [StepMark] {
        let all = tokens(step)
        let ns = step as NSString
        var words: [(index: Int, key: String)] = []
        for (i, t) in all.enumerated() where canName(t.word) {
            if hasOtherMeaning(t.word, after: i > 0 ? all[i - 1].word : "") { continue }
            words.append((index: i, key: wordKey(t.word)))
        }
        var marks: [StepMark] = []
        var covered = -1
        for (at, word) in words.enumerated() where word.index > covered {
            var hits: [(line: Int, detail: String?)] = []
            for (line, xs) in recipe.names.enumerated() {
                for name in xs where name.heads.contains(word.key) { hits.append((line: line, detail: name.detail)) }
            }
            // With both "zahăr" and "zahăr vanilat" on the list, each mention goes to the one it names.
            let nextKey: String? = at + 1 < words.count ? words[at + 1].key : nil
            let exact = hits.filter { $0.detail != nil && $0.detail == nextKey }
            let bare = hits.filter { $0.detail == nil }
            let chosen = !exact.isEmpty ? exact : !bare.isEmpty ? bare : hits
            let found = Set(chosen.map { $0.line })
            if found.isEmpty { continue }
            // The mark takes in the rest of the name, when it follows without a comma.
            var last = word.index
            var k = word.index + 1
            while k < all.count {
                let from = NSMaxRange(all[k - 1].range)
                let gap = ns.substring(with: NSRange(location: from, length: all[k].range.location - from))
                if gap.isEmpty || !gap.allSatisfy({ $0.isWhitespace }) { break }
                let key = wordKey(all[k].word)
                if found.contains(where: { recipe.keys[$0].contains(key) }) { last = k } else if !joiners.contains(all[k].word) { break }
                k += 1
            }
            covered = last
            let start = all[word.index].range.location
            let lines = ingredients.enumerated().filter { found.contains($0.offset) }.map(\.element)
            marks.append(StepMark(range: NSRange(location: start, length: NSMaxRange(all[last].range) - start), lines: lines))
        }
        return marks
    }

    /// Appliances a step can need: linked like an ingredient, by these names.
    static let stepTools = ["cuptor", "Thermomix"]

    /// "Selectează funcția Aluat", "10 sec./viteză 10" and "Varoma" are only said of a Thermomix.
    nonisolated(unsafe) private static let thermomix = pattern(
        #"\bthermomix\w*|\btm ?[567]\b|\bvaroma\b|\b(?:functi[ae]|modul|programul|butonul)\s+(?:de\s+)?aluat\b|\bselect\w*\s+aluat\b|\baluat\s*/\s*\d+"#)
    nonisolated(unsafe) private static let speed = pattern(#"\bvitez[ae]\s+\d+(?:[.,]\d+)?"#)
    /// "Scoate din cuptor" no longer needs it.
    nonisolated(unsafe) private static let oven = pattern(#"(?<!\bdin )\bcuptor(?:ul|ului)?\b(?!\s+cu\s+microunde)"#)
    /// "Toate celelalte ingrediente": what no step names; "toate ingredientele": also what earlier steps name.
    nonisolated(unsafe) private static let restPhrase = pattern(
        #"\b(?:toate\s+)?(?:restul|celelalte)\s+(?:de\s+)?ingredient(?:e|ele|elor)\b|\bingredientele\s+ramase\b"#)
    nonisolated(unsafe) private static let everyPhrase = pattern(
        #"\btoate\s+ingredientele\b(?!\s+(?:pentru|din|de|uscate|lichide|umede|solide)\b)"#)

    /// The appliances a step's words stand for.
    private static func toolMarks(_ plain: PlainText) -> [StepMark] {
        var marks: [StepMark] = plain.matches(thermomix).map { StepMark(range: plain.original($0), lines: ["Thermomix"]) }
        // A hand mixer has numbered speeds too.
        if !plain.text.contains("mixer") {
            marks += plain.matches(speed).map { StepMark(range: plain.original($0), lines: ["Thermomix"]) }
        }
        marks += plain.matches(oven).map { StepMark(range: plain.original($0), lines: ["cuptor"]) }
        return marks
    }

    /// Where a step says the word, in any capitals and with or without diacritics.
    private static func places(of word: String, in plain: PlainText) -> [NSRange] {
        let w = PlainText(word).text
        guard !w.isEmpty else { return [] }
        let regex = pattern("(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: w) + "(?![a-z0-9])")
        return plain.matches(regex).map { plain.original($0) }
    }

    /// What a line is called, without its amount: the key that survives "300 g făină" → "350 g făină".
    private static func lineName(_ line: String) -> String {
        let text = (parseQuantity(line)?.rest ?? line).replacingOccurrences(of: #"\(.*?\)"#, with: " ", options: .regularExpression)
        return nameKeys(text).joined(separator: " ")
    }

    /// The linked lines that the recipe still has, also when their amount changed since.
    private static func currentLines(_ linked: [String], _ ingredients: [String]) -> [String] {
        let moved = Set(linked.filter { !ingredients.contains($0) }.map { lineName($0) }.filter { !$0.isEmpty })
        return ingredients.filter { linked.contains($0) || (!moved.isEmpty && moved.contains(lineName($0))) }
    }

    private static func isFree(_ range: NSRange, _ marks: [StepMark]) -> Bool {
        !marks.contains { NSIntersectionRange($0.range, range).length > 0 }
    }

    private static func handMarks(_ links: [StepLink], _ plain: PlainText, _ ingredients: [String]) -> [StepMark] {
        var marks: [StepMark] = []
        // The newest link wins where two overlap.
        for link in links.reversed() {
            let lines = currentLines(link.lines, ingredients + stepTools)
            // Its ingredient left the recipe: back to what the text says.
            if !link.lines.isEmpty && lines.isEmpty { continue }
            for r in places(of: link.word, in: plain) where isFree(r, marks) { marks.append(StepMark(range: r, lines: lines)) }
        }
        return marks
    }

    /// The marks of every step: words linked by hand first, then what is found in the text.
    static func recipeMarks(_ steps: [String], _ ingredients: [String], links: [[StepLink]] = []) -> [[StepMark]] {
        let recipe = RecipeNames(ingredients)
        let plain = steps.map { PlainText($0) }
        var named: [[StepMark]] = []
        for (i, step) in steps.enumerated() {
            let hand = handMarks(links.indices.contains(i) ? links[i] : [], plain[i], ingredients)
            named.append(hand + namedMarks(step, ingredients, recipe).filter { isFree($0.range, hand) })
        }
        func group(_ regex: NSRegularExpression, _ i: Int, without others: [[StepMark]]) -> [StepMark] {
            let found = plain[i].matches(regex)
            if found.isEmpty { return [] }
            let taken = Set(others.flatMap { $0 }.flatMap { $0.lines })
            let lines = ingredients.filter { !isHeading($0) && !taken.contains($0) }
            return found.map { StepMark(range: plain[i].original($0), lines: lines) }
        }
        return steps.indices.map { i in
            let later = Array(named[(i + 1)...])
            let extra = toolMarks(plain[i]) + group(restPhrase, i, without: named) + group(everyPhrase, i, without: later)
            let marks = named[i] + extra.filter { isFree($0.range, named[i]) }
            return marks.filter { !$0.lines.isEmpty }.sorted { $0.range.location < $1.range.location }
        }
    }

    /// The ingredient lines a step needs, in the recipe's order.
    static func markedLines(_ marks: [StepMark], _ ingredients: [String]) -> [String] {
        ingredients.filter { line in marks.contains { $0.lines.contains(line) } }
    }

    /// The appliances a step needs.
    static func markedTools(_ marks: [StepMark]) -> [String] { markedLines(marks, stepTools) }

    /// Ties a word of a step to these lines, in place of what it was tied to.
    static func withLink(_ links: [StepLink], _ word: String, _ lines: [String]) -> [StepLink] {
        links.filter { norm($0.word) != norm(word) } + [StepLink(word: word, lines: lines)]
    }

    /// One entry of `Recipe.stepIngredients`: "" = all found from the text, else a JSON list of links.
    static func parseLinks(_ entry: String) -> [StepLink] {
        guard !entry.isEmpty else { return [] }
        return (try? JSONDecoder().decode([StepLink].self, from: Data(entry.utf8))) ?? []
    }

    /// The entry to save: only the links whose word the step still says.
    static func formatLinks(_ step: String, _ links: [StepLink]) -> String {
        let plain = PlainText(step)
        let kept = links.filter { !places(of: $0.word, in: plain).isEmpty }
        guard !kept.isEmpty, let data = try? JSONEncoder().encode(kept) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The whole words a selection touches, or nil when it isn't a short piece of one line.
    static func words(in text: String, _ selection: NSRange) -> NSRange? {
        guard selection.length > 0, let range = Range(selection, in: text) else { return nil }
        var from = range.lowerBound
        var to = range.upperBound
        func isWord(_ i: String.Index) -> Bool { text[i].isLetter || text[i].isNumber }
        while from < to, !isWord(from) { from = text.index(after: from) }
        while to > from, !isWord(text.index(before: to)) { to = text.index(before: to) }
        if from == to { return nil }
        while from > text.startIndex, isWord(text.index(before: from)) { from = text.index(before: from) }
        while to < text.endIndex, isWord(to) { to = text.index(after: to) }
        let words = text[from..<to]
        return words.count > 60 || words.contains(where: \.isNewline) ? nil : NSRange(from..<to, in: text)
    }

    /// A phrase like "toate celelalte ingrediente" can stand for several lines; a plain word stands for one.
    static func standsForMany(_ word: String) -> Bool { norm(word).contains("ingredient") }
}

/// A word (or a few) of a step tied by hand to ingredient lines or appliances; no lines: it stands
/// for nothing. It holds wherever the step says the word, so it survives editing the rest.
struct StepLink: Codable, Equatable {
    var word: String
    var lines: [String]
}

/// A piece of a step's text (in UTF-16 units) that stands for these ingredient lines or appliances.
struct StepMark: Equatable {
    var range: NSRange
    var lines: [String]
}
