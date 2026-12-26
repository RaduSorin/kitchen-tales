import SwiftUI

/// How far the page over the picture is scrolled. Apart from the page, so that only the picture is
/// drawn again while a finger scrolls.
@MainActor @Observable
final class WorkshopScroll {
    var y: CGFloat = 0
}

/// Where the parts of the fox picture land for a given size, apart from the view to be tested.
struct WorkshopFrame: Equatable {
    /// The picture is 3:2, with the fox on the right.
    static let ratio: CGFloat = 1.5
    static let focus: CGFloat = 0.78

    let tall: CGFloat
    let wide: CGFloat
    let shift: CGFloat

    init(width: CGFloat, height: CGFloat) {
        tall = max(height, width / Self.ratio)
        wide = tall * Self.ratio
        shift = -(wide - width) * Self.focus
    }

    /// The firefly, in the picture's own coordinates.
    var firefly: CGPoint { CGPoint(x: wide * 0.613, y: tall * 0.325) }
}

/// The fox and the firefly, one picture through the whole flow: the top of the form, then the whole
/// screen while the story is written.
struct StoryWorkshopPicture: View {
    let width: CGFloat
    /// The height it has over the form, and on the whole page.
    let header: CGFloat
    let page: CGFloat
    let full: Bool
    let scroll: WorkshopScroll

    var body: some View {
        let y = full ? 0 : scroll.y
        // Pulled down, the picture stretches with the finger; scrolled up, it leaves slower than the page.
        let height = full ? page * 0.82 : header + max(0, -y)
        let lift = -max(0, y) * 0.5
        let frame = WorkshopFrame(width: width, height: height)
        Image("StoryWorkshop").resizable()
            .frame(width: frame.wide, height: frame.tall)
            .overlay { if full { FireflyGlow().position(frame.firefly) } }
            .offset(x: frame.shift)
            .frame(width: max(width, 1), height: max(height, 1), alignment: .topLeading)
            .clipped()
            .overlay { shade }
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .offset(y: lift)
            .accessibilityHidden(true)
    }

    /// Behind the title of the form; the whole picture stays clear.
    private var shade: some View {
        LinearGradient(colors: [.black.opacity(full ? 0.2 : 0.64), .clear], startPoint: .leading, endPoint: .trailing)
    }
}

/// The firefly's light breathes while the story is being written.
private struct FireflyGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bright = false

    var body: some View {
        let breath: Animation? = reduceMotion ? nil : .easeInOut(duration: 1.6).repeatForever()
        RadialGradient(colors: [FamilyPalette.coverGold.opacity(0.7), .clear], center: .center, startRadius: 0, endRadius: 80)
            .frame(width: 160, height: 160)
            .scaleEffect(bright ? 1.1 : 0.8)
            .opacity(bright ? 0.9 : 0.25)
            .animation(breath, value: bright)
            .onAppear { bright = true }
    }
}

/// Under the picture while the story is written.
struct StoryWritingView: View {
    let child: String
    let voice: String
    let reading: Bool
    let page: CGFloat
    let stop: () -> Void
    static let night = Color(hex: 0x082A35)

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Color.clear.frame(height: max(240, page * 0.6))
                Text(Self.heading(child: child, reading: reading))
                    .font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                Text("\(voice) o va citi cu voce tare. Poate dura câteva minute.")
                    .font(.ktBody)
                Button("Oprește așteptarea", action: stop)
                    .font(.ktButton).foregroundStyle(FamilyPalette.coverGold)
                    .frame(minHeight: 44).padding(.vertical, 8)
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .foregroundStyle(FamilyPalette.coverIvory)
        }
    }

    static func heading(child: String, reading: Bool) -> String {
        if reading { return "Pregătim lectura" }
        return child.isEmpty ? "Scriem povestea" : "Scriem povestea pentru \(child)"
    }
}
