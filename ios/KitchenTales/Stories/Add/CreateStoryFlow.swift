import SwiftUI

/// "Creează o poveste" on one page: about what, how long, its name (optional) and, only when the
/// Profile doesn't say, for whom. Then the app writes and reads it. "Am deja textul" has a text of
/// yours read instead.
struct CreateStoryFlow: View {
    let folder: String?
    let onClose: () -> Void
    let onReady: (StoryDraft) -> Void

    @Environment(StoryStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @State private var brief = CreateStoryFlow.savedBrief()
    @State private var title = ""
    @State private var ownText: String?
    @State private var family = StoryCreator.Family()
    /// The Profile was read: only now is it known what to ask about the child.
    @State private var familyKnown = false
    @State private var generating = false
    @State private var error: String?

    static let ages = Array(2...10)
    static let topics = ["animale", "prietenie", "curaj", "pădurea", "marea", "spațiu", "dragoni", "somn"]
    static let lengths: [(id: String, label: String, note: String)] = [
        ("short", "2 min", "Scurtă, când n-aveți mult timp."),
        ("medium", "4 min", "Cât o poveste obișnuită."),
        ("long", "7 min", "Mai lungă, când aveți timp."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            if generating {
                GeneratingView(title: title)
            } else if ownText != nil {
                ownTextStep
            } else {
                ScrollView { form }
                    .scrollDismissesKeyboard(.interactively)
                VStack(spacing: 4) {
                    Button("Creează povestea") {
                        Haptics.tap()
                        Task { await generate(useOwnText: false) }
                    }
                    .buttonStyle(.ktPrimaryWide)
                    Button("Am deja textul poveștii") { ownText = "" }
                        .font(.ktButton).foregroundStyle(Theme.Tale.accent)
                        .frame(minHeight: 44)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 6)
            }
        }
        .foregroundStyle(Theme.Tale.text)
        .ktNightBackground()
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CloseButton(symbol: "chevron.left", action: back)
                    .disabled(generating)
            }
        }
        .task {
            family = await creator?.family() ?? StoryCreator.Family()
            if brief.childName.isEmpty { brief.childName = family.childName }
            if brief.gender == nil { brief.gender = family.childGender }
            if brief.age == nil, let year = family.childBirthYear {
                brief.age = Calendar.current.component(.year, from: Date()) - year
            }
            familyKnown = true
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 30) {
            PageQuestion(kicker: "Poveste nouă", title: "Despre ce să fie povestea?")
            topicPart
            lengthPart
            if familyKnown, needsWho { whoPart }
            VStack(alignment: .leading, spacing: 10) {
                PageField(label: "Titlul (opțional)", text: $title, placeholder: titleHint)
                voiceLine
            }
            if let error {
                Text(error).font(.ktCallout).foregroundStyle(Theme.danger)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    private var titleHint: String {
        brief.topics.first.map { "O poveste despre \($0)" } ?? "Ursulețul curajos"
    }

    /// Only what the Profile doesn't say (the web's needsWho).
    private var needsWho: Bool { family.childName.isEmpty || family.childBirthYear == nil || family.childGender == nil }

    private var whoPart: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeading(title: "Pentru cine e?")
            if family.childName.isEmpty {
                PageField(label: "Eroul poveștii", text: $brief.childName, placeholder: "Ana")
            }
            if family.childGender == nil {
                ChipRow(items: [(id: "girl", label: "fetiță"), (id: "boy", label: "băiețel")], selected: brief.gender) { brief.gender = brief.gender == $0 ? nil : $0 }
            }
            if family.childBirthYear == nil {
                ChipRow(items: Self.ages.map { (id: "\($0)", label: "\($0) ani") }, selected: brief.age.map { String($0) }) { value in
                    let age = Int(value)
                    brief.age = brief.age == age ? nil : age
                }
            }
            Text("Completează în Profil › Copilul și nu te mai întrebăm.")
                .font(.ktFootnote).foregroundStyle(Theme.Tale.muted)
        }
    }

    private var topicPart: some View {
        VStack(alignment: .leading, spacing: 16) {
            ChipRow(items: Self.topics.map { (id: $0, label: $0) }, selectedSet: Set(brief.topics)) { topic in
                if let i = brief.topics.firstIndex(of: topic) { brief.topics.remove(at: i) } else { brief.topics.append(topic) }
            }
            PageField(label: "Altceva?", text: $brief.prompt, placeholder: "Ex.: prima zi de grădiniță")
        }
    }

