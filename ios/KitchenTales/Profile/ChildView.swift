import SwiftUI

/// "Despre copil" and "Modul copil" on one page, in cards like the web: what the stories know
/// about the child, then kid mode (the button that starts it, time, folders, volume ceiling,
/// Face ID or PIN to leave), Seara, and two tips that open in place.
struct ChildView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(StoryStore.self) private var stories
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area
    @Environment(\.profileNight) private var night
    @State private var name = ""
    @State private var settingPin = false

    private static let minuteChoices = [10, 15, 20, 30, 45, 60, 90, 0]

    var body: some View {
        let s = profile.settings
        ProfilePage(title: s.childName.isEmpty ? "Copilul" : s.childName) {
            Section {
                LabeledContent("Prenume") {
                    TextField("Prenume", text: $name)
                        .multilineTextAlignment(.trailing)
                        .font(.ktBody)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                        .onSubmit(saveName)
                        .onChange(of: name) { saveName() }
                }
                Picker("Fetiță sau băiețel", selection: Binding(get: { s.childGender ?? "" }, set: { v in profile.update { $0.childGender = v.isEmpty ? nil : v } })) {
                    Text("Fetiță").tag("girl")
                    Text("Băiețel").tag("boy")
                }
                Picker("Anul nașterii", selection: Binding(get: { s.childBirthYear ?? 0 }, set: { v in profile.update { $0.childBirthYear = v == 0 ? nil : v } })) {
                    Text("Nu spun").tag(0)
                    ForEach(years, id: \.self) { year in Text(verbatim: "\(year) · \(ageLabel(year))").tag(year) }
                }
                Toggle("Știe să citească", isOn: Binding(get: { s.childCanRead }, set: { v in profile.update { $0.childCanRead = v } }))
            } header: {
                header("Despre copil")
            } footer: {
                Text("Poveștile noi țin cont de vârstă și de nume.")
                    .foregroundStyle((night ? FamilyPalette.stories : .kitchen).muted)
            }
            .profileRows(night)

            kidModeSection

            Section {
                NavigationLink(value: ProfileRoute.bedtime) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ora de culcare").font(.ktBody)
                        Text(bedtimeSummary).font(.ktFootnote).foregroundStyle(Theme.muted)
                    }
                }
            } header: {
                header("Seara")
            }
            .profileRows(night)

            Section {
                DisclosureGroup("Cum funcționează") {
                    KidTips(lines: Self.howItWorks)
                }
                DisclosureGroup("Ca să nu poată ieși deloc din aplicație") {
                    KidTips(lines: Self.guidedAccess, numbered: true)
                }
            }
            .font(.ktCallout)
            .tint(Theme.muted)
            .listRowBackground(Color.clear)
        }
        .onAppear { name = profile.settings.childName }
        .sheet(isPresented: $settingPin) { NewPinSheet { profile.setPin($0) } }
    }

    // MARK: Kid mode rows

    /// The "Modul copil" card, as on the web: what it does and the gold button first, then its
    /// settings (only once there is a PIN).
    @ViewBuilder private var kidModeSection: some View {
        let s = profile.settings
        Section {
            KidModeIntro(hasPin: s.hasPin, startLabel: startLabel, choosePin: { settingPin = true }, start: give)
            if s.hasPin {
                Picker("Timp", selection: Binding(get: { s.kidMinutes }, set: { v in profile.update { $0.kidMinutes = v } })) {
                    ForEach(Self.minuteChoices, id: \.self) { m in Text(m.kidMinutesLabel).tag(m) }
                }
                .font(.ktBody)
                NavigationLink {
                    KidFoldersView()
                } label: {
                    LabeledContent("Dosare", value: Self.folderSummary(selected: s.kidFolders, available: stories.allFolders))
                }
                NavigationLink {
                    KidVolumeView()
                } label: {
                    LabeledContent("Volum maxim", value: volumeSummary)
                }
                if let biometry = ParentCheck.biometryName {
                    Picker("Ieșire", selection: $faceID) {
                        Text("\(biometry) sau PIN").tag(true)
                        Text("Doar PIN").tag(false)
                    }
                }
                Button { settingPin = true } label: {
                    LabeledContent("Schimbă PIN-ul", value: "••••").foregroundStyle(Theme.text)
                }
            }
            Toggle("Vibrație la răsfoit", isOn: shelfClick)
        } header: {
            header("Modul copil")
        }
        .profileRows(night)
    }

    @AppStorage(KidSafety.faceIDKey) private var faceID = true
    @AppStorage(KidSafety.volumeKey) private var volume = KidSafety.defaultVolume
    @AppStorage(KidSafety.volumeAlwaysKey) private var volumeAlways = false

    private var startLabel: String {
        let name = profile.settings.childName
        return name.isEmpty ? "Dă-i telefonul copilului" : "Dă-i telefonul \(Self.dative(name))"
    }

    static func folderSummary(selected: [String], available: [String]) -> String {
        guard !selected.isEmpty else { return "Toate dosarele" }
        let picked = selected.filter { available.contains($0) }
        guard !picked.isEmpty else { return "Niciun dosar disponibil" }
        return picked.count == 1 ? picked[0] : "\(picked.count) din \(available.count)"
    }

    private var volumeSummary: String {
        KidSafety.volumeSummary(cap: volume >= 0.995 ? nil : volume, onlyInHeadphones: !volumeAlways)
    }

    static let howItWorks = [
        "Copilul vede doar poveștile, fără ștergere, mutare sau rețete.",
        "La final, povestea începută se termină dacă mai are cel mult 5 minute, apoi aplicația se blochează.",
        "Ca să ieși: apasă lacătul de sus și uită-te la telefon (Face ID) sau scrie PIN-ul.",
        "PIN-ul și alegerile se salvează în cont; modul copil, Face ID și volumul sunt doar pe acest telefon.",
    ]

    static let guidedAccess = [
        "Configurări › Accesibilitate › Acces ghidat: pornește-l și alege un cod.",
        "Deschide aplicația, pornește modul copil, apoi apasă de 3 ori butonul lateral și alege Pornește.",
        "Ca să ieși: apasă de 3 ori butonul lateral și scrie codul.",
        "Tot acolo, la Opțiuni, poți opri butoanele de volum.",
    ]

    private var bedtimeSummary: String {
        let s = Bedtime.shared.settings
        return s.enabled ? "\(Bedtime.timeLabel(s)) · \(Bedtime.daysLabel(s.days))" : "oprită"
    }

    @AppStorage(PhoneSettings.shelfClickKey) private var shelfClickStored = true
    private var shelfClick: Binding<Bool> { $shelfClickStored }

    private var years: [Int] {
        let now = Calendar.current.component(.year, from: Date())
        return Array((now - 14)...now).reversed()
    }

    private func ageLabel(_ year: Int) -> String {
        let age = Calendar.current.component(.year, from: Date()) - year
        return age == 0 ? "sub 1 an" : age == 1 ? "1 an" : "\(age) ani"
    }

    private func header(_ text: String) -> some View {
        Text(text).textCase(nil).font(.ktTitle3).foregroundStyle(Theme.text)
    }

    private func saveName() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        profile.update { $0.childName = clean }
    }

    /// "Anei", "lui Matei": good enough for the button; other names keep "copilului".
    static func dative(_ name: String) -> String {
        if name.hasSuffix("a") { return String(name.dropLast()) + "ei" }
        return "lui \(name)"
    }

    private func give() {
        Haptics.success()
        stories.kidFolders = profile.settings.kidFolders
        kid.start(minutes: profile.settings.kidMinutes)
        area.current = .stories
    }
}

