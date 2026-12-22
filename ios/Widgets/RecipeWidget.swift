import AppIntents
import SwiftUI
import WidgetKit

/// "Ce gătim azi": today's plan from Săptămâna (and tomorrow's), or an idea when nothing is planned.
struct TodayRecipeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.recipe, provider: KitchenProvider()) { entry in
            TodayRecipeView(entry: entry)
        }
        .configurationDisplayName("Ce gătim azi")
        .description("Ce e azi în plan și ce urmează mâine, sau o idee când nu e nimic.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct TodayRecipeView: View {
    let entry: KitchenEntry
    @Environment(\.widgetFamily) private var family

    private var s: WidgetSnapshot { entry.snapshot }
    private var today: WidgetSnapshot.RecipeItem? { WidgetRules.today(s, now: entry.date).first }
    private var idea: WidgetSnapshot.RecipeItem? { WidgetRules.idea(s, round: entry.ideaRound) }

    private var link: URL? {
        WLinks.recipe(planned: today?.id, idea: idea?.id,
                      showsIdeas: family == .systemSmall || family == .systemMedium)
    }

    var body: some View {
        content
            .widgetURL(link)
            .containerBackground(for: .widget) {
                if family == .systemSmall || family == .systemMedium { WPaper(palette: .kitchen) } else { AccessoryWidgetBackground() }
            }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryRectangular: TodayRectangular(recipe: today, signedIn: s.signedIn)
        case .accessoryInline: Text(today.map { "Azi: \($0.title)" } ?? (s.signedIn ? "Azi: nimic în plan" : "Intră în cont"))
        default:
            if !s.signedIn {
                WOpenApp(palette: .kitchen, text: "Intră în cont pentru a vedea planul.")
            } else if let today {
                if family == .systemMedium {
                    TodayMedium(recipe: today, tomorrow: WidgetRules.tomorrow(s, now: entry.date).first?.title)
                } else {
                    WSmallCard(palette: .kitchen, image: today.image, kicker: WidgetRules.todayKicker(today),
                               title: today.title) { EmptyView() }
                }
            } else if let idea {
                if family == .systemMedium {
                    IdeaMedium(idea: idea)
                } else {
                    WSmallCard(palette: .kitchen, image: idea.image, kicker: "O idee pentru azi",
                               title: idea.title) { EmptyView() }
                }
            } else {
                WOpenApp(palette: .kitchen, text: "Azi e liber. Deschide săptămâna.")
            }
        }
    }
}

/// Keep tomorrow and the recipe metadata secondary to today's title.
private struct TodayMedium: View {
    let recipe: WidgetSnapshot.RecipeItem
    let tomorrow: String?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        WMediumCard(palette: .kitchen, image: recipe.image) {
            WKicker(text: "Azi în plan")
            WTitle(title: recipe.title, palette: .kitchen)
            if !recipe.meta.isEmpty {
                Text(recipe.meta).font(.ktFootnote).foregroundStyle(Theme.muted).lineLimit(1)
            }
            if size < .xxLarge, let tomorrow {
                Spacer(minLength: 0)
                Text("Mâine · \(tomorrow)").font(.ktCaption).foregroundStyle(Theme.muted).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The actions use the full width even when a thumbnail is available.
private struct IdeaMedium: View {
    let idea: WidgetSnapshot.RecipeItem
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if size < .xxLarge {
                    WPhoto(name: idea.image)
                        .frame(width: 60, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    WKicker(text: "O idee pentru azi")
                    WTitle(title: idea.title, palette: .kitchen)
                    let why = WidgetRules.ideaLine(idea)
                    if !why.isEmpty, size <= .large {
                        Text(why).font(.ktCaption).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button(intent: PlanTodayIntent(recipeId: idea.id)) {
                    Text("Pune azi în plan")
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .modifier(WPrimaryAction(palette: .kitchen))
                }
                .accessibilityLabel("Pune azi în plan \(idea.title)")
                Spacer(minLength: 0)
                Button(intent: NextIdeaIntent()) {
                    Text("Altă idee")
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .buttonStyle(.plain)
        }
        .padding(12)
    }
}

/// Lock Screen: "Azi gătim / Ciorbă de perișoare / 1 h 30".
private struct TodayRectangular: View {
    let recipe: WidgetSnapshot.RecipeItem?
    let signedIn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Azi gătim").font(.headline)
            Text(recipe?.title ?? (signedIn ? "Nimic în plan" : "Intră în cont")).lineLimit(1)
            if let minutes = recipe?.minutes { Text(minutes).foregroundStyle(.secondary) }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .widgetAccentable()
    }
}

/// "7 de luat": what is left on the shopping list, round on the Lock Screen.
struct ShoppingLeftWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.list, provider: KitchenProvider()) { entry in
            Group {
                if entry.snapshot.signedIn {
                    VStack(spacing: 0) {
                        Text("\(entry.snapshot.shoppingLeft)")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text("de luat").font(.caption2.weight(.semibold))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Cumpărături, \(entry.snapshot.shoppingLeft) de luat")
                } else {
                    Image(systemName: "cart").accessibilityLabel("Intră în cont pentru cumpărături")
                }
            }
            .widgetAccentable()
            .widgetURL(WLinks.list)
            .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        }
        .configurationDisplayName("Lista de cumpărături")
        .description("Câte lucruri mai ai de luat.")
        .supportedFamilies([.accessoryCircular])
    }
}
