import Accessibility
import CoreText
import SwiftUI
import UIKit

/// One immutable snapshot for photo loading, rendering and the final share action.
struct CookbookRequest: Equatable {
    struct Options: Equatable {
        var favoritesOnly = false
        var evening = false
        var a4 = false
        var photos = true
    }

    let options: Options
    let authors: String
    let recipes: [Recipe]

    init(options: Options, authors: String, recipes: [Recipe], logs: [RecipeLog]) {
        self.options = options
        self.authors = authors
        let favorites = Set(logs.filter(\.favorite).map(\.recipeId))
        self.recipes = recipes.filter { !options.favoritesOnly || favorites.contains($0.id) }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
    }

    var photoSources: [Recipe] {
        options.photos ? recipes.filter(\.hasPhoto) : []
    }
}

struct CookbookSheet: View {
    @Environment(RecipeStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @Environment(ProfileStore.self) private var profile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.profileNight) private var night
    @State private var options = CookbookRequest.Options()
    @State private var work: Task<Void, Never>?
    @State private var progress = 0
    @State private var missing = 0
    @State private var file: URL?
    @State private var error: String?
    private var palette: FamilyPalette { night ? .stories : .kitchen }
    private var making: Bool { work != nil }
    private var request: CookbookRequest {
        CookbookRequest(options: options, authors: authors, recipes: store.recipes, logs: store.logs)
    }

