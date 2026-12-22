import SwiftUI

/// Writes the widgets' copy when anything they show changes, and when the app goes away.
struct WidgetSyncing: ViewModifier {
    let recipes: RecipeStore
    let stories: StoryStore
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task(id: signature) { WidgetSync.update(recipes: recipes, stories: stories) }
            .onChange(of: scenePhase) {
                if scenePhase == .background { WidgetSync.update(recipes: recipes, stories: stories) }
            }
    }

    private var signature: Int {
        let bedtime = Bedtime.shared.settings
        var h = Hasher()
        // Editing a name or cover leaves the ids and the counts unchanged.
        // Observe the card fields without hashing full stories and instructions.
        for story in stories.stories {
            h.combine(story.id)
            h.combine(story.title)
            h.combine(story.collection)
            h.combine(story.durationSec)
            h.combine(story.coverKey)
        }
        for recipe in recipes.recipes {
            h.combine(recipe.id)
            h.combine(recipe.title)
            h.combine(recipe.minutes)
            h.combine(recipe.servings)
            h.combine(recipe.category)
            h.combine(recipe.photoKey)
        }
        h.combine(recipes.logs)
        h.combine(recipes.plan)
        h.combine(recipes.shopping.filter { !$0.checked }.count)
        h.combine(bedtime.enabled)
        h.combine(bedtime.days)
        h.combine(bedtime.hour * 60 + bedtime.minute)
        h.combine(bedtime.folder)
        return h.finalize()
    }
}