    private var lengthPart: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: "Cât de lungă?")
            Picker("Cât de lungă", selection: $brief.length) {
                ForEach(Self.lengths, id: \.id) { item in Text(item.label).tag(item.id) }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: brief.length)
            Text(Self.lengthNote(brief.length)).font(.ktFootnote).foregroundStyle(Theme.Tale.muted)
        }
    }

    static func lengthNote(_ id: String) -> String { lengths.first { $0.id == id }?.note ?? "" }

    /// "Citită de Carmen" (the voice is chosen in Profil › Vocea poveștilor).
    private var voiceLine: some View {
        let name = family.narratorName.isEmpty ? "Carmen" : String(family.narratorName.split(separator: " - ").first ?? "")
        return (Text("Citită de ").foregroundStyle(Theme.Tale.muted) + Text(name).bold().foregroundStyle(Theme.Tale.text))
            .font(.ktCallout)
    }

    private var ownTextStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            PageQuestion(kicker: brief.childName.isEmpty ? "Poveste nouă" : "Poveste nouă pentru \(brief.childName)",
                          title: "Am deja textul", text: "Lipește povestea, iar aplicația o citește cu voce tare.")
            TextEditor(text: Binding(get: { ownText ?? "" }, set: { ownText = $0 }))
                .scrollContentBackground(.hidden)
                .font(.ktBody)
                .padding(10)
                .frame(minHeight: 180)
                .fieldBox(tales: true)
                .accessibilityLabel("Textul poveștii")
            PageField(label: "Titlul (opțional)", text: $title, placeholder: "Vulpița Fifi")
            voiceLine
            if let error {
                Text(error).font(.ktFootnote).foregroundStyle(Theme.danger)
            }
            Spacer(minLength: 0)
            Button { Task { await generate(useOwnText: true) } } label: { Text("Citește textul meu") }
                .buttonStyle(.ktPrimaryWide)
                .disabled((ownText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    // MARK: Actions

    private func back() {
        if ownText != nil { ownText = nil } else { onClose() }
    }

    private var creator: StoryCreator? { store.creator(account: auth.account) }

    private func generate(useOwnText: Bool) async {
        guard let creator else { error = "Contul nu are încă un spațiu. Ieși din cont și intră din nou."; return }
        let about = useOwnText ? nil : (brief.topics.first ?? (brief.prompt.isEmpty ? nil : brief.prompt))
        let name = title.trimmingCharacters(in: .whitespaces).isEmpty
            ? (about.map { "O poveste despre \($0)" } ?? "O poveste nouă") : title.trimmingCharacters(in: .whitespaces)
        title = name
        error = nil
        generating = true
        defer { generating = false }
        if !useOwnText { Self.save(brief) }
        do {
            let result = try await creator.generate(title: name, brief: useOwnText ? nil : brief,
                                                    ownText: useOwnText ? ownText : nil, voice: family.narratorId)
            let draft = StoryDraft(source: .generated, collection: folder)
            draft.title = name
            draft.audioKey = result.audioKey
            draft.text = result.text
            if let first = brief.topics.first { draft.emoji = Self.emoji(for: first) }
            if let url = await store.links?.url(for: result.audioKey, ref: nil) { draft.duration = await audioSeconds(url) }
            Haptics.success()
            onReady(draft)
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "Nu am putut crea povestea."
        }
    }

    static func emoji(for topic: String) -> String {
        ["animale": "🐻", "prietenie": "🐰", "curaj": "🦁", "pădurea": "🦊", "marea": "🐢", "spațiu": "🚀", "dragoni": "🐉", "somn": "🌙"][topic] ?? "⭐"
    }

    // The brief is remembered on this phone, like the web (kt-story-brief).
    private static let briefKey = "kt-story-brief"
    static func savedBrief() -> StoryCreator.Brief {
        guard let data = UserDefaults.standard.data(forKey: briefKey),
              var brief = try? JSONDecoder().decode(StoryCreator.Brief.self, from: data) else { return .init() }
        brief.topics = []
        brief.prompt = ""
        return brief
    }
    static func save(_ brief: StoryCreator.Brief) {
        if let data = try? JSONEncoder().encode(brief) { UserDefaults.standard.set(data, forKey: briefKey) }
    }
}

/// While the story is being written and read (up to a few minutes).
private struct GeneratingView: View {
    let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            StoryAddArt(mode: .create)
                .frame(width: 120, height: 120)
                .scaleEffect(pulse ? 1.08 : 0.94)
                .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
            Text("Scriem povestea").font(.ktTitle)
            Text("„\(title)”").font(.ktSerif(.title3, .regular, italic: true)).multilineTextAlignment(.center).foregroundStyle(Theme.Tale.muted)
            Text("Durează cam un minut sau două: o scriem, apoi o citim cu vocea aleasă.")
                .font(.ktFootnote).foregroundStyle(Theme.Tale.muted).multilineTextAlignment(.center)
            ProgressView().tint(Theme.Tale.accent).padding(.top, 6)
            Spacer()
        }
        .padding(.horizontal, 32)
        .onAppear { pulse = !reduceMotion }
    }
}

/// Wrapping chips; one selected (`selected`) or several (`selectedSet`).
struct ChipRow: View {
    let items: [(id: String, label: String)]
    var selected: String?
    var selectedSet: Set<String> = []
    let onTap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.id) { item in
                PageChip(title: item.label, on: item.id == selected || selectedSet.contains(item.id)) { onTap(item.id) }
            }
        }
    }
}

/// Lays children out in rows, wrapping to the next row when one is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
