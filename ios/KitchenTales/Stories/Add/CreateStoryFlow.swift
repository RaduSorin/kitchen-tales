import SwiftUI

/// The idea and its defaults stay together when the parent visits a shortcut or comes back from preview.
struct CreateStoryFlow: View {
    let folder: String?
    let onClose: () -> Void
    let onReady: (StoryDraft) -> Void
    let onAddedElsewhere: () -> Void

    @Environment(StoryStore.self) private var store
    @Environment(AuthModel.self) private var auth
    @Environment(\.dynamicTypeSize) private var size
    @State private var brief = CreateStoryFlow.savedBrief()
    @State private var family = StoryCreator.Family()
    @State private var loaded = false
    @State private var editingChild = false
    @State private var showingText = false
    @State private var ownText = ""
    @State private var shortcut: AddMode?
    @State private var generating = false
    @State private var error: String?
    @State private var confirmStop = false
    @State private var showAll = false
    @State private var confirmIdea = false
    private let colors = FamilyPalette.stories

    static let ages = Array(2...10)
    static let topics = ["prietenie", "curaj", "somn", "animale", "pădurea", "marea", "spațiu", "dragoni"]
    static let lengths = [("short", "2 min"), ("medium", "4 min"), ("long", "7 min")]
    static let ideas = [
        ("O vulpiță ajută un licurici să găsească drumul spre casă.", "Vulpița și licuriciul"),
        ("Un dragon timid învață să cânte ca să adoarmă pădurea.", "Cântecul dragonului"),
        ("O broscuță pleacă pe mare să afle unde doarme soarele.", "Unde doarme soarele?")
    ]

    private var voice: String {
        family.narratorName.isEmpty ? "Carmen" : family.narratorName.components(separatedBy: " - ")[0]
    }

    private var child: String {
        let name = brief.childName.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = [name, brief.age.map { "\($0) ani" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return result.isEmpty ? "Alege copilul" : result
    }

    var body: some View {
        Group {
            if generating {
                GeneratingView(child: showingText ? "" : brief.childName, voice: voice, reading: showingText) {
                    confirmStop = true
                }
                .task { await generate() }
            } else {
                form
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .interactiveDismissDisabled(generating)
        .confirmationDialog("Oprești așteptarea?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Oprește așteptarea", role: .destructive) { generating = false }
            Button("Continuă", role: .cancel) {}
        } message: {
            Text("Generarea poate continua pe server. Dacă pleci, rezultatul nu va fi salvat pe raft.")
        }
        .task {
            guard !loaded else { return }
            let profile = await creator?.family() ?? StoryCreator.Family()
            guard !Task.isCancelled else { return }
            family = profile
            if !profile.childName.isEmpty { brief.childName = profile.childName }
            if let gender = profile.childGender { brief.gender = gender }
            if let year = profile.childBirthYear {
                brief.age = Calendar.current.component(.year, from: Date()) - year
            }
            loaded = true
        }
        .sheet(isPresented: $editingChild) { childEditor }
        .fullScreenCover(item: $shortcut) { mode in
            AddFlow(mode: mode, folder: folder, onAdded: onAddedElsewhere)
        }
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                VStack(alignment: .leading, spacing: 24) {
                    ideaEditor
                    preferences
                    if let error {
                        Text(error).font(.ktCallout).foregroundStyle(Theme.danger)
                    }
                    Button {
                        error = nil
                        generating = true
                    } label: {
                        Label(showingText ? "Citește textul meu" : "Creează povestea",
                              systemImage: showingText ? "waveform" : "sparkles")
                    }
                    .buttonStyle(StoryActionStyle())
                    .disabled(!loaded || !hasContent)
                    shortcuts
                }
                .padding(FamilyLayout.gutter)
                .background { FamilyPaper(palette: .stories) }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: Theme.Radius.sheet, topTrailingRadius: Theme.Radius.sheet))
                .padding(.top, -FamilyLayout.overlap)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .foregroundStyle(colors.ink)
        .storyPaper()
    }

    private var hasContent: Bool {
        if showingText { return !ownText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return !brief.topics.isEmpty || !brief.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .accessibilityLabel("Închide")
                Text("Poveste nouă").font(.ktBodyEmphasis)
            }
            Text(showingText ? "Citim textul\ntău" : "Ce poveste\ninventăm?")
                .font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(FamilyPalette.coverIvory)
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.top, 16).padding(.bottom, 48)
        .frame(maxWidth: .infinity, minHeight: 228, alignment: .leading)
        .background {
            Color.clear.overlay { Image("StoryWorkshop").resizable().scaledToFill() }.clipped()
                .overlay(LinearGradient(colors: [.black.opacity(0.64), .black.opacity(size.isAccessibilitySize ? 0.6 : 0)],
                                        startPoint: .leading, endPoint: .trailing))
        }
    }

