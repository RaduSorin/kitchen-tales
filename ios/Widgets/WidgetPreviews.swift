#if DEBUG
import SwiftUI
import WidgetKit

/// Local fixtures only. Previewing a timeline doesn't require an App Group
/// or overwrite the snapshot that the app and the extension share.
private enum C3Preview {
    enum Sample { case planned, idea, empty, signedOut }

    static func entry(_ sample: Sample) -> KitchenEntry {
        let now = Date()
        var snapshot = WidgetSnapshot()
        switch sample {
        case .planned:
            snapshot = WidgetSamples.snapshot
        case .idea:
            snapshot.signedIn = true
            snapshot.ideas = [
                .init(id: "preview-recipe", title: "Clătite cu brânză dulce și sos de afine",
                      category: "Desert", minutes: "25 min", meta: "25 min · 4 porții",
                      why: "Preferata familiei", image: nil)
            ]
            snapshot.tonight = [
                .init(id: "preview-story", title: "Luna și licuricii de la marginea pădurii",
                      detail: "Povești de seară · 12 min", minutes: "12 min", image: nil, progress: 0.42)
            ]
        case .empty: snapshot.signedIn = true
        case .signedOut: break
        }
        return KitchenEntry(date: now, snapshot: snapshot, ideaRound: 0)
    }
}

#Preview("Rețete", as: .systemSmall) {
    TodayRecipeWidget()
} timeline: {
    C3Preview.entry(.planned)
    C3Preview.entry(.idea)
    C3Preview.entry(.empty)
}

#Preview("Plan și idei", as: .systemMedium) {
    TodayRecipeWidget()
} timeline: {
    C3Preview.entry(.planned)
    C3Preview.entry(.idea)
    C3Preview.entry(.signedOut)
}

#Preview("Povești", as: .systemSmall) {
    TonightStoryWidget()
} timeline: {
    C3Preview.entry(.idea)
    C3Preview.entry(.planned)
    C3Preview.entry(.empty)
}

#Preview("Ascultare", as: .systemMedium) {
    TonightStoryWidget()
} timeline: {
    C3Preview.entry(.idea)
    C3Preview.entry(.planned)
    C3Preview.entry(.signedOut)
}

#Preview("Cronometru") {
    let attributes = CookTimerAttributes(recipeId: "preview", title: "Clătite cu brânză dulce",
                                         stepCount: 6, photo: nil)
    let paused = CookTimerAttributes.Clock(step: 2, title: "Fierbe afinele", detail: "la foc mic",
                                           total: 180, endsAt: nil, left: 80)
    let done = CookTimerAttributes.Clock(step: 3, title: "Lasă sosul să se răcească", detail: "",
                                         total: 60, endsAt: nil, left: 0)
    VStack {
        CookLockView(attributes: attributes, clocks: [paused], isStale: false)
        CookLockView(attributes: attributes, clocks: [done], isStale: false)
        CookLockView(attributes: attributes, clocks: [paused, done], isStale: false)
    }
    .frame(width: 320)
    .background(Theme.background)
}
#endif