    var body: some View {
        let selection = request
        return NavigationStack {
            List {
                cover(selection)
                if store.recipeState != .ready {
                    notice(store.recipeState, subject: "rețetele")
                } else if options.favoritesOnly && store.logState != .ready {
                    notice(store.logState, subject: "favoritele")
                }
                settings.disabled(making)
                actions(selection)
            }
            .ktProfileList(night: night)
            .navigationTitle("Caietul de rețete")
            // The dark cover must not show through the title.
            .toolbarBackground(palette.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Închide") { cancel(); dismiss() }
                }
            }
            .onChange(of: selection) { cancel() }
            .onDisappear { stopWork() }
        }
        .tint(palette.accent)
        .presentationDragIndicator(.visible)
    }

    private func notice(_ state: LibraryPhase.Display, subject: String) -> some View {
        FamilyLoadNotice(state: state, subject: subject, palette: palette) { await store.refresh() }
            .disabled(making)
            .listRowBackground(Color.clear)
    }

    /// The notebook itself, changing with every choice below it.
    private func cover(_ selection: CookbookRequest) -> some View {
        VStack(spacing: 16) {
            CookbookCover(evening: options.evening, a4: options.a4)
                .animation(.spring(response: 0.42, dampingFraction: 0.82), value: options)
            VStack(spacing: 4) {
                Text("Rețetele noastre").font(.ktTitle2).foregroundStyle(palette.ink)
                if !selection.authors.isEmpty {
                    Text(selection.authors).font(.ktCallout).foregroundStyle(palette.muted)
                }
                Text([selection.recipes.count.ro("rețetă", "rețete"), options.a4 ? "A4" : "A5",
                      options.photos ? "Cu poze" : "Fără poze"].joined(separator: " · "))
                    .font(.ktFootnote).foregroundStyle(palette.accent)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.28), value: options)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private var settings: some View {
        Section {
            choice("Ce intră în caiet", $options.favoritesOnly, "Toate", "Favorite")
            choice("Stil", $options.evening, "Clasic", "Seară")
            choice("Format", $options.a4, "A5", "A4")
            Toggle("Include pozele", isOn: $options.photos)
                .foregroundStyle(palette.ink)
                .frame(minHeight: FamilyLayout.target)
        } footer: {
            if options.photos {
                Text("Dacă o poză nu se poate încărca, rețeta rămâne în caiet fără ea.")
                    .foregroundStyle(palette.muted)
            }
        }
        .profileRows(night)
    }

    private func choice(_ label: String, _ binding: Binding<Bool>, _ first: String, _ second: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.ktBodyEmphasis).foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            FamilySections(palette: palette, items: [false, true], selection: binding.wrappedValue,
                           label: { $0 ? second : first }) { binding.wrappedValue = $0 }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func actions(_ selection: CookbookRequest) -> some View {
        Section {
            if making {
                let total = selection.photoSources.count
                if progress < total {
                    ProgressView("Poze · \(progress) din \(total)", value: Double(progress), total: Double(total))
                } else {
                    ProgressView("Se creează PDF-ul…")
                }
                Button("Oprește generarea", action: cancel).frame(minHeight: FamilyLayout.target)
            } else if let file {
                if missing > 0 {
                    Text("Poze care nu s-au încărcat · \(missing)").font(.ktCallout).foregroundStyle(palette.muted)
                    Button("Reîncearcă generarea") { make(selection) }.frame(minHeight: FamilyLayout.target)
                }
                ShareLink(item: file) { Label("Partajează caietul", systemImage: "square.and.arrow.up") }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
            } else if selection.recipes.isEmpty {
                if store.recipeState == .ready && (!options.favoritesOnly || store.logState == .ready) {
                    Text(options.favoritesOnly ? "Nu ai rețete favorite. Alege „Toate” pentru a crea caietul."
                                              : "Adaugă o rețetă pentru a crea caietul.")
                        .foregroundStyle(palette.muted)
                }
            } else {
                if let error { Text(error).font(.ktCallout).foregroundStyle(Theme.danger) }
                Button(error == nil ? "Creează PDF-ul" : "Reîncearcă generarea") { make(selection) }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
            }
        }
        .listRowBackground(Color.clear)
    }

    private var authors: String {
        let me = auth.account?.displayName ?? ""
        let others = profile.members.filter { $0.sameSpace && $0.email.lowercased() != auth.account?.email?.lowercased() }.map(\.name)
        let names = ([me] + others).filter { !$0.isEmpty }
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " și " + last
    }

    private func stopWork() {
        work?.cancel()
        work = nil
    }

    private func cancel() {
        stopWork()
        error = nil
        file = nil
        missing = 0
        progress = 0
    }

    private func make(_ selection: CookbookRequest) {
        guard !making, !selection.recipes.isEmpty else { return }
        cancel()
        work = Task {
            defer { if !Task.isCancelled { work = nil } }
            var images: [String: UIImage] = [:]
            for recipe in selection.photoSources {
                guard !Task.isCancelled else { return }
                let image = await photo(recipe)
                guard !Task.isCancelled else { return }
                if let image { images[recipe.id] = image } else { missing += 1 }
                progress += 1
            }
            guard !Task.isCancelled, selection == request else { return }
            let book = Cookbook(recipes: selection.recipes, images: images, authors: selection.authors,
                                evening: selection.options.evening, a4: selection.options.a4)
            do {
                file = try book.write()
                trackBadge(.cookbook(a4: selection.options.a4, recipes: selection.recipes.count))
                Haptics.success()
                AccessibilityNotification.Announcement("Caietul este gata pentru partajare.").post()
            } catch {
                let message = "Nu am putut crea PDF-ul. \(error.localizedDescription)"
                self.error = message
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private func photo(_ recipe: Recipe) async -> UIImage? {
        if let demo = recipe.demoPhoto, let image = DemoPhotos.image(demo) { return image }
        guard let key = recipe.photoKey, let links = store.links,
              let url = await links.url(for: key, ref: recipe.fileRef), !Task.isCancelled,
              let reply = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: reply.0)
    }
}

/// A decorative miniature of the two paper styles. The adjacent summary
/// carries the title, author and format at the user's chosen text size.
private struct CookbookCover: View {
    let evening: Bool
    let a4: Bool

    var body: some View {
        let paper = Color(hex: evening ? 0x13100E : 0xFCF7ED)
        let foil = Color(hex: evening ? 0xF2C779 : 0x9E6B29)
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(paper)
            RoundedRectangle(cornerRadius: 4).strokeBorder(foil.opacity(0.65)).padding(8)
            VStack(spacing: 12) {
                Image(systemName: "fork.knife").font(.system(size: 24))
                Text("Rețetele\nnoastre").font(.system(size: 19, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                Rectangle().frame(width: 32, height: 1)
            }
            .foregroundStyle(foil)
        }
        .frame(width: 127, height: 180)
        .softShadow()
        // Not the real difference, only enough to tell which one is larger.
        .scaleEffect(a4 ? 1 : 0.86, anchor: .bottom)
        .padding(.top, 8)
        .accessibilityHidden(true)
    }
}

/// Lays the cookbook out: a cover, then each recipe from a new page (photo, title, details,
/// ingredients, steps), the text flowing onto further pages when long.
@MainActor
struct Cookbook {
    let recipes: [Recipe]
    let images: [String: UIImage]
    let authors: String
    let evening: Bool
    let a4: Bool

    private var page: CGRect { a4 ? CGRect(x: 0, y: 0, width: 595, height: 842) : CGRect(x: 0, y: 0, width: 420, height: 595) }
    private var margin: CGFloat { a4 ? 54 : 38 }
    private var scale: CGFloat { a4 ? 1.2 : 1 }
    private var paper: UIColor { evening ? UIColor(red: 0.075, green: 0.063, blue: 0.055, alpha: 1) : UIColor(red: 0.99, green: 0.97, blue: 0.93, alpha: 1) }
    private var ink: UIColor { evening ? UIColor(red: 0.96, green: 0.94, blue: 0.90, alpha: 1) : UIColor(red: 0.16, green: 0.12, blue: 0.09, alpha: 1) }
    private var soft: UIColor { evening ? UIColor(red: 0.66, green: 0.62, blue: 0.58, alpha: 1) : UIColor(red: 0.45, green: 0.39, blue: 0.33, alpha: 1) }
    private var gold: UIColor { evening ? UIColor(red: 0.95, green: 0.78, blue: 0.47, alpha: 1) : UIColor(red: 0.62, green: 0.42, blue: 0.16, alpha: 1) }

    func write() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Rețetele noastre.pdf")
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "Rețetele noastre", kCGPDFContextAuthor as String: authors]
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: format)
        try renderer.writePDF(to: url) { ctx in
            cover(ctx)
            for r in recipes { recipe(r, ctx) }
        }
        return url
    }

    private func display(_ size: CGFloat) -> UIFont { UIFont(name: AppFont.display, size: size * scale) ?? .systemFont(ofSize: size * scale, weight: .semibold) }
    private func body(_ size: CGFloat, bold: Bool = false) -> UIFont {
        UIFont(name: bold ? AppFont.bodySemibold : AppFont.body, size: size * scale) ?? .systemFont(ofSize: size * scale, weight: bold ? .semibold : .regular)
    }

    private func fill(_ ctx: UIGraphicsPDFRendererContext) {
        ctx.beginPage()
        paper.setFill()
        ctx.fill(page)
    }

    private func cover(_ ctx: UIGraphicsPDFRendererContext) {
        fill(ctx)
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        let title = NSAttributedString(string: "Rețetele noastre", attributes: [.font: display(34), .foregroundColor: ink, .paragraphStyle: center])
        let line = NSAttributedString(string: [authors.isEmpty ? nil : "de \(authors)", "\(recipes.count) rețete"].compactMap { $0 }.joined(separator: " · "),
                                      attributes: [.font: body(12), .foregroundColor: soft, .paragraphStyle: center])
        let year = NSAttributedString(string: "\(Calendar.current.component(.year, from: Date()))", attributes: [.font: body(11, bold: true), .foregroundColor: gold, .paragraphStyle: center, .kern: 2])
        let w = page.width - margin * 2
        title.draw(in: CGRect(x: margin, y: page.height * 0.38, width: w, height: 120 * scale))
        line.draw(in: CGRect(x: margin, y: page.height * 0.38 + 60 * scale, width: w, height: 40 * scale))
        year.draw(in: CGRect(x: margin, y: page.height - margin - 20 * scale, width: w, height: 20 * scale))
        gold.setStroke()
        let rule = UIBezierPath()
        rule.move(to: CGPoint(x: page.midX - 30, y: page.height * 0.38 - 18))
        rule.addLine(to: CGPoint(x: page.midX + 30, y: page.height * 0.38 - 18))
        rule.lineWidth = 1.2
        rule.stroke()
    }

    private func recipe(_ r: Recipe, _ ctx: UIGraphicsPDFRendererContext) {
        fill(ctx)
        var top = margin
        let w = page.width - margin * 2
        if let image = images[r.id] {
            let h = (page.height - margin * 2) * 0.34
            let frame = CGRect(x: margin, y: top, width: w, height: h)
            UIBezierPath(roundedRect: frame, cornerRadius: 10).addClip()
            let ratio = max(frame.width / image.size.width, frame.height / image.size.height)
            let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
            image.draw(in: CGRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height))
            ctx.cgContext.resetClip()
            top += h + 16 * scale
        }
        let text = content(r)
        let setter = CTFramesetterCreateWithAttributedString(text)
        var start = 0
        var first = true
        while start < text.length {
            if !first { fill(ctx); top = margin }
            first = false
            let frameRect = CGRect(x: margin, y: top, width: w, height: page.height - top - margin)
            let cg = ctx.cgContext
            cg.saveGState()
            cg.textMatrix = .identity
            cg.translateBy(x: 0, y: page.height)
            cg.scaleBy(x: 1, y: -1)
            let flipped = CGRect(x: frameRect.minX, y: page.height - frameRect.maxY, width: frameRect.width, height: frameRect.height)
            let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), CGPath(rect: flipped, transform: nil), nil)
            CTFrameDraw(frame, cg)
            cg.restoreGState()
            let shown = CTFrameGetVisibleStringRange(frame).length
            if shown <= 0 { break }
            start += shown
        }
    }

    private func content(_ r: Recipe) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let spaced = { (after: CGFloat, indent: CGFloat) -> NSParagraphStyle in
            let p = NSMutableParagraphStyle()
            p.paragraphSpacing = after * scale
            p.headIndent = indent
            p.lineSpacing = 2
            return p
        }
        out.append(NSAttributedString(string: r.title + "\n", attributes: [.font: display(22), .foregroundColor: ink, .paragraphStyle: spaced(4, 0)]))
        let details = [r.category.isEmpty ? nil : r.category, r.minutes.map { RecipeText.formatMinutes($0) }, r.servings.map { "\($0) porții" }].compactMap { $0 }
        if !details.isEmpty {
            out.append(NSAttributedString(string: details.joined(separator: " · ") + "\n", attributes: [.font: body(10), .foregroundColor: soft, .paragraphStyle: spaced(12, 0)]))
        }
        func label(_ text: String) {
            out.append(NSAttributedString(string: text.uppercased(with: Locale(identifier: "ro")) + "\n",
                                          attributes: [.font: body(9, bold: true), .foregroundColor: gold, .kern: 1.4, .paragraphStyle: spaced(6, 0)]))
        }
        if !r.ingredients.isEmpty {
            label("Ingrediente")
            for line in r.ingredients {
                if RecipeText.isHeading(line) {
                    out.append(NSAttributedString(string: line.trimmingCharacters(in: CharacterSet(charactersIn: " :")) + "\n", attributes: [.font: body(10.5, bold: true), .foregroundColor: ink, .paragraphStyle: spaced(3, 0)]))
                } else {
                    out.append(NSAttributedString(string: "•  " + line + "\n", attributes: [.font: body(10.5), .foregroundColor: ink, .paragraphStyle: spaced(3, 12)]))
                }
            }
            out.append(NSAttributedString(string: "\n", attributes: [.font: body(6)]))
        }
        if !r.steps.isEmpty {
            label("Mod de preparare")
            var n = 0
            for step in r.steps {
                if RecipeText.isHeading(step) {
                    out.append(NSAttributedString(string: step.trimmingCharacters(in: CharacterSet(charactersIn: " :")) + "\n", attributes: [.font: body(10.5, bold: true), .foregroundColor: ink, .paragraphStyle: spaced(4, 0)]))
                    continue
                }
                n += 1
                let line = NSMutableAttributedString(string: "\(n).  ", attributes: [.font: body(10.5, bold: true), .foregroundColor: gold])
                line.append(NSAttributedString(string: step + "\n", attributes: [.font: body(10.5), .foregroundColor: ink]))
                line.addAttribute(.paragraphStyle, value: spaced(6, 18), range: NSRange(location: 0, length: line.length))
                out.append(line)
            }
        }
        if let notes = r.notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append(NSAttributedString(string: "\n", attributes: [.font: body(6)]))
            label("Note")
            out.append(NSAttributedString(string: notes + "\n", attributes: [.font: body(10.5), .foregroundColor: soft, .paragraphStyle: spaced(4, 0)]))
        }
        return out
    }
}
