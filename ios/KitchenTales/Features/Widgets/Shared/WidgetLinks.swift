import Foundation

/// A widget opens the item it actually shows. An empty card is a navigation
/// shortcut and must never implicitly start playback or the bedtime routine.
enum WLinks {
    static let week = URL(string: "kitchentales://week")
    static let list = URL(string: "kitchentales://list")
    static let stories = URL(string: "kitchentales://stories")

    static func story(_ id: String?) -> URL? {
        guard let id, !id.isEmpty else { return stories }
        return URL(string: "kitchentales://story")?.appending(component: id)
    }

    static func recipe(planned: String?, idea: String?, showsIdeas: Bool) -> URL? {
        guard let id = planned ?? (showsIdeas ? idea : nil), !id.isEmpty else { return week }
        return URL(string: "kitchentales://recipe")?.appending(component: id)
    }

    static func cook(_ step: Int) -> URL? { URL(string: "kitchentales://cook/\(step)") }
}
