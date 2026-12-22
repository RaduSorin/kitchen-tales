import SwiftUI

/// The recipes side's state shared by its tabs: the tab showing, the recipe being cooked
/// (full screen over every tab) and a short message at the bottom ("Am pus 6 ingrediente în listă").
@MainActor @Observable
final class KitchenModel {
    var tab: AppTab = LaunchOptions.tab.flatMap(AppTab.init(rawValue:)) ?? .home
    var cooking: CookSession?
    /// A recipe Spotlight or a Shortcut asked to open (the first page opens it).
    var openRecipe: String?
    /// "Planifică" was tapped on a recipe: the day sheet is open for it.
    var planning: PlanAsk?
    private(set) var toast: String?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func cook(_ recipe: Recipe, servings: Int? = nil) {
        Haptics.tap()
        cooking = CookSession(recipe: recipe, servings: servings ?? recipe.servings)
    }

    /// The same day sheet everywhere a recipe can be planned from.
    func plan(_ recipe: Recipe, servings: Int? = nil) {
        planning = PlanAsk(recipe: recipe, servings: servings)
    }

    /// Puts a recipe's ingredients on the shopping list and says how many went on it.
    func putOnList(_ recipe: Recipe, servings: Int? = nil, store: RecipeStore, skip: ((String) -> Bool)? = nil) {
        Task {
            if let added = await store.addToShopping(recipe, servings: servings, skip: skip) {
                Haptics.success()
                say(Self.addedToList(added))
            } else {
                Haptics.warning()
                say("Nu am putut pune în listă. Verifică internetul.")
            }
        }
    }

    /// "Am pus 6 ingrediente în listă".
    static func addedToList(_ n: Int) -> String {
        if n == 0 { return "Sunt deja în listă" }
        return n == 1 ? "Am pus un ingredient în listă" : "Am pus \(n) ingrediente în listă"
    }

    func say(_ text: String) {
        toastTask?.cancel()
        withAnimation(.snappy) { toast = text }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { self?.toast = nil }
        }
    }
}

struct CookSession: Identifiable, Hashable {
    let recipe: Recipe
    let servings: Int?
    var id: String { recipe.id }
}

/// Places inside the recipes navigation stacks.
enum RecipeRoute: Hashable {
    case recipe(String)
    case category(String)
    /// Every recipe, with its views and filters.
    case list
    case search
}

extension View {
    /// The destinations every recipes stack can open.
    func recipeDestinations() -> some View {
        navigationDestination(for: RecipeRoute.self) { route in
            switch route {
            case .recipe(let id): RecipeDetailView(recipeId: id)
            case .category(let name): RecipeListView(category: name)
            case .list: RecipeListView()
            case .search: SearchView()
            }
        }
    }

    /// The short message at the bottom of the recipes side.
    func kitchenToast() -> some View { modifier(KitchenToast()) }
}

private struct KitchenToast: ViewModifier {
    @Environment(KitchenModel.self) private var kitchen

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text = kitchen.toast {
                Text(text)
                    .font(.kt(.subheadline, .semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.12)))
                    .padding(.bottom, 100)
                    // Only a message: taps go through to the button under it.
                    .allowsHitTesting(false)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }
}

/// A recipe to put on a day: the day sheet opens for it, over any recipes tab.
struct PlanAsk: Identifiable, Hashable {
    let recipe: Recipe
    var servings: Int?
    var id: String { recipe.id }
}

extension RecipeText {
    /// "1 porție", "4 porții", "20 de porții".
    static func portions(_ n: Int) -> String { TodayIdeas.count(n, "1 porție", "porții") }
}

/// The days a dish can move to.
enum PlanDays {
    /// Today and the next 7 days.
    static func days(from now: Date = Date()) -> [Date] {
        let start = Calendar.current.startOfDay(for: now)
        return (0..<8).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
    }

    static func label(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Azi" }
        if Calendar.current.isDateInTomorrow(day) { return "Mâine" }
        return RecipeText.dayName(day)
    }
}

extension View {
    /// Long press on a recipe: cook, plan, shopping list, favourite, share.
    func recipeContextMenu(_ recipe: Recipe) -> some View { modifier(RecipeContextMenu(recipe: recipe)) }
}

private struct RecipeContextMenu: ViewModifier {
    let recipe: Recipe
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    func body(content: Content) -> some View {
        content.contextMenu {
            Button { kitchen.cook(recipe) } label: { Label("Gătește pas cu pas", systemImage: "play.fill") }
            Button { kitchen.plan(recipe) } label: { Label("Planifică", systemImage: "calendar.badge.plus") }
            Button { kitchen.putOnList(recipe, store: store) } label: { Label("Pune în listă", systemImage: "cart.badge.plus") }
            let favorite = store.isFavorite(recipe.id)
            Button { Task { await store.toggleFavorite(recipe.id) } } label: {
                Label(favorite ? "Scoate din favorite" : "Pune la favorite", systemImage: favorite ? "heart.slash" : "heart")
            }
            ShareLink(item: RecipeShare.text(recipe)) { Label("Trimite", systemImage: "square.and.arrow.up") }
        } preview: {
            RecipePhoto(recipe: recipe, cornerRadius: 0)
                .frame(width: 300, height: 220)
                .environment(store)
        }
    }

}

/// The recipe as text, for Messages, WhatsApp or Notes.
enum RecipeShare {
    static func text(_ r: Recipe) -> String {
        var parts = [r.title]
        if !r.detailLine.isEmpty { parts.append(r.detailLine) }
        if !r.ingredients.isEmpty { parts.append("Ingrediente:\n" + r.ingredients.map { "• \($0)" }.joined(separator: "\n")) }
        if !r.steps.isEmpty { parts.append("Pași:\n" + r.steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")) }
        return parts.joined(separator: "\n\n")
    }
}