/// Which story folders the child may see (none picked = all).
private struct KidFoldersView: View {
    @Environment(ProfileStore.self) private var profile
    @Environment(StoryStore.self) private var stories
    @Environment(\.profileNight) private var night

    @State private var confirmAll = false

    var body: some View {
        let picked = Set(profile.settings.kidFolders)
        let available = stories.allFolders
        let missing = picked.subtracting(available).sorted()
        ProfilePage(title: "Dosare pentru copil") {
            Section {
                Button { confirmAll = true } label: { row("Toate dosarele", on: picked.isEmpty) }
                    .disabled(picked.isEmpty)
            } footer: {
                Text("Fără dosare bifate, copilul vede toate poveștile, inclusiv din dosarele adăugate pe viitor.")
                    .foregroundStyle((night ? FamilyPalette.stories : .kitchen).muted)
            }
            .profileRows(night)
            Section("Alege doar anumite dosare") {
                ForEach(available, id: \.self) { name in
                    choice(name, picked: picked)
                }
            }
            .profileRows(night)
            if !missing.isEmpty {
                Section {
                    ForEach(missing, id: \.self) { name in
                        choice(name, picked: picked)
                    }
                } header: {
                    Text("Dosare indisponibile")
                } footer: {
                    Text("Aceste dosare sunt încă în selecție. Dacă sunt singurele bifate, copilul nu vede nicio poveste.")
                    .foregroundStyle((night ? FamilyPalette.stories : .kitchen).muted)
                }
                .profileRows(night)
            }
        }
        .alert("Permiți toate dosarele?", isPresented: $confirmAll) {
            Button("Permite toate dosarele") { profile.update { $0.kidFolders = [] } }
            Button("Renunță", role: .cancel) {}
        } message: {
            Text("Copilul va avea acces și la poveștile din dosarele noi.")
        }
    }

