import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A recipe as the notebook prints it: the recipe, what the family remembers about it and its photo.
struct CookbookEntry: Sendable {
    let recipe: Recipe
    var favorite = false
    /// How many times the family cooked it.
    var cooked = 0
    /// Notes written after cooking, newest last.
    var notes: [CookNote] = []
    /// A JPEG from `Cookbook.photo`.
    var photo: Data?

    var category: String { Cookbook.category(recipe) }
}

/// The family notebook as a PDF, the same book the web app makes (src/lib/cookbook/pdf.ts): a cover,
/// the contents by category with links, then each recipe in two columns. Change both together.
struct Cookbook: Sendable {
    let entries: [CookbookEntry]
    let authors: String
    let evening: Bool
    let a4: Bool
    var date = Date()

    struct Group: Sendable {
        let category: String
        let entries: [CookbookEntry]
    }

    enum Failure: LocalizedError {
        case noFile
        var errorDescription: String? { "Fișierul nu a putut fi scris pe telefon." }
    }

    private static let other = "Altele"
    /// The editor's suggested categories, in the order the book uses.
    private static let order = ["Ciorbe și supe", "Feluri principale", "Garnituri", "Salate", "Deserturi", "Mic dejun", "Pentru copii"]

    static func category(_ recipe: Recipe) -> String {
        let name = recipe.category.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? other : name
    }

    static func before(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [], range: nil, locale: Locale(identifier: "ro")) == .orderedAscending
    }

    /// Recipes by category: the editor's categories first, then the others alphabetically, "Altele" last.
    static func groups(_ entries: [CookbookEntry]) -> [Group] {
        func rank(_ name: String) -> Int {
            if name == other { return order.count + 1 }
            return order.firstIndex(of: name) ?? order.count
        }
        let byName = Dictionary(grouping: entries, by: \.category)
        let names = byName.keys.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            return ra == rb ? before(a, b) : ra < rb
        }
        return names.map { name in
            let items = (byName[name] ?? []).sorted { before($0.recipe.title, $1.recipe.title) }
            return Group(category: name, entries: items)
        }
    }

    /// A rough page count and size in MB, shown before anything is made.
    static func estimate(_ recipes: [Recipe], photos: Bool, a4: Bool) -> (pages: Int, megabytes: Double) {
        let withPhoto = photos ? recipes.filter(\.hasPhoto).count : 0
        let maxLines = a4 ? 14 : 10
        let maxText = a4 ? 700 : 450
        let long = recipes.filter { recipe in
            recipe.ingredients.count > maxLines || recipe.steps.joined(separator: " ").count > maxText
        }.count
        let perPage = a4 ? 28 : 20
        let contents = max(1, (recipes.count + 8 + perPage - 1) / perPage)
        let size = 0.25 + Double(withPhoto) * 0.2
        return (1 + contents + recipes.count + long, size < 1 ? (size * 10).rounded() / 10 : size.rounded())
    }

    /// The photo as an upright JPEG at most 1400 pixels wide or tall, so the PDF stays small enough to send.
    static func photo(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1400
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(target) ? out as Data : nil
    }

    /// Writes the book and returns its number of pages. Safe off the main thread.
    func write(to url: URL) throws -> Int {
        let layout = CookbookLayout(self)
        layout.build()
        var media = layout.media
        let info: [CFString: Any] = [
            kCGPDFContextTitle: "Rețetele noastre",
            kCGPDFContextAuthor: authors,
            kCGPDFContextCreator: "Bucătăria cu povești"
        ]
        guard let cg = CGContext(url as CFURL, mediaBox: &media, info as CFDictionary) else { throw Failure.noFile }
        for page in layout.pages {
            cg.beginPDFPage(nil)
            for step in page.steps {
                cg.saveGState()
                step(cg)
                cg.restoreGState()
            }
            cg.endPDFPage()
        }
        cg.closePDF()
        return layout.pages.count
    }
}

/// Colours of the two styles, as on the web.
private struct CookbookTheme {
    let page, ink, text, chips, muted, gold, rule, leader, box, boxEdge, noteText: UInt32
    let check, nutEdge, stepDisc, stepNum, heart, folio: UInt32

