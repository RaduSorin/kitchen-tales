import SwiftUI

/// A pin that turns under the finger, like a real one: it follows the drag, carries on with the
/// flick and stops on a face. The back shows the day it was earned.
struct PinTurntable<Front: View>: View {
    let day: Date
    @ViewBuilder let front: Front
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0
    /// The angle when the finger came down; nil while nothing drags.
    @State private var held: Double?
    /// A drag that began up or down belongs to the page.
    @State private var ignored = false

    var body: some View {
        Color.clear
            .modifier(PinTurn(angle: angle, front: front, back: PinBack(day: day)))
            .contentShape(Circle())
            .simultaneousGesture(turn)
    }

    private var turn: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                if held == nil, !ignored {
                    if abs(value.translation.width) > abs(value.translation.height) { held = angle } else { ignored = true }
                }
                guard let held else { return }
                angle = held + PinSpin.degrees(value.translation.width)
            }
            .onEnded { value in
                defer { held = nil; ignored = false }
                guard let held else { return }
                let rest = PinSpin.rest(from: held, width: value.translation.width,
                                        predicted: value.predictedEndTranslation.width)
                Haptics.select()
                withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.78)) { angle = rest }
            }
    }
}

enum PinSpin {
    static func degrees(_ width: CGFloat) -> Double { Double(width) * 0.8 }

    /// The face it stops on, at most one full turn from where the finger took it.
    static func rest(from start: Double, width: CGFloat, predicted: CGFloat) -> Double {
        let face = (start / 180).rounded() * 180
        // A flick carries on, but only part of the system's long prediction: a scroll's glide is too much here.
        let end = start + degrees(width + (predicted - width) * 0.6)
        return min(face + 360, max(face - 360, (end / 180).rounded() * 180))
    }

    static func showsFront(_ angle: Double) -> Bool { cos(angle * .pi / 180) >= 0 }
}

/// Swaps the faces at the edge while it turns. It narrows the pin instead of using a 3D rotation,
/// which would flatten the pin first and show the white square around it on paper.
private struct PinTurn<Front: View>: ViewModifier, Animatable {
    var angle: Double
    let front: Front
    let back: PinBack

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        let width = max(0.02, abs(cos(angle * .pi / 180)))
        content.overlay {
            Group {
                if PinSpin.showsFront(angle) { front } else { back }
            }
            .scaleEffect(x: width, y: 1)
        }
    }
}

private struct PinBack: View {
    let day: Date

    var body: some View {
        let ink = Color(hex: 0x4B2F10)
        let gold = RadialGradient(colors: [Color(hex: 0xFFF6DC), Color(hex: 0xE8C988), Color(hex: 0xC99C4C)],
                                  center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: 190)
        Circle().fill(gold)
            .overlay { Circle().strokeBorder(Color(hex: 0xB98A3C), lineWidth: 5) }
            .overlay { Circle().inset(by: 5).strokeBorder(Color(hex: 0xF6E2B4), lineWidth: 3) }
            .overlay {
                VStack(spacing: 4) {
                    Text("Obținută").font(.system(size: 15, weight: .semibold))
                    Text(text(.dateTime.day().month(.abbreviated))).font(.system(size: 24, weight: .bold))
                    Text(text(.dateTime.year())).font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(ink)
            }
    }

    private func text(_ style: Date.FormatStyle) -> String {
        day.formatted(style.locale(Locale(identifier: "ro_RO")))
    }
}
