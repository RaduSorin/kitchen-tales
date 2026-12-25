import Accessibility
import SwiftUI

/// Shared navigation, cooking session and transient feedback.
@MainActor @Observable
final class KitchenModel {
    /// Search can push both RecipeRoute and StoryRoute on either stack.
    var homePath = NavigationPath(LaunchOptions.area == .stories ? [] : RecipeRoute.initialHomePath(LaunchOptions.tab.flatMap(AppTab.init(rawValue:))))
    var recipePath = NavigationPath()
    var cooking: CookSession?
    private(set) var toast: String?
    /// "Anulează" on the message, while it shows.
    private(set) var toastUndo: (@MainActor () -> Void)?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func cook(_ recipe: Recipe, servings: Int? = nil) {
        Haptics.tap()
        cooking = CookSession(recipe: recipe, servings: servings ?? recipe.servings)
    }

    func say(_ text: String, undo: (@MainActor () -> Void)? = nil) {
        toastTask?.cancel()
        toast = text
        toastUndo = undo
        AccessibilityNotification.Announcement(text).post()
        let seconds = min(8.0, max(undo == nil ? 3.0 : 6.0, Double(text.count) / 12))
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.toast = nil
            self?.toastUndo = nil
        }
    }

    func undoToast() {
        let undo = toastUndo
        toastTask?.cancel()
        toast = nil
        toastUndo = nil
        undo?()
    }
}

struct CookSession: Identifiable, Hashable {
    let recipe: Recipe
    let servings: Int?
    var id: String { recipe.id }
}

/// Places inside the recipes navigation stacks.
enum RecipeRoute: Hashable {
    /// `from` names the photo the page grows out of (`recipeZoomSource`), nil for a plain push.
    case recipe(String, from: String? = nil)
    case category(String)
    case search
    case week
    case list

    static func initialHomePath(_ tab: AppTab?) -> [RecipeRoute] {
        switch tab {
        case .week: [.week]
        case .list: [.list]
        case .search: [.search]
        default: []
        }
    }
}

extension View {
    /// The destinations every recipes stack can open.
    func recipeDestinations() -> some View {
        navigationDestination(for: RecipeRoute.self) { route in
            switch route {
            case .recipe(let id, let from): RecipeDetailView(recipeId: id).recipeZoomPage(from)
            case .category(let name): RecipeListView(category: name)
            case .search: SearchView().storyDetailDestination()
            case .week: WeekView()
            case .list: ShoppingView()
            }
        }
    }

    /// A short message after an action in either collection.
    func kitchenToast() -> some View { modifier(KitchenToast()) }
}

/// Keep transient feedback clear of the keyboard, the shopping field and
/// both mini-player hosts. The full message is available to VoiceOver.
private struct KitchenToast: ViewModifier {
    @Environment(KitchenModel.self) private var kitchen
    @Environment(AreaModel.self) private var area
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: FamilyPalette { area.current == .stories ? .stories : .kitchen }

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let text = kitchen.toast {
                message(text)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(palette.ink.opacity(0.18)))
                    .softShadow()
                    .frame(maxWidth: 480)
                    .padding(.horizontal, FamilyLayout.gutter)
                    .padding(.top, 8)
                    .allowsHitTesting(kitchen.toastUndo != nil)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: kitchen.toast)
    }

    private func message(_ text: String) -> some View {
        HStack(spacing: 16) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .accessibilityLabel(text)
            if kitchen.toastUndo != nil {
                Button("Anulează") { kitchen.undoToast() }
                    .font(.subheadline.bold())
                    .foregroundStyle(palette.accent)
                    .frame(minHeight: 44)
            }
        }
    }
}

/// "În săptămână": today, tomorrow and the other days of this week and the next.
struct PlanDayMenu<MenuLabel: View>: View {
    let recipe: Recipe
    var servings: Int?
    @ViewBuilder let label: () -> MenuLabel
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    var body: some View {
        Menu {
            ForEach(Self.days(), id: \.self) { day in
                Button(Self.label(day)) { plan(day) }
            }
        } label: {
            label()
        }
    }

    private func plan(_ day: Date) {
        Task {
            if await store.planRecipe(recipe, on: day, servings: servings) {
                Haptics.success()
                kitchen.say("Pusă în plan: \(Self.label(day).lowercased())")
            } else {
                Haptics.warning()
                kitchen.say("Nu am putut pune în plan. Verifică internetul.")
            }
        }
    }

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
            PlanDayMenu(recipe: recipe) { Label("Pune în săptămână", systemImage: "calendar.badge.plus") }
            Button { addToList() } label: { Label("Pune în listă", systemImage: "basket") }
            let favorite = store.isFavorite(recipe.id)
            Button { Task { await store.toggleFavorite(recipe.id) } } label: {
                Label(favorite ? "Scoate din favorite" : "Pune la favorite", systemImage: favorite ? "heart.slash" : "heart")
            }
            ShareLink(item: RecipeShare.text(recipe)) { Label("Partajează", systemImage: "square.and.arrow.up") }
        } preview: {
            RecipePhoto(recipe: recipe, cornerRadius: 0)
                .frame(width: 300, height: 220)
                .environment(store)
        }
    }

    private func addToList() {
        Task {
            if let added = await store.addToShopping(recipe) {
                Haptics.success()
                kitchen.say(added == 0 ? "Sunt deja în listă" : "Am pus \(added) ingrediente în listă")
            } else {
                Haptics.warning()
                kitchen.say("Nu am putut pune în listă. Verifică internetul.")
            }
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

/// A section title with an optional gold link on the right ("Azi în meniu · Săptămâna").
struct ShelfHeader: View {
    let title: String
    var link: String?
    var action: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.ktTitle2).foregroundStyle(Theme.text)
            Spacer()
            if let link {
                Button(link, action: action)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 16)
    }
}
