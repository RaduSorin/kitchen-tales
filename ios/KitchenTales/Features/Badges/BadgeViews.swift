import SwiftUI
import UIKit

extension Image {
    /// A picture from Resources/Badges. They are plain PNG files in the bundle, which SwiftUI's
    /// `Image(_ name:)` does not look for (it reads only the asset catalog), so they go through UIImage.
    @MainActor static func badgeArt(_ name: String) -> Image {
        if let cached = BadgeArtCache.images[name] { return Image(uiImage: cached) }
        guard let image = UIImage(named: name) else { return Image(systemName: "questionmark") }
        BadgeArtCache.images[name] = image
        return Image(uiImage: image)
    }
}

@MainActor private enum BadgeArtCache {
    static var images: [String: UIImage] = [:]
}

/// A small, steady tilt per badge (the web's tiltOf), so the album looks stuck by hand.
func badgeTilt(_ id: String, range: Int = 4) -> Double {
    var h = 0
    for unit in id.utf16 { h = (h * 31 + Int(unit)) % 997 }
    let t = h % (2 * range + 1) - range
    return Double(t != 0 ? t : (h % 2 == 1 ? 2 : -2))
}

/// The drawing of a badge, the web's own picture. A stamp sits in a 150×124 box (its postmark
/// sticks out on the right once earned), so a grid of stamps lines up; a sticker is square.
struct BadgeArt: View {
    let badge: Badge
    var earned: Date?
    /// A stamp without its postmark (small rows).
    var plain = false
    /// Missing stamps drawn for the passport's light paper.
    var onPaper = false

    var body: some View {
        if badge.kind == .sticker {
            Image.badgeArt(badge.image(earned: earned != nil))
                .resizable().scaledToFit()
        } else if plain {
            Image.badgeArt(badge.image(earned: true))
                .resizable().aspectRatio(120 / 124, contentMode: .fit)
        } else {
            let picture = Image.badgeArt(badge.image(earned: earned != nil, onPaper: onPaper))
            Canvas { ctx, size in
                let s = size.width / 150
                let stamp = ctx.resolve(picture)
                if let earned {
                    Postmark.draw(&ctx, scale: s, tilt: badgeTilt(badge.id), date: earned, color: Color(red: 242 / 255, green: 200 / 255, blue: 121 / 255).opacity(0.75), clip: false)
                    ctx.draw(stamp, in: CGRect(x: 0, y: 0, width: 120 * s, height: 124 * s))
                    Postmark.draw(&ctx, scale: s, tilt: badgeTilt(badge.id), date: earned, color: Color(red: 42 / 255, green: 28 / 255, blue: 12 / 255).opacity(0.8), clip: true)
                } else {
                    ctx.draw(stamp, in: CGRect(x: 0, y: 0, width: 120 * s, height: 124 * s))
                }
            }
            .aspectRatio(150 / 124, contentMode: .fit)
        }
    }
}

/// The round postmark with the day the stamp was earned: rings, the app's name around, the
/// date in the middle and wavy lines to the right (the web's postmark() in art.ts).
enum Postmark {
    private static let months = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]

    static func draw(_ base: inout GraphicsContext, scale s: CGFloat, tilt: Double, date: Date, color: Color, clip: Bool) {
        var ctx = base
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 60, y: 62)
        ctx.rotate(by: .degrees(tilt))
        ctx.translateBy(x: -60, y: -62)
        if clip { ctx.clip(to: Path(roundedRect: CGRect(x: 19, y: 6, width: 82, height: 112), cornerRadius: 3)) }
        let cx: CGFloat = 96, cy: CGFloat = 26, r: CGFloat = 21
        let shading = GraphicsContext.Shading.color(color)
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)), with: shading, lineWidth: 1.4)
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - 11.5, y: cy - 11.5, width: 23, height: 23)), with: shading, lineWidth: 0.9)
        for k in stride(from: -1.5, through: 1.5, by: 1.0) {
            var wave = Path()
            var x = cx + r + 3
            let y = cy + CGFloat(k) * 8
            wave.move(to: CGPoint(x: x, y: y))
            for i in 0..<5 {
                wave.addQuadCurve(to: CGPoint(x: x + 9, y: y), control: CGPoint(x: x + 4.5, y: y + (i % 2 == 0 ? -4 : 4)))
                x += 9
            }
            ctx.stroke(wave, with: shading, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
        // The name around, from the left over the top, on a 16.2 circle.
        let ring: CGFloat = 16.2
        var along: CGFloat = 0
        for ch in "BUCĂTĂRIA CU POVEȘTI · TIMBRU NOU ·" {
            let glyph = ctx.resolve(Text(String(ch)).font(.custom(AppFont.bodyBold, fixedSize: 3.9)).foregroundStyle(color))
            let w = glyph.measure(in: CGSize(width: 20, height: 20)).width
            let mid = along + w / 2
            along += w + 0.9
            guard mid < 2 * .pi * ring else { break }
            let a = Double.pi + Double(mid / ring)
            var g = ctx
            g.translateBy(x: cx + ring * CGFloat(cos(a)), y: cy + ring * CGFloat(sin(a)))
            g.rotate(by: .radians(a + .pi / 2))
            g.draw(glyph, at: .zero, anchor: UnitPoint(x: 0.5, y: 0.78))
        }
        let cal = Calendar.current
        let day = "\(cal.component(.day, from: date)) \(months[cal.component(.month, from: date) - 1])"
        ctx.draw(ctx.resolve(Text(day).font(.custom(AppFont.bodyBold, fixedSize: 5.6)).foregroundStyle(color)),
                 at: CGPoint(x: cx, y: cy - 0.5), anchor: UnitPoint(x: 0.5, y: 0.78))
        ctx.draw(ctx.resolve(Text(String(cal.component(.year, from: date))).font(.custom(AppFont.bodySemibold, fixedSize: 4.4)).foregroundStyle(color)),
                 at: CGPoint(x: cx, y: cy + 5.5), anchor: UnitPoint(x: 0.5, y: 0.78))
    }
}