    static let classic = CookbookTheme(
        page: 0xFBF7EF, ink: 0x2A231D, text: 0x2A231D, chips: 0x6F604E, muted: 0x8B7A63, gold: 0xA8792A,
        rule: 0xD9C9A8, leader: 0xC9B892, box: 0xF3EAD7, boxEdge: 0xC9A35A, noteText: 0x5D4C37,
        check: 0xB9A37A, nutEdge: 0xE2D5B8, stepDisc: 0xF1E4C6, stepNum: 0x7A561C, heart: 0xC0504D, folio: 0xA8936E)
    static let evening = CookbookTheme(
        page: 0x14110F, ink: 0xF4EFE6, text: 0xE7DFD3, chips: 0xCFC4B6, muted: 0xA49B91, gold: 0xF2C879,
        rule: 0x3A332D, leader: 0x4A4038, box: 0x221C17, boxEdge: 0xC9A35A, noteText: 0xE7DFD3,
        check: 0x8F8170, nutEdge: 0x3A332D, stepDisc: 0x3A3122, stepNum: 0xF2C879, heart: 0xE0736A, folio: 0x8F8170)
}

/// Lays the pages out as lists of drawing steps, so the contents can name pages made after them.
/// Positions are in the design's pixels from the top of the page, `scale` turns them into points.
private final class CookbookLayout {
    final class Page {
        var steps: [(CGContext) -> Void] = []
    }
    private struct Face {
        let name: String
        static let serif = Face(name: AppFont.displaySemibold)
        static let serifItalic = Face(name: AppFont.displayItalic)
        static let sans = Face(name: AppFont.body)
        static let sansBold = Face(name: AppFont.bodyBold)
        static let sansBlack = Face(name: AppFont.bodyHeavy)
    }
    private struct Row {
        let height: CGFloat
        let draw: (Page, CGFloat, CGFloat) -> Void
    }
    /// An item becomes rows for the width it gets; long ones can break between rows across pages.
    private struct Item {
        var keepWithNext = false
        let rows: (CGFloat) -> [Row]
    }
    private struct Column {
        let items: [Item]
        var index = 0
        var rest: [Row]?
        var y: CGFloat
        var live: Bool { index < items.count }
    }
    private enum ContentsLine {
        case category(String)
        case recipe(Int)
    }

    private(set) var pages: [Page] = []
    let media: CGRect
    private let book: Cookbook
    private let theme: CookbookTheme
    private let dark: Bool
    private let groups: [Cookbook.Group]
    private let all: [CookbookEntry]
    private var images: [String: CGImage] = [:]
    private var firstPage: [Int] = []
    private var fonts: [String: CTFont] = [:]

    // The cover is designed 440 px wide on both sizes; an A4 recipe page is 540 px, so it holds more.
    private let coverWidth: CGFloat = 440
    private let pageWidth: CGFloat
    private var VW: CGFloat = 440
    private var K: CGFloat = 1
    private var PH: CGFloat = 0

    private let size: CGFloat = 11.5
    private let lineHeight: CGFloat = 17.25

    init(_ book: Cookbook) {
        self.book = book
        dark = book.evening
        theme = book.evening ? .evening : .classic
        media = book.a4 ? CGRect(x: 0, y: 0, width: 595.28, height: 841.89) : CGRect(x: 0, y: 0, width: 419.53, height: 595.28)
        pageWidth = book.a4 ? 540 : 440
        groups = Cookbook.groups(book.entries)
        all = groups.flatMap(\.entries)
        for entry in all {
            guard let data = entry.photo, let provider = CGDataProvider(data: data as CFData),
                  let image = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            else { continue }
            images[entry.recipe.id] = image
        }
    }

    func build() {
        scale(pageWidth)
        let plan = contentsPlan()
        scale(coverWidth)
        cover()
        let contents = plan.map { _ in newPage() }
        scale(pageWidth)
        for group in groups {
            for entry in group.entries { recipe(entry, label: group.category) }
        }
        for (i, lines) in plan.enumerated() { drawContents(lines, on: contents[i], number: i) }
    }

    // MARK: Drawing

    private func scale(_ width: CGFloat) {
        VW = width
        K = media.width / width
        PH = media.height / K
    }

    private func newPage() -> Page {
        let page = Page()
        box(page, 0, 0, VW, PH, theme.page)
        if dark { stretch(page, glow, 0, 0, VW, PH * 0.6) }
        pages.append(page)
        return page
    }

