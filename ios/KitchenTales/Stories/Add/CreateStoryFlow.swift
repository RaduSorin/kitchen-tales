import SwiftUI

/// "Creează o poveste", like the web: one question per screen (for whom, only when the Profile
/// doesn't say; about what; how long; its name), then the app writes and reads it; or "Am deja
/// textul" to have a text read.
struct CreateStoryFlow: View {
    enum Step: Int, CaseIterable { case who, topic, length, title }

    let folder: String?
    let onClose: () -> Void
    let onReady: (StoryDraft) -> Void

    @Environment(StoryStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @State private var step: Step = .who
    @State private var brief = CreateStoryFlow.savedBrief()
    @State private var title = ""
    @State private var ownText: String?
    @State private var family = StoryCreator.Family()
    @State private var generating = false
    @State private var error: String?

    static let ages = Array(2...10)
    static let topics = ["animale", "prietenie", "curaj", "pădurea", "marea", "spațiu", "dragoni", "somn"]
    static let lengths: [(id: String, label: String, note: String)] = [
        ("short", "2 min", "Scurtă, pentru când e deja somnoros"),
        ("medium", "4 min", "Cât o poveste obișnuită de culcare"),
        ("long", "7 min", "Pentru o seară fără grabă"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            if generating {
                ScrollView { GeneratingView(title: title) }
                    .defaultScrollAnchor(.center, for: .alignment)
            } else if ownText != nil {
                ScrollView { ownTextStep }
                    .scrollDismissesKeyboard(.interactively)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        StoryQuestion(kicker: "Poveste nouă", title: question,
                                      text: step == .who ? "Completează în Profil și nu te mai întrebăm." : nil)
                        stepContent
                        if let error {
                            Text(error).font(.ktFootnote).foregroundStyle(Theme.danger)
                        }
                        stepActions
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, FamilyLayout.section)
                }
                .scrollDismissesKeyboard(.interactively)
                .id(step)
            }
        }
        .foregroundStyle(FamilyPalette.stories.ink)
        .storyPaper()
        .keyboardDoneButton()
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CloseButton(symbol: "chevron.left", action: back)
                    .disabled(generating)
            }
            ToolbarItem(placement: .principal) {
                if ownText == nil && !generating { StepDots(count: steps.count, current: steps.firstIndex(of: step) ?? 0) }
            }
        }
        .task {
            family = await creator?.family() ?? StoryCreator.Family()
            if brief.childName.isEmpty { brief.childName = family.childName }
            if brief.gender == nil { brief.gender = family.childGender }
            if brief.age == nil, let year = family.childBirthYear {
                brief.age = Calendar.current.component(.year, from: Date()) - year
            }
            // The Profile already says who the story is for: start with the topic.
            if step == .who, !needsWho { step = .topic }
        }
    }

    private var stepActions: some View {
        VStack(spacing: 8) {
            Button(action: next) {
                HStack(spacing: 6) {
                    Text(step == .title ? "Creează povestea" : "Mai departe")
                    if step != .title { Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)) }
                }
            }
            .buttonStyle(StoryActionStyle())
            if step == .topic {
                Button("Am deja textul poveștii") { ownText = "" }
                    .font(.ktButton).foregroundStyle(FamilyPalette.stories.accent)
                    .frame(minHeight: FamilyLayout.target)
            } else if step != .title {
                Text(step == .who ? "Urmează tema" : "Urmează titlul opțional")
                    .font(.ktCaption).foregroundStyle(FamilyPalette.stories.muted)
            }
        }
    }

    private var question: String {
        switch step {
        case .who: "Pentru cine e povestea?"
        case .topic: "Despre ce să fie povestea?"
        case .length: "Cât de lungă?"
        case .title: "Cum se numește?"
        }
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case .who: whoStep
        case .topic: topicStep
        case .length: lengthStep
        case .title: titleStep
        }
    }

    /// Only what the Profile doesn't say (the web's needsWho).
    private var needsWho: Bool { family.childName.isEmpty || family.childBirthYear == nil || family.childGender == nil }
    private var steps: [Step] { needsWho ? Step.allCases : [.topic, .length, .title] }

    private var whoStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            if family.childName.isEmpty {
                StoryField(label: "Eroul poveștii", text: $brief.childName, placeholder: "Ana")
            }
            if family.childGender == nil {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Este")
                    ChipRow(items: [(id: "girl", label: "fetiță"), (id: "boy", label: "băiețel")], selected: brief.gender) { brief.gender = brief.gender == $0 ? nil : $0 }
                }
            }
            if family.childBirthYear == nil {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel("Vârsta")
                    ChipRow(items: Self.ages.map { (id: "\($0)", label: "\($0) ani") }, selected: brief.age.map { String($0) }) { value in
                        let age = Int(value)
                        brief.age = brief.age == age ? nil : age
                    }
                }
            }
        }
    }

    private var topicStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            ChipRow(items: Self.topics.map { (id: $0, label: $0) }, selectedSet: Set(brief.topics)) { topic in
                if let i = brief.topics.firstIndex(of: topic) { brief.topics.remove(at: i) } else { brief.topics.append(topic) }
            }
            StoryField(label: "Altceva?", text: $brief.prompt, placeholder: "Ex.: prima zi de grădiniță")
        }
    }

    private var lengthStep: some View {
        VStack(spacing: 10) {
            ForEach(Self.lengths, id: \.id) { item in
                Button { brief.length = item.id; Haptics.select() } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label).font(.ktBodyEmphasis)
                            Text(item.note).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
                        }
                        Spacer()
                        Image(systemName: brief.length == item.id ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(brief.length == item.id ? FamilyPalette.stories.accent : FamilyPalette.stories.muted)
                    }
                    .padding(16)
                    .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(brief.length == item.id ? FamilyPalette.stories.accent : .clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .multilineTextAlignment(.leading)
                .accessibilityAddTraits(brief.length == item.id ? .isSelected : [])
            }
        }
    }

    private var titleStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            StoryField(label: "Titlul", text: $title, placeholder: brief.topics.first.map { "O poveste despre \($0)" } ?? "Ursulețul curajos")
            voiceLine
        }
    }

    /// "Citită de Carmen" (the voice is chosen in Profil › Vocea poveștilor).
    private var voiceLine: some View {
        let name = family.narratorName.isEmpty ? "Carmen" : String(family.narratorName.split(separator: " - ").first ?? "")
        return (Text("Citită de ").foregroundStyle(FamilyPalette.stories.muted) + Text(name).bold().foregroundStyle(FamilyPalette.stories.ink))
            .font(.ktCallout)
    }

    private var ownTextStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            StoryQuestion(kicker: brief.childName.isEmpty ? "Poveste nouă" : "Poveste nouă pentru \(brief.childName)",
                          title: "Am deja textul", text: "Lipește povestea, iar aplicația o citește cu voce tare.")
            TextEditor(text: Binding(get: { ownText ?? "" }, set: { ownText = $0 }))
                .accessibilityLabel("Textul poveștii")
                .scrollContentBackground(.hidden)
                .font(.ktBody)
                .padding(10)
                .frame(minHeight: 220)
                .background(FamilyPalette.stories.secondarySurface, in: RoundedRectangle(cornerRadius: 14))
            StoryField(label: "Titlul (opțional)", text: $title, placeholder: "Vulpița Fifi")
            voiceLine
            if let error {
                Text(error).font(.ktFootnote).foregroundStyle(Theme.danger)
            }
            Button { Task { await generate(useOwnText: true) } } label: { Text("Citește textul meu") }
                .buttonStyle(StoryActionStyle())
                .disabled((ownText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    // MARK: Steps

    private func back() {
        error = nil
        if ownText != nil { ownText = nil; return }
        let i = steps.firstIndex(of: step) ?? 0
        if i > 0 { withAnimation(.snappy) { step = steps[i - 1] } } else { onClose() }
    }

    private func next() {
        Haptics.tap()
        let i = steps.firstIndex(of: step) ?? 0
        if i + 1 < steps.count {
            let following = steps[i + 1]
            withAnimation(.snappy) { step = following }
        } else {
            Task { await generate(useOwnText: false) }
        }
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
            Image(systemName: "sparkles")
                .foregroundStyle(FamilyPalette.stories.accent)
                .accessibilityHidden(true)
                .font(.system(size: 72))
                .scaleEffect(pulse && !reduceMotion ? 1.08 : 0.94)
                .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
            Text("Scriem povestea").font(.system(.title, design: .serif, weight: .semibold))
            Text("„\(title)”").font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
            Text("Durează cam un minut sau două: o scriem, apoi o citim cu vocea aleasă.")
                .font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted).multilineTextAlignment(.center)
            ProgressView().tint(FamilyPalette.stories.accent).padding(.top, 6)
            Spacer()
        }
        .padding(.horizontal, 32)
        .onAppear { pulse = !reduceMotion }
    }
}