    private func suggestIdea() {
        let previous = Self.ideas.firstIndex { $0.0 == brief.prompt } ?? -1
        brief.prompt = Self.ideas[(previous + 1) % Self.ideas.count].0
    }

    @ViewBuilder private var ideaEditor: some View {
        if showingText {
            Text("Textul poveștii").font(.ktTitle3)
            TextEditor(text: $ownText)
                .accessibilityLabel("Textul poveștii")
                .scrollContentBackground(.hidden).font(.ktBody)
                .padding(8).frame(minHeight: 210)
                .background(colors.surface, in: RoundedRectangle(cornerRadius: 16))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                FamilyLayout.row(size) {
                    Text("Ideea ta").font(.ktTitle3)
                    Spacer(minLength: 0)
                    Button {
                        if brief.prompt.isEmpty || Self.ideas.contains(where: { $0.0 == brief.prompt }) {
                            suggestIdea()
                        } else {
                            confirmIdea = true
                        }
                    } label: {
                        Label("Inspiră-mă", systemImage: "dice").frame(minHeight: 44)
                    }
                    .font(.ktBodyEmphasis)
                    .confirmationDialog("Înlocuiești ideea scrisă?", isPresented: $confirmIdea, titleVisibility: .visible) {
                        Button("Înlocuiește ideea", role: .destructive) { suggestIdea() }
                        Button("Păstrează ideea", role: .cancel) {}
                    }
                }
                TextField("Ideea ta", text: $brief.prompt,
                          prompt: Text("Scrie o idee sau alege o temă…").foregroundStyle(colors.muted), axis: .vertical)
                    .lineLimit(3...7).font(.ktBody).padding(16)
                    .background(colors.surface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(colors.muted.opacity(0.25)))
                FlowLayout(spacing: 8) {
                    ForEach(Self.topics.filter { showAll || Self.topics.prefix(3).contains($0) || brief.topics.contains($0) }, id: \.self) { topic in
                        FamilyFilter(palette: .stories, title: topic.capitalized, selected: brief.topics.contains(topic)) {
                            if let i = brief.topics.firstIndex(of: topic) { brief.topics.remove(at: i) }
                            else { brief.topics.append(topic) }
                            Haptics.select()
                        }
                    }
                    Button { showAll.toggle() } label: {
                        Image(systemName: showAll ? "minus" : "ellipsis").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(showAll ? "Mai puține teme" : "Toate temele")
                }
            }
        }
    }

