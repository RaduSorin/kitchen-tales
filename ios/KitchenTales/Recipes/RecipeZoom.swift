import SwiftUI

// A tapped dish photo grows into the recipe's page and shrinks back to its place, also when the
// page is dragged down (the system's zoom transition, interruptible at any moment).

extension EnvironmentValues {
    /// The namespace shared by the photos and the recipe pages of one navigation stack.
    @Entry var recipeZoom: Namespace.ID?
}

extension View {
    /// Around a NavigationStack: its dish photos can grow into recipe pages.
    func recipeZoomSpace() -> some View { modifier(RecipeZoomSpace()) }

    /// The photo a page grows from. `key` is also the `from` of its `RecipeRoute.recipe`, and must
    /// be unique on the screen ("deck-…", "favorite-…"), since a dish can be on it twice.
    func recipeZoomSource(_ key: String, cornerRadius: CGFloat) -> some View {
        modifier(RecipeZoomSource(key: key, cornerRadius: cornerRadius))
    }

    /// The recipe page: grows from the photo with this key, or slides in as usual without one.
    func recipeZoomPage(_ key: String?) -> some View { modifier(RecipeZoomPage(key: key)) }
}

private struct RecipeZoomSpace: ViewModifier {
    @Namespace private var space

    func body(content: Content) -> some View { content.environment(\.recipeZoom, space) }
}

private struct RecipeZoomSource: ViewModifier {
    let key: String
    let cornerRadius: CGFloat
    @Environment(\.recipeZoom) private var space

    @ViewBuilder func body(content: Content) -> some View {
        if let space {
            content.matchedTransitionSource(id: key, in: space) { source in
                source.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        } else {
            content
        }
    }
}

private struct RecipeZoomPage: ViewModifier {
    let key: String?
    @Environment(\.recipeZoom) private var space

    @ViewBuilder func body(content: Content) -> some View {
        if let key, let space {
            content.navigationTransition(.zoom(sourceID: key, in: space))
        } else {
            content
        }
    }
}