/// The kicker, the big question and a line under it (the web's cs-q).
struct StoryQuestion: View {
    let kicker: String
    let title: String
    var text: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kicker).font(.subheadline.bold())
                .foregroundStyle(FamilyPalette.stories.accent)
            Text(title)
                .font(.ktTitle)
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(FamilyPalette.stories.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let text {
                Text(text).font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct StepDots: View {
    let count: Int
    let current: Int
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == current ? FamilyPalette.stories.accent : FamilyPalette.stories.muted.opacity(0.4))
                    .frame(width: i == current ? 20 : 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pasul \(current + 1) din \(count)")
    }
}

struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.headline)
            .foregroundStyle(FamilyPalette.stories.muted)
    }
}

/// Keep the label visible while typing or dictating.
struct StoryField: View {
    let label: String
    @Binding var text: String
    var placeholder = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(label).accessibilityHidden(true)
            TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(FamilyPalette.stories.muted))
                .font(.ktBody)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(FamilyPalette.stories.secondarySurface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(FamilyPalette.stories.ink.opacity(0.15)))
        }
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
                let on = item.id == selected || selectedSet.contains(item.id)
                FamilyFilter(palette: .stories, title: item.label, selected: on) {
                    onTap(item.id)
                    Haptics.select()
                }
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
            let size = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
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
            let size = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
