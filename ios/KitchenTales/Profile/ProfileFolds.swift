import SwiftUI

/// A row of Profil that opens its most used settings under it, on the same page.
struct ProfileFold<Fields: View>: View {
    let palette: FamilyPalette
    let icon: String
    let title: String
    let line: String
    let opened: Bool
    let toggle: () -> Void
    @ViewBuilder let fields: () -> Fields

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 8) {
                    FamilyShortcut(palette: palette, icon: icon, title: title, subtitle: line, showsChevron: false)
                    Image(systemName: "chevron.right")
                        .font(.footnote.bold()).foregroundStyle(palette.muted)
                        .rotationEffect(.degrees(opened ? 90 : 0))
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(PressableStyle())
            .accessibilityValue(opened ? "Deschis" : "")
            .accessibilityIdentifier(title)
            if opened {
                VStack(alignment: .leading, spacing: 16) { fields() }
                    .foregroundStyle(palette.ink)
                    .padding(.top, 8).padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
    }
}

/// Under "Copilul": the age and how long kid mode lasts; the rest is on the child's own page.
struct ChildQuickSettings: View {
    let palette: FamilyPalette
    @Environment(ProfileStore.self) private var profile

    var body: some View {
        let s = profile.settings
        Stepper(value: age, in: 0...14) {
            HStack {
                Text("Vârsta")
                Spacer()
                Text(Self.ageLabel(s.childAge)).foregroundStyle(palette.muted).monospacedDigit()
            }
        }
        .frame(minHeight: FamilyLayout.target)
        if s.hasPin {
            VStack(alignment: .leading, spacing: 8) {
                Text("Cât ascultă, cel mult")
                FamilySections(palette: palette, items: Self.minutes(with: s.kidMinutes), selection: s.kidMinutes,
                               label: { $0.kidMinutesLabel }) { choice in
                    profile.update { $0.kidMinutes = choice }
                }
            }
        } else {
            Text("Pentru modul copil alege întâi un PIN, în setările copilului.")
                .font(.ktCallout).foregroundStyle(palette.muted)
        }
        NavigationLink(value: ProfileRoute.child) { Text("Toate setările copilului") }
            .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
    }

    /// The account keeps the year of birth, so the age moves the year.
    private var age: Binding<Int> {
        Binding(get: { profile.settings.childAge ?? 0 }, set: { value in
            let year = Calendar.current.component(.year, from: Date())
            profile.update { $0.childBirthYear = year - value }
        })
    }

    static func ageLabel(_ age: Int?) -> String {
        switch age {
        case nil: "nu e aleasă"
        case 0: "sub 1 an"
        case 1: "1 an"
        case let years?: "\(years) ani"
        }
    }

    /// The usual lengths, and the family's own one when it is another. No limit (0) comes last.
    static func minutes(with current: Int) -> [Int] {
        Set([15, 30, 45, 60, current]).sorted { ($0 == 0 ? Int.max : $0) < ($1 == 0 ? Int.max : $1) }
    }
}

/// Under "Ora de culcare": the routine, its time and its evenings.
struct BedtimeQuickSettings: View {
    let palette: FamilyPalette
    @Bindable private var bedtime = Bedtime.shared
    @State private var denied = false

    init(palette: FamilyPalette) { self.palette = palette }

    var body: some View {
        Toggle("Rutina de seară", isOn: Binding(get: { bedtime.settings.enabled }, set: { turn($0) }))
            .frame(minHeight: FamilyLayout.target)
        if bedtime.settings.enabled {
            DatePicker("Ora", selection: bedtime.clock, displayedComponents: .hourAndMinute)
            BedtimeDays(palette: palette)
            if denied {
                Text("Notificările sunt oprite pentru Bucătăria. Pornește-le din Configurări ca să primești mementoul.")
                    .font(.ktFootnote).foregroundStyle(palette.muted)
            }
        }
        NavigationLink(value: ProfileRoute.bedtime) { Text("Toate setările de seară") }
            .buttonStyle(SecondaryButtonStyle(fullWidth: true, palette: palette))
    }

    private func turn(_ on: Bool) {
        withAnimation(.snappy) { bedtime.settings.enabled = on }
        guard on else { return }
        Task { denied = !(await bedtime.requestPermission()) }
    }
}