    private static func color(_ hex: UInt32) -> CGColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r, g, b, 1])!
    }

    private func rect(_ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x * K, y: media.height - (top + h) * K, width: w * K, height: h * K)
    }

    private func line(_ s: String, _ face: Face, _ points: CGFloat, _ tracking: CGFloat) -> CTLine {
        let key = "\(face.name)/\(points)"
        let font = fonts[key] ?? CTFontCreateWithName(face.name as CFString, points, nil)
        fonts[key] = font
        var attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
        ]
        if tracking != 0 { attributes[NSAttributedString.Key(kCTKernAttributeName as String)] = tracking }
        return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attributes))
    }

    private func width(_ s: String, _ face: Face, _ size: CGFloat, _ track: CGFloat = 0) -> CGFloat {
        let plain = CGFloat(CTLineGetTypographicBounds(line(s, face, size, 0), nil, nil, nil))
        return plain + track * size * CGFloat(max(0, s.count - 1))
    }

    /// Text with its baseline `base` px from the top; `track` is letter-spacing in em.
    private func text(_ page: Page, _ s: String, _ x: CGFloat, _ base: CGFloat, _ face: Face, _ size: CGFloat,
                      _ color: UInt32, _ track: CGFloat = 0) {
        let glyphs = line(s, face, size * K, track * size * K)
        let at = CGPoint(x: x * K, y: media.height - base * K)
        page.steps.append { cg in
            cg.setFillColor(Self.color(color))
            cg.textMatrix = .identity
            cg.textPosition = at
            CTLineDraw(glyphs, cg)
        }
    }

    private func centered(_ page: Page, _ s: String, _ base: CGFloat, _ face: Face, _ size: CGFloat,
                          _ color: UInt32, _ track: CGFloat = 0) {
        text(page, s, (VW - width(s, face, size, track)) / 2, base, face, size, color, track)
    }

    private func kicker(_ page: Page, _ s: String, _ x: CGFloat, _ base: CGFloat, _ size: CGFloat = 10, _ track: CGFloat = 0.2) {
        text(page, Self.upper(s), x, base, .sansBlack, size, theme.gold, track)
    }

    private static func upper(_ s: String) -> String { s.uppercased(with: Locale(identifier: "ro")) }

    private func box(_ page: Page, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UInt32) {
        let r = rect(x, top, w, h)
        page.steps.append { cg in
            cg.setFillColor(Self.color(color))
            cg.fill(r)
        }
    }

    private func frame(_ page: Page, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: UInt32) {
        let r = rect(x, top, w, h), stroke = K
        page.steps.append { cg in
            cg.setStrokeColor(Self.color(color))
            cg.stroke(r, width: stroke)
        }
    }

    private func dot(_ page: Page, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: UInt32) {
        let r = rect(x - radius, y - radius, radius * 2, radius * 2)
        page.steps.append { cg in
            cg.setFillColor(Self.color(color))
            cg.fillEllipse(in: r)
        }
    }

    /// ♥ as two circles and a triangle: the fonts have no heart sign.
    private func heart(_ page: Page, _ x: CGFloat, _ base: CGFloat, _ size: CGFloat) {
        let r = size / 4, cy = base - size * 0.5
        dot(page, x + r, cy, r, theme.heart)
        dot(page, x + 3 * r, cy, r, theme.heart)
        let tri = rect(x, cy - 0.12 * size, size, size * 0.62), fill = theme.heart
        page.steps.append { cg in
            cg.setFillColor(Self.color(fill))
            cg.move(to: CGPoint(x: tri.minX, y: tri.maxY))
            cg.addLine(to: CGPoint(x: tri.maxX, y: tri.maxY))
            cg.addLine(to: CGPoint(x: tri.midX, y: tri.minY))
            cg.closePath()
            cg.fillPath()
        }
    }

    /// The image filling the box, cropped to it.
    private func photo(_ page: Page, _ image: CGImage, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        let r = rect(x, top, w, h)
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        let s = max(r.width / iw, r.height / ih)
        let whole = CGRect(x: r.midX - iw * s / 2, y: r.midY - ih * s / 2, width: iw * s, height: ih * s)
        page.steps.append { cg in
            cg.clip(to: r)
            cg.draw(image, in: whole)
        }
    }

    private func stretch(_ page: Page, _ image: CGImage?, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        guard let image else { return }
        let r = rect(x, top, w, h)
        page.steps.append { cg in cg.draw(image, in: r) }
    }

    /// One colour with its own opacity per pixel, not premultiplied so the faint parts keep the colour.
    private static func veil(_ hex: UInt32, width: Int, height: Int, alpha: (Int, Int) -> CGFloat) -> CGImage? {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(width * height * 4)
        for j in 0..<height {
            for i in 0..<width {
                let a = min(1, max(0, alpha(i, j)))
                bytes.append(UInt8((hex >> 16) & 0xFF))
                bytes.append(UInt8((hex >> 8) & 0xFF))
                bytes.append(UInt8(hex & 0xFF))
                bytes.append(UInt8((a * 255).rounded()))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// The page colour fading in from top to bottom, over an evening photo.
    private static func fade(_ stops: [(at: CGFloat, alpha: CGFloat)]) -> CGImage? {
        veil(CookbookTheme.evening.page, width: 1, height: 256) { _, j in
            let at = CGFloat(j) / 255
            var k = 0
            while k < stops.count - 2 && at > stops[k + 1].at { k += 1 }
            let a = stops[k], b = stops[k + 1]
            let part: CGFloat = b.at > a.at ? min(1, max(0, (at - a.at) / (b.at - a.at))) : 1
            return a.alpha + (b.alpha - a.alpha) * part
        }
    }

    /// The warm light at the top of the evening pages.
    private lazy var glow: CGImage? = {
        Self.veil(0x965A28, width: 64, height: 40) { i, j in
            let dx = (CGFloat(i) / 63 - 0.5) / 1.2
            let dy = CGFloat(j) / 39
            let d = (dx * dx + dy * dy).squareRoot() / 0.6
            return 0.35 * max(0, 1 - d)
        }
    }()

    /// Under an evening recipe's photo. Made once, so the PDF holds it once.
    private lazy var photoFade: CGImage? = Self.fade([(0, 0), (0.6, 0), (1, 1)])

    private func folio(_ page: Page, _ n: Int, _ label: String? = nil) {
        var s = "\(n)"
        if let label { s += "  ·  " + Self.upper(label) }
        centered(page, s, PH - 21, .sans, 10, theme.folio, 0.14)
    }

    // MARK: Text

    /// Without emoji and other signs the fonts cannot draw, on a single line.
    private static func printable(_ s: String) -> String {
        let spaced = s.precomposedStringWithCanonicalMapping.map { $0.isWhitespace ? " " : String($0) }.joined()
        var kept = String.UnicodeScalarView()
        for u in spaced.unicodeScalars {
            switch u.value {
            case 0x20...0x7E, 0xA0...0x17F, 0x218...0x21B, 0x2013, 0x2014, 0x2018...0x201E, 0x2022, 0x2026, 0x20AC, 0x2153...0x215E:
                kept.append(u)
            default: break
            }
        }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// Words in lines no wider than `limit`; a word longer than a line is cut.
    private func wrap(_ s: String, _ face: Face, _ size: CGFloat, _ limit: CGFloat) -> [String] {
        var out: [String] = []
        var current = ""
        for part in s.split(separator: " ") {
            var word = String(part)
            let next = current.isEmpty ? word : current + " " + word
            if width(next, face, size) <= limit { current = next; continue }
            if !current.isEmpty { out.append(current) }
            while width(word, face, size) > limit && word.count > 1 {
                var n = word.count - 1
                while n > 1 && width(String(word.prefix(n)), face, size) > limit { n -= 1 }
                out.append(String(word.prefix(n)))
                word = String(word.dropFirst(n))
            }
            current = word
        }
        out.append(current)
        return out
    }

    private func firstBase(_ lineHeight: CGFloat, _ size: CGFloat) -> CGFloat { (lineHeight - size) / 2 + size * 0.78 }

    private static func dayMonth(_ day: String) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0.prefix(2)) }
        guard parts.count == 3, (1...12).contains(parts[1]) else { return "" }
        return "\(parts[2]) \(months[parts[1] - 1])"
    }

    private static let months = ["ianuarie", "februarie", "martie", "aprilie", "mai", "iunie", "iulie", "august",
                                 "septembrie", "octombrie", "noiembrie", "decembrie"]

    // MARK: Cover

    private func cover() {
        let page = newPage()
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: book.date)
        let month = "\(Self.months[(day.month ?? 1) - 1]) \(day.year ?? 0)"
        let count = all.count.ro("rețetă", "rețete")
        if dark { eveningCover(page, line: "\(count) · \(month)") } else { classicCover(page, count: count, month: month) }
    }

    private func eveningCover(_ page: Page, line: String) {
        let withPhoto = all.filter { images[$0.recipe.id] != nil }
        let hero = withPhoto.first(where: \.favorite) ?? withPhoto.first
        if let hero, let image = images[hero.recipe.id] {
            photo(page, image, 0, 0, VW, PH)
            stretch(page, Self.fade([(0, 0.15), (0.4, 0.2), (0.78, 1), (1, 1)]), 0, 0, VW, PH)
        }
        let bottom = PH - 60
        text(page, line, 36, bottom - 3, .sans, 13, theme.chips)
        text(page, "noastre", 36, bottom - 36, .serif, 48, theme.ink)
        text(page, "Rețetele", 36, bottom - 84, .serif, 48, theme.ink)
        kicker(page, "Bucătăria cu povești", 36, bottom - 134, 11, 0.24)
    }

    private func classicCover(_ page: Page, count: String, month: String) {
        let soft: UInt32 = 0x7B6A55
        frame(page, 16, 16, VW - 32, PH - 32, 0xD6C39A)
        frame(page, 21, 21, VW - 42, PH - 42, 0xECDFC3)
        centered(page, "BUCĂTĂRIA CU POVEȘTI", 73, .sansBlack, 11, theme.gold, 0.24)
        centered(page, "Rețetele", 128, .serif, 46, theme.ink)
        centered(page, "noastre", 175, .serif, 46, theme.ink)
        if !book.authors.isEmpty { centered(page, "adunate de \(book.authors)", 205, .serifItalic, 16, soft) }

        // Favourites first, then the most cooked: one tall on the left, two on the right.
        let ranked = all.enumerated().sorted { a, b in
            if a.element.favorite != b.element.favorite { return a.element.favorite }
            if a.element.cooked != b.element.cooked { return a.element.cooked > b.element.cooked }
            return a.offset < b.offset
        }
        let picks = Array(ranked.compactMap { images[$0.element.recipe.id] }.prefix(3))
        let top: CGFloat = 248, left: CGFloat = 46, gap: CGFloat = 6
        let w = VW - 92
        let big = (w - gap) * 1.3 / 2.3
        let small = w - gap - big
        let right = left + big + gap
        switch picks.count {
        case 0: break
        case 1: photo(page, picks[0], left, top, w, 242)
        case 2:
            photo(page, picks[0], left, top, big, 242)
            photo(page, picks[1], right, top, small, 242)
        default:
            photo(page, picks[0], left, top, big, 242)
            photo(page, picks[1], right, top, small, 118)
            photo(page, picks[2], right, top + 124, small, 118)
        }

        let rest = "  ·  " + groups.count.ro("categorie", "categorii") + "  ·  " + month
        let countWidth = width(count, .sansBold, 12, 0.06)
        let x = (VW - countWidth - width(rest, .sans, 12, 0.06)) / 2
        text(page, count, x, PH - 48, .sansBold, 12, theme.ink, 0.06)
        text(page, rest, x + countWidth, PH - 48, .sans, 12, soft, 0.06)
    }

    // MARK: Contents

    private let contentsFirst: CGFloat = 127
    private let contentsNext: CGFloat = 52

    private func contentsPlan() -> [[ContentsLine]] {
        var plan: [[ContentsLine]] = [[]]
        var y = contentsFirst
        let end = PH - 52
        func add(_ line: ContentsLine, _ height: CGFloat, needs: CGFloat) {
            if y + needs > end { plan.append([]); y = contentsNext }
            plan[plan.count - 1].append(line)
            y += height
        }
        var index = 0
        for group in groups {
            add(.category(group.category), 39, needs: 39 + 24) // a category title never ends a page
            for _ in group.entries {
                add(.recipe(index), 24, needs: 24)
                index += 1
            }
        }
        return plan
    }

    private func drawContents(_ lines: [ContentsLine], on page: Page, number: Int) {
        let left: CGFloat = 44, right = VW - 44
        var y = contentsNext
        if number == 0 {
            text(page, "Cuprins", left, 48 + firstBase(38, 32), .serif, 32, theme.ink)
            let base = 90 + firstBase(15, 12)
            heart(page, left, base, 10)
            text(page, "= favorită  ·  cifra mică = de câte ori ați gătit-o", left + 13, base, .sans, 12, theme.muted)
            y = contentsFirst
        }
        for line in lines {
            switch line {
            case .category(let name):
                kicker(page, name, left, y + 27.5, 10.5, 0.2)
                y += 39
            case .recipe(let index):
                contentsRow(index, on: page, y: y, left: left, right: right)
                y += 24
            }
        }
        folio(page, number + 2)
    }

    private func contentsRow(_ index: Int, on page: Page, y: CGFloat, left: CGFloat, right: CGFloat) {
        let entry = all[index]
        let base = y + 7 + firstBase(17, 14)
        let number = "\(firstPage[index])"
        let numberX = right - width(number, .sans, 14)
        let times = entry.cooked > 0 ? "×\(entry.cooked)" : ""
        // A very long title is cut before the page number.
        let room = numberX - left - 20 - (entry.favorite ? 14 : 0) - (times.isEmpty ? 0 : width(times, .sans, 12) + 6)
        let title = shortened(Self.printable(entry.recipe.title), .sans, 14, room)
        var x = left
        text(page, title, x, base, .sans, 14, theme.ink)
        x += width(title, .sans, 14) + 6
        if entry.favorite {
            heart(page, x, base - 1, 10)
            x += 14
        }
        if !times.isEmpty {
            text(page, times, x, base, .sans, 12, theme.muted)
            x += width(times, .sans, 12) + 6
        }
        var dotX = x + 2
        while dotX < numberX - 6 {
            dot(page, dotX, base, 0.42 / K, theme.leader)
            dotX += 3
        }
        text(page, number, numberX, base, .sans, 14, theme.ink)
        let target = rect(left, y + 3, right - left, 22), name = Self.destination(index)
        page.steps.append { cg in cg.setDestination(name as CFString, for: target) }
    }

    private static func destination(_ index: Int) -> String { "recipe-\(index)" }

    private func shortened(_ s: String, _ face: Face, _ size: CGFloat, _ limit: CGFloat) -> String {
        if width(s, face, size) <= limit { return s }
        var cut = s
        while !cut.isEmpty && width(cut + "…", face, size) > limit { cut.removeLast() }
        return cut.trimmingCharacters(in: .whitespaces) + "…"
    }

    // MARK: Recipe

    /// The columns of a recipe page, in proportion to its width.
    private struct Grid {
        let left, leftWidth, right, rightWidth, full: CGFloat
        init(_ page: CGFloat) {
            let f = page / 440
            left = (30 * f).rounded()
            leftWidth = (150 * f).rounded()
            right = left + leftWidth + (20 * f).rounded()
            rightWidth = page - left - right
            full = page - 2 * left
        }
    }

    private func recipe(_ entry: CookbookEntry, label: String) {
        let page = newPage()
        let name = Self.destination(firstPage.count), top = CGPoint(x: 0, y: media.height)
        page.steps.append { cg in cg.addDestination(name as CFString, at: top) }
        firstPage.append(pages.count)
        let grid = Grid(pageWidth)
        let y = header(entry, label: label, on: page, grid: grid)
        let left = ingredientItems(entry.recipe, width: grid.leftWidth)
        let right = stepItems(entry.recipe) + noteItems(entry)
        flow(entry, label: label, page: page, grid: grid,
             columns: [Column(items: left, y: y), Column(items: right, y: y)])
    }

    /// Photo, category, title and the line of facts. Returns where the columns start.
    private func header(_ entry: CookbookEntry, label: String, on page: Page, grid: Grid) -> CGFloat {
        let f = pageWidth / coverWidth
        let image = images[entry.recipe.id]
        var y: CGFloat = 44
        if let image {
            let h: CGFloat = (dark ? 230 : 176) * f
            photo(page, image, 0, 0, VW, h)
            if dark { stretch(page, photoFade, 0, 0, VW, h + 0.5) }
            y = dark ? h - 30 * f : h + 20 * f
        }
        kicker(page, label, grid.left, y + 9)
        y += 18
        let titleSize: CGFloat = image == nil ? 34 : 30
        let titleLine = titleSize * 1.05
        for line in wrap(Self.printable(entry.recipe.title), .serif, titleSize, grid.full) {
            text(page, line, grid.left, y + firstBase(titleLine, titleSize), .serif, titleSize, theme.ink)
            y += titleLine
        }
        if image == nil {
            box(page, grid.left, y + 10, 60, 1, theme.boxEdge)
            y += 23
        } else {
            y += 8
        }
        facts(entry, on: page, x: grid.left, base: y + firstBase(14, size))
        y += 26
        box(page, grid.left, y, grid.full, 1, theme.rule)
        return y + 13
    }

    /// "4 porții   45 min   gătită de 9 ori   ♥ favorită", the numbers bold.
    private func facts(_ entry: CookbookEntry, on page: Page, x start: CGFloat, base: CGFloat) {
        var x = start
        func soft(_ s: String, after: CGFloat) {
            text(page, s, x, base, .sans, size, theme.chips)
            x += width(s, .sans, size) + after
        }
        func strong(_ s: String) {
            text(page, s, x, base, .sansBold, size, theme.ink)
            x += width(s, .sansBold, size) + 3
        }
        if let n = entry.recipe.servings, n > 0 {
            strong("\(n)")
            soft(n == 1 ? "porție" : "porții", after: 14)
        }
        if let n = entry.recipe.minutes, n > 0 {
            strong("\(n)")
            soft("min", after: 14)
        }
        if entry.cooked == 1 {
            soft("gătită o dată", after: 14)
        } else if entry.cooked > 1 {
            soft("gătită de", after: 3)
            strong("\(entry.cooked)")
            soft(entry.cooked.ro("", "ori").contains(" de ") ? "de ori" : "ori", after: 14)
        }
        if entry.favorite {
            heart(page, x, base, 10)
            x += 14
            soft("favorită", after: 0)
        }
    }

    private func heading(_ s: String) -> Item {
        Item(keepWithNext: true) { _ in
            [Row(height: 19) { page, x, top in self.kicker(page, s, x, top + 9, 10, 0.18) }]
        }
    }

    /// One row per line of text; `draw` gets the baseline and the line's number.
    private func textRows(_ lines: [String], before: CGFloat = 0, after: CGFloat,
                          draw: @escaping (Page, CGFloat, CGFloat, String, Int) -> Void) -> [Row] {
        lines.enumerated().map { i, line in
            let above: CGFloat = i == 0 ? before : 0
            let below: CGFloat = i == lines.count - 1 ? after : 0
            let base = above + firstBase(lineHeight, size)
            return Row(height: above + lineHeight + below) { page, x, top in draw(page, x, top + base, line, i) }
        }
    }

    private func ingredientItems(_ recipe: Recipe, width column: CGFloat) -> [Item] {
        var items = [heading("Ingrediente")]
        let size = self.size, theme = self.theme, dark = self.dark
        let bullet = "· "
        let indent: CGFloat = dark ? width(bullet, .sansBold, size) : 16
        for raw in recipe.ingredients {
            let s = Self.printable(raw)
            if s.isEmpty { continue }
            if RecipeText.isHeading(s) {
                items.append(Item(keepWithNext: true) { w in
                    self.textRows(self.wrap(s, .sansBold, size, w), before: 6, after: 3) { page, x, base, line, _ in
                        self.text(page, line, x, base, .sansBold, size, theme.text)
                    }
                })
                continue
            }
            items.append(Item { w in
                self.textRows(self.wrap(s, .sans, size, w - indent), after: 3) { page, x, base, line, i in
                    if i == 0 && dark { self.text(page, bullet, x, base, .sansBold, size, theme.gold) }
                    if i == 0 && !dark {
                        self.frame(page, x, base - self.firstBase(self.lineHeight, size) + 4, 9, 9, theme.check)
                    }
                    self.text(page, line, x + indent, base, .sans, size, theme.text)
                }
            })
        }
        if let n = Nutrition.parse(recipe.nutrition) {
            items.append(Item { _ in [Row(height: 50) { page, x, top in self.nutrition(n, page, x, top + 10, column) }] })
        }
        return items
    }

    private func nutrition(_ n: Nutrition, _ page: Page, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat) {
        frame(page, x, top, w, 40, theme.nutEdge)
        let cells: [(Double, String)] = [(n.kcal, "kcal"), (n.protein, "prot."), (n.carbs, "carb.")]
        let cell = w / 3
        for (i, item) in cells.enumerated() {
            let from = x + cell * CGFloat(i)
            if i > 0 { box(page, from, top, 1, 40, theme.nutEdge) }
            let value = "\(Int(item.0.rounded()))", middle = from + cell / 2
            text(page, value, middle - width(value, .sansBold, 13) / 2, top + 18, .sansBold, 13, theme.ink)
            text(page, item.1, middle - width(item.1, .sans, 10) / 2, top + 31.6, .sans, 10, theme.chips)
        }
    }

    private func stepItems(_ recipe: Recipe) -> [Item] {
        var items = [heading("Mod de preparare")]
        let steps = recipe.steps.map(Self.printable).filter { !$0.isEmpty }
        let size = self.size, theme = self.theme, indent: CGFloat = dark ? 16 : 27
        for (index, s) in steps.enumerated() {
            items.append(Item { w in
                self.textRows(self.wrap(s, .sans, size, w - indent), after: 7) { page, x, base, line, i in
                    if i == 0 { self.stepNumber(index + 1, page, x, base) }
                    self.text(page, line, x + indent, base, .sans, size, theme.text)
                }
            })
        }
        return items
    }

    private func stepNumber(_ n: Int, _ page: Page, _ x: CGFloat, _ base: CGFloat) {
        if dark {
            let s = "\(n)."
            text(page, s, x + 12 - width(s, .sansBlack, size), base, .sansBlack, size, theme.gold)
            return
        }
        let s = "\(n)", middle = base - firstBase(lineHeight, size) + 10
        dot(page, x + 9, middle, 9, theme.stepDisc)
        text(page, s, x + 9 - width(s, .sansBlack, 10) / 2, middle + 3.6, .sansBlack, 10, theme.stepNum)
    }

    /// The recipe's own note, then the latest three written after cooking.
    private func noteItems(_ entry: CookbookEntry) -> [Item] {
        var items: [Item] = []
        let own = Self.printable(entry.recipe.notes ?? "")
        if !own.isEmpty { items.append(note(own, by: "")) }
        for n in entry.notes.suffix(3).reversed() {
            let by = [Self.printable(n.by ?? ""), Self.dayMonth(n.day)].filter { !$0.isEmpty }.joined(separator: " · ")
            items.append(note("„" + Self.printable(n.text) + "”", by: by))
        }
        return items
    }

    /// Each row paints its slice of the box, so a long note can continue on the next page.
    private func note(_ s: String, by: String) -> Item {
        let theme = self.theme
        return Item { w in
            var parts: [Row] = self.wrap(s, .serifItalic, 12, w - 26).map { line in
                Row(height: 16.8) { page, x, top in
                    self.text(page, line, x + 12, top + self.firstBase(16.8, 12), .serifItalic, 12, theme.noteText)
                }
            }
            if !by.isEmpty {
                parts.append(Row(height: 16) { page, x, top in
                    self.text(page, by, x + 12, top + 13.5, .sans, 10, theme.muted)
                })
            }
            let last = parts.count - 1
            return parts.enumerated().map { i, part in
                let gap: CGFloat = i == 0 ? 10 : 0
                let above: CGFloat = i == 0 ? 9 : 0
                let below: CGFloat = i == last ? 9 : 0
                let slice = above + part.height + below
                return Row(height: gap + slice) { page, x, top in
                    self.box(page, x, top + gap, w, slice + 0.3, theme.box)
                    self.box(page, x, top + gap, 2, slice + 0.3, theme.boxEdge)
                    part.draw(page, x, top + gap + above)
                }
            }
        }
    }

    /// While both columns have something left, a page has two columns; once one is done, later
    /// pages give the other the full width.
    private func flow(_ entry: CookbookEntry, label: String, page: Page, grid: Grid, columns: [Column]) {
        var columns = columns
        var page = page
        var first = true
        while true {
            let two = first || columns.allSatisfy(\.live)
            for k in columns.indices where columns[k].live {
                let x = two && k == 1 ? grid.right : grid.left
                let w = two ? (k == 0 ? grid.leftWidth : grid.rightWidth) : grid.full
                fill(&columns[k], on: page, x: x, width: w, forced: !first)
            }
            folio(page, pages.count, label)
            guard columns.contains(where: \.live) else { return }
            page = newPage()
            let top = continuation(entry, label: label, on: page, grid: grid)
            for k in columns.indices { columns[k].y = top }
            first = false
        }
    }

    /// Puts as many items as fit. A short item moves to the next page whole; a long one breaks,
    /// leaving at least two rows on each side. `forced`: a fresh page always takes something.
    private func fill(_ column: inout Column, on page: Page, x: CGFloat, width w: CGFloat, forced: Bool) {
        let end = PH - 46
        let start = column.y
        while column.live {
            let item = column.items[column.index]
            let continued = column.rest != nil
            let rows = column.rest ?? item.rows(w)
            let total = Self.height(rows)
            var take = 0
            if column.y + total <= end {
                take = rows.count
            } else if continued || rows.count >= 4 {
                var h: CGFloat = 0
                while take < rows.count && column.y + h + rows[take].height <= end {
                    h += rows[take].height
                    take += 1
                }
                take = min(take, rows.count - 2)
                if !continued && take < 2 { take = 0 }
            }
            if take == rows.count && item.keepWithNext && column.index + 1 < column.items.count {
                let next = column.items[column.index + 1].rows(w)
                let need = next.count < 4 ? Self.height(next) : Self.height(Array(next.prefix(2)))
                if column.y + total + need > end { take = 0 }
            }
            if take <= 0 && forced && column.y == start { take = 1 }
            if take <= 0 { return }
            for row in rows.prefix(take) {
                row.draw(page, x, column.y)
                column.y += row.height
            }
            if take < rows.count {
                column.rest = Array(rows.dropFirst(take))
                return
            }
            column.index += 1
            column.rest = nil
        }
    }

    private static func height(_ rows: [Row]) -> CGFloat { rows.reduce(0) { $0 + $1.height } }

    /// The small header of a recipe's next pages. Returns where the columns start.
    private func continuation(_ entry: CookbookEntry, label: String, on page: Page, grid: Grid) -> CGFloat {
        kicker(page, label + "  ·  continuare", grid.left, 44)
        var lines = wrap(Self.printable(entry.recipe.title), .serif, 20, grid.full)
        if lines.count > 2 { lines = [lines[0], shortened(lines[1] + " " + lines[2], .serif, 20, grid.full)] }
        for (i, line) in lines.enumerated() {
            text(page, line, grid.left, 70 + CGFloat(i) * 24, .serif, 20, theme.ink)
        }
        let rule = 82 + CGFloat(lines.count - 1) * 24
        box(page, grid.left, rule, grid.full, 1, theme.rule)
        return rule + 14
    }
}