struct PinDate: View {
    let date: Date
    var body: some View {
        Label(date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "ro_RO"))),
              systemImage: "calendar").font(.subheadline.weight(.semibold))
    }
}

struct PinDisplay: View {
    let key: String
    var award = false
    /// A surprise not found yet: grey, with no glow.
    var locked = false
    /// With the day it was earned, a finger can turn the pin around: the day is on its back.
    var day: Date? = nil

    var body: some View {
        ZStack {
            RadialGradient(colors: [FamilyPalette.coverGold.opacity(0.43), .clear],
                           center: .center, startRadius: 10, endRadius: 165)
                .opacity(locked ? 0 : 1)
            pin.padding(award ? 40 : 54)
            ForEach(0..<(locked ? 0 : 10), id: \.self) { i in
                Image(systemName: "sparkle")
                    .font(.system(size: CGFloat([20, 10, 15, 9][i % 4])))
                    .foregroundStyle(award ? FamilyPalette.coverGold : Color(hex: 0xC08A31))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .rotationEffect(.degrees(Double(i * 36 + 10)))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 320)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var pin: some View {
        let front = EnamelPin(key: key, medallion: award, saturation: locked ? 0.12 : 1, opacity: locked ? 0.5 : 1)
            .rotationEffect(.degrees(-5))
        if let day { PinTurntable(day: day) { front } } else { front }
    }
}

struct BadgeSheet: View {
    let badge: Badge
    var visit: (() -> Void)? = nil
    @Environment(BadgeStore.self) private var badges
    @Environment(\.dismiss) private var dismiss
    @State private var replay = false
    @State private var showsHow = false
    private var palette: FamilyPalette { badge.book.palette }

    var body: some View {
        let status = PinStatus(badge, badges.state)
        Group {
            if replay {
                PinMoment(badge: badge, replay: true) { show in
                    if show { goToBook() } else { replay = false }
                }
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        HStack {
                            Text(badge.group).font(.headline).foregroundStyle(palette.muted)
                            Spacer()
                            Button { dismiss() } label: {
                                Image(systemName: "xmark").font(.headline)
                                    .frame(width: 44, height: 44).background(palette.secondarySurface, in: Circle())
                            }
                            .accessibilityLabel("Închide")
                        }
                        Label(status.earned ? "Insignă obținută" : status.hidden ? "Insignă secretă" : "În lucru",
                              systemImage: status.earned ? "checkmark.circle" : status.hidden ? "lock" : "target")
                            .textCase(.uppercase).tracking(1.3).font(.footnote.bold()).foregroundStyle(palette.accent)
                            .padding(.top, 16)
                        PinDisplay(key: status.picture, locked: status.hidden, day: badges.earnedDate(badge))
                        Text(status.name).font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                        Text(status.hidden ? "Darul rămâne împachetat până îl descoperi." : badge.how)
                            .font(.ktBody).fixedSize(horizontal: false, vertical: true)
                        if status.hidden { secretHow }
                        if let day = badges.earnedDate(badge) {
                            PinDate(date: day).foregroundStyle(palette.muted)
                            Text("Întoarce insigna cu degetul.").font(.ktFootnote).foregroundStyle(palette.muted)
                                .accessibilityHidden(true)
                        } else if !status.hidden && status.need > 1 {
                            Text(status.progress).font(.headline.monospacedDigit())
                            ProgressView(value: status.fraction).tint(palette.accent).accessibilityHidden(true)
                            if status.have == status.need && badge.listen {
                                Text("Poți primi câte o insignă de ascultare pe seară.").font(.ktFootnote)
                            }
                        }
                    }
                    .padding(16).frame(maxWidth: 510).frame(maxWidth: .infinity)
                }
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 8) {
                        if status.earned {
                            Button { replay = true } label: {
                                Label("Revezi momentul", systemImage: "sparkles")
                            }.buttonStyle(PrimaryButtonStyle(fullWidth: true, palette: palette))
                        }
                        if visit != nil {
                            Button(badge.book.action, action: goToBook)
                                .font(.headline).foregroundStyle(palette.accent).frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                    .frame(maxWidth: 510)
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(palette.ink)
                .paperGround(palette)
            }
        }
        .onAppear {
            if badges.waiting(badge) { badges.markSeen(badge.id) }
        }
    }

    /// How to get a surprise, only when asked for.
    @ViewBuilder private var secretHow: some View {
        if showsHow {
            VStack(spacing: 4) {
                Text("Cum o primești").font(.footnote.bold()).foregroundStyle(palette.accent)
                Text(badge.how).font(.ktBody).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity)
            .background(palette.secondarySurface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .accessibilityElement(children: .combine)
        } else {
            Button { showsHow = true } label: {
                Label("Arată ce trebuie să faci", systemImage: "eye")
            }
            .buttonStyle(SecondaryButtonStyle(palette: palette))
        }
    }

    private func goToBook() {
        visit?()
        dismiss()
    }
}