    private var preferences: some View {
        VStack(spacing: 0) {
            if !showingText {
                Button { editingChild = true } label: {
                    FamilyLayout.row(size) {
                        Label("Pentru", systemImage: "person")
                        Spacer(minLength: 0)
                        Text(loaded ? child : "Se încarcă…").font(.ktBodyEmphasis)
                        Image(systemName: "chevron.right").font(.ktCaption)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .disabled(!loaded)
                Divider()
                FamilyLayout.row(size) {
                    Label("Durată", systemImage: "clock")
                    Spacer(minLength: 0)
                    Picker("Durată", selection: $brief.length) {
                        ForEach(Self.lengths, id: \.0) { item in
                            Text(item.1).tag(item.0)
                        }
                    }
                    .labelsHidden().pickerStyle(.menu).frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                Divider()
            }
            FamilyLayout.row(size) {
                Label("Vocea din profil", systemImage: "waveform")
                Spacer(minLength: 0)
                Text(loaded ? voice : "…").font(.ktBodyEmphasis)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        }
        .font(.ktBody)
        .padding(.horizontal, 16)
        .padding(.vertical, size.isAccessibilitySize ? 16 : 0)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private var shortcuts: some View {
        FlowLayout(spacing: 16) {
            Button {
                showingText.toggle()
                error = nil
            } label: {
                Label(showingText ? "Dintr-o idee" : "Am textul", systemImage: showingText ? "sparkles" : "doc.text")
                    .frame(minHeight: 44)
            }
            Button { shortcut = .record } label: {
                Label("Înregistrez", systemImage: "mic").frame(minHeight: 44)
            }
            Button { shortcut = .upload } label: {
                Label("Import", systemImage: "folder").frame(minHeight: 44)
            }
        }
        .font(.ktFootnote.bold())
    }

    private var childEditor: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    StoryField(label: "Prenume", text: $brief.childName, placeholder: "Ana")
                    FieldLabel("Este")
                    ChipRow(items: [("girl", "Fetiță"), ("boy", "Băiețel")], selected: brief.gender) {
                        brief.gender = brief.gender == $0 ? nil : $0
                    }
                    FieldLabel("Vârsta")
                    ChipRow(items: Self.ages.map { ("\($0)", "\($0) ani") }, selected: brief.age.map { String($0) }) {
                        brief.age = brief.age == Int($0) ? nil : Int($0)
                    }
                }
                .padding(FamilyLayout.gutter)
            }
            .storyPaper()
            .navigationTitle("Pentru cine?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gata") { editingChild = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var creator: StoryCreator? { store.creator(account: auth.account) }

    static func suggestedTitle(for brief: StoryCreator.Brief) -> String {
        let prompt = brief.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = ideas.first(where: { $0.0 == prompt }) { return match.1 }
        if let topic = brief.topics.first { return "O poveste despre \(topic)" }
        if prompt.isEmpty { return "O poveste nouă" }
        return prompt.count > 56 ? String(prompt.prefix(55)) + "…" : prompt
    }

    private func generate() async {
        defer {
            if !Task.isCancelled {
                generating = false
                confirmStop = false
            }
        }
        guard let creator else {
            error = "Contul nu are încă un spațiu. Ieși din cont și intră din nou."
            return
        }
        let name = showingText ? "Povestea mea" : Self.suggestedTitle(for: brief)
        if !showingText { Self.save(brief) }
        do {
            try Task.checkCancellation()
            let result = try await creator.generate(title: name, brief: showingText ? nil : brief,
                                                    ownText: showingText ? ownText : nil, voice: family.narratorId)
            try Task.checkCancellation()
            let draft = StoryDraft(source: .generated, collection: folder)
            draft.title = name
            draft.narrator = voice
            draft.audioKey = result.audioKey
            draft.text = result.text
            if !showingText {
                if let first = brief.topics.first { draft.emoji = Self.emoji(for: first) }
                if brief.prompt == Self.ideas[0].0 {
                    draft.emoji = "🦊"
                    draft.cover = UIImage(named: "StoryWorkshop")?.resized(maxSide: 800)
                }
            }
            if let url = await store.links?.url(for: result.audioKey, ref: nil) { draft.duration = await audioSeconds(url) }
            try Task.checkCancellation()
            Haptics.success()
            onReady(draft)
        } catch {
            guard !Task.isCancelled else { return }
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

private struct GeneratingView: View {
    let child: String
    let voice: String
    let reading: Bool
    let stop: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    private let night = Color(hex: 0x082A35)

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    Color.clear
                        .frame(height: max(240, proxy.size.height * 0.56))
                        .overlay {
                            Image("StoryWorkshop").resizable().scaledToFill()
                                .frame(width: proxy.size.width * 1.4)
                                .offset(x: -proxy.size.width * 0.18)
                        }
                        .clipped()
                        .overlay(LinearGradient(colors: [.clear, night], startPoint: UnitPoint(x: 0.5, y: 0.75), endPoint: .bottom))
                        .accessibilityHidden(true)
                    Image(systemName: "sparkles")
                        .font(.ktTitle).foregroundStyle(FamilyPalette.coverGold)
                        .opacity(pulse && !reduceMotion ? 0.48 : 1)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).repeatForever(), value: pulse)
                        .accessibilityHidden(true)
                    Text(reading ? "Pregătim lectura" : child.isEmpty ? "Scriem povestea" : "Scriem povestea pentru \(child)")
                        .font(.ktLargeTitle).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
                    Text("\(voice) o va citi cu voce tare. Poate dura câteva minute.")
                        .font(.ktBody).padding(.horizontal, 16)
                    Button("Oprește așteptarea", action: stop)
                        .font(.ktButton).foregroundStyle(FamilyPalette.coverGold)
                        .frame(minHeight: 44).padding(.vertical, 8)
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(FamilyPalette.coverIvory)
            }
        }
        .background(night.ignoresSafeArea())
        .onAppear { pulse = true }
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
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(FamilyPalette.stories.secondarySurface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(FamilyPalette.stories.ink.opacity(0.15)))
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
