import SwiftUI

// The cover that grows into the story's page

private struct StoryZoomKey: EnvironmentKey {
    static var defaultValue: Namespace.ID? { nil }
}

extension EnvironmentValues {
    /// The namespace of the page's covers that open with the zoom (nil: the usual push).
    var storyZoom: Namespace.ID? {
        get { self[StoryZoomKey.self] }
        set { self[StoryZoomKey.self] = newValue }
    }
}

/// Marks a cover as the place the story's page grows from.
struct StoryZoomSource: ViewModifier {
    let id: String?
    @Environment(\.storyZoom) private var zoom

    @ViewBuilder func body(content: Content) -> some View {
        if let id, let zoom {
            content.matchedTransitionSource(id: id, in: zoom)
        } else {
            content
        }
    }
}