    private func choice(_ name: String, picked: Set<String>) -> some View {
        Button {
            if picked.count == 1 && picked.contains(name) {
                confirmAll = true
            } else {
                profile.update { s in
                    if picked.contains(name) { s.kidFolders.removeAll { $0 == name } }
                    else { s.kidFolders.append(name) }
                }
                Haptics.select()
            }
        } label: { row(name, on: picked.contains(name)) }
    }

    private func row(_ title: String, on: Bool) -> some View {
        HStack {
            Text(title).font(.ktBody).foregroundStyle(Theme.text)
            Spacer()
            if on {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.accent)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.22), value: on)
        .frame(minHeight: FamilyLayout.target)
        .accessibilityAddTraits(on ? .isSelected : [])
        .contentShape(Rectangle())
    }
}

/// Two rounds of four digits; the PIN is saved only when both match.
struct NewPinSheet: View {
    let onDone: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var first: String?
    @State private var message: String?
    @State private var shakes = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                PinPad(title: first == nil ? "Alege un PIN de 4 cifre" : "Scrie-l încă o dată", message: message, shakes: shakes) { pin in
                    if let first {
                        if first == pin {
                            onDone(pin)
                            Haptics.success()
                            dismiss()
                        } else {
                            self.first = nil
                            shakes += 1
                            message = "Nu se potrivesc. Începe din nou."
                            Haptics.warning()
                        }
                    } else {
                        first = pin
                        message = "Cu el ieși din modul copil."
                    }
                }
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .paperGround()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Renunță") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}

/// Four dots and a number pad; calls `onPin` when four digits are in, then clears.
struct PinPad: View {
    let title: String
    var message: String?
    var disabled = false
    /// Kid mode: the empty key bottom left tries Face ID again.
    var faceAction: (() -> Void)?
    var palette: FamilyPalette = .kitchen
    /// Each wrong PIN adds one and the dots shake.
    var shakes = 0
    let onPin: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var digits = ""

    var body: some View {
        VStack(spacing: 24) {
            Text(title).font(.ktTitle2).foregroundStyle(palette.ink).multilineTextAlignment(.center)
            HStack(spacing: 16) {
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .strokeBorder(palette.accent, lineWidth: 2)
                        .background(Circle().fill(i < digits.count ? palette.accent : .clear))
                        .frame(width: 16, height: 16)
                }
            }
            .animation(.snappy(duration: 0.18), value: digits.count)
            .phaseAnimator([CGFloat(0), -12, 10, -7, 4, 0], trigger: reduceMotion ? 0 : shakes) { dots, x in
                dots.offset(x: x)
            } animation: { _ in .easeInOut(duration: 0.07) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("PIN")
            .accessibilityValue("\(digits.count) din 4 cifre introduse")
            Text(message ?? " ").font(.ktFootnote).foregroundStyle(palette.muted).multilineTextAlignment(.center).frame(minHeight: 34)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 44), spacing: 16), count: 3), spacing: 16) {
                ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"], id: \.self) { key in
                    if key.isEmpty, let faceAction {
                        Button { faceAction() } label: {
                            Image(systemName: ParentCheck.symbol)
                                .font(.system(size: 30, weight: .regular))
                                .foregroundStyle(palette.accent)
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(ParentCheck.biometryName ?? "Face ID")
                    } else if key.isEmpty {
                        Color.clear.frame(maxWidth: .infinity, minHeight: 64)
                    } else {
                        Button { press(key) } label: {
                            Text(key)
                                .font(.system(.title, design: .rounded))
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                                .foregroundStyle(palette.ink)
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .background(Circle().fill(key == "⌫" ? Color.clear : palette.accent.opacity(0.12)))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(key == "⌫" ? "Șterge" : key)
                    }
                }
            }
            .frame(maxWidth: 300)
            .disabled(disabled || digits.count == 4)
            .opacity(disabled ? 0.4 : 1)
        }
        .padding(FamilyLayout.gutter)
        .frame(maxWidth: .infinity)
    }

    private func press(_ key: String) {
        guard !disabled, digits.count < 4 else { return }
        Haptics.tap()
        if key == "⌫" { if !digits.isEmpty { digits.removeLast() }; return }
        digits += key
        if digits.count == 4 {
            let pin = digits
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                digits = ""
                onPin(pin)
            }
        }
    }
}
