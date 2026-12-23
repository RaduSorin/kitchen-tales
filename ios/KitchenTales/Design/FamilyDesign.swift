import SwiftUI
import UIKit

enum FamilyLayout {
    static let gutter: CGFloat = 20
    static let gap: CGFloat = 12
    static let section: CGFloat = 24
    static let overlap: CGFloat = 28
    static let target: CGFloat = 44

    private static func minimumTileWidth(_ size: DynamicTypeSize) -> CGFloat {
        size >= .xxLarge ? 164 : 136
    }

    /// Use the same column boundaries for horizontal collections and the main grid.
    static func tileWidth(in available: CGFloat, size: DynamicTypeSize) -> CGFloat {
        guard available > 0 else { return 0 }
        if size.isAccessibilitySize { return available }
        let count = max(1, floor((available + gap) / (minimumTileWidth(size) + gap)))
        return (available + gap) / count - gap
    }

    static func columns(_ size: DynamicTypeSize) -> [GridItem] {
        if size.isAccessibilitySize { return [GridItem(.flexible(), alignment: .top)] }
        return [GridItem(.adaptive(minimum: minimumTileWidth(size)), spacing: gap, alignment: .top)]
    }

    /// Side by side, or one under the other at the accessibility text sizes.
    @MainActor static func row<Content: View>(_ size: DynamicTypeSize, @ViewBuilder content: () -> Content) -> some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: gap))
                                              : AnyLayout(HStackLayout(spacing: gap))
        return layout { content() }
    }
}

extension View {
    func familyCircle(_ palette: FamilyPalette = .kitchen, size: CGFloat = FamilyLayout.target) -> some View {
        self.font(.system(size: 18, weight: .semibold))
            .foregroundStyle(palette.photoInk)
            .frame(width: size, height: size)
            .background(FamilyPalette.coverIvory, in: Circle())
            .contentShape(Circle())
    }

    func familyPanel(_ palette: FamilyPalette) -> some View {
        self.padding(.horizontal, FamilyLayout.gutter)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                FamilyPaper(palette: palette)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: FamilyLayout.overlap,
                                                      topTrailingRadius: FamilyLayout.overlap))
            }
            .padding(.top, -FamilyLayout.overlap)
    }
}

extension EnvironmentValues {
    /// Height of the status bar area above a scroll view marked with `leadReachesTop`.
    @Entry var leadTopInset: CGFloat = 0
}

extension View {
    /// Inside a scroll view `ignoresSafeArea` does nothing for a picture at the top, so the scroll
    /// view hands down how far its lead (`leadBackdrop`) has to reach to touch the screen's edge.
    func leadReachesTop() -> some View { modifier(LeadTopInset()) }

    /// Draws a lead's background up behind the status bar; the content in front does not move.
    func leadBackdrop() -> some View { modifier(LeadBackdrop()) }
}

private struct LeadTopInset: ViewModifier {
    @State private var inset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.leadTopInset, inset)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { inset = $0 }
    }
}

private struct LeadBackdrop: ViewModifier {
    @Environment(\.leadTopInset) private var inset

    func body(content: Content) -> some View { content.padding(.top, -inset) }
}

/// Let foreground content determine the height, including at the largest text sizes.
struct FamilyLead<Art: View, Tools: View, Detail: View>: View {
    let palette: FamilyPalette
    let title: String
    var date: String? = nil
    @ViewBuilder var art: () -> Art
    @ViewBuilder var tools: () -> Tools
    @ViewBuilder var detail: () -> Detail
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FamilyLayout.row(size) {
                VStack(alignment: .leading, spacing: 4) {
                    if let date { Text(date).font(.subheadline.bold()) }
                    Text(title).font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) { tools() }.buttonStyle(PressableStyle())
            }
            .padding(.vertical, 12)
            Spacer(minLength: palette == .stories ? 96 : 56)
            detail()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, FamilyLayout.gutter)
        .padding(.bottom, FamilyLayout.overlap + 20)
        .frame(maxWidth: .infinity, minHeight: palette == .stories ? 330 : 350)
        .background {
            palette.photoInk.overlay { art() }
                .overlay {
                    if opaque || contrast == .increased || size.isAccessibilitySize {
                        palette.photoInk
                    } else {
                        if palette == .stories { storyShade } else { photoShade }
                    }
                }
                .clipped().leadBackdrop().accessibilityHidden(true)
        }
    }
}

private extension FamilyLead {
    @ViewBuilder var storyShade: some View {
        LinearGradient(colors: [.black.opacity(0.76), .black.opacity(0.58), .black.opacity(0.55),
                                .black.opacity(0.62), .black.opacity(0.9)],
                       startPoint: .top, endPoint: .bottom)
        LinearGradient(colors: [.black.opacity(0.46), .clear], startPoint: .leading, endPoint: .trailing)
    }

    /// Dark only behind the greeting and the dish name, so the food stays visible in between.
    var photoShade: some View {
        LinearGradient(stops: [.init(color: .black.opacity(0.66), location: 0),
                               .init(color: .black.opacity(0.52), location: 0.28),
                               .init(color: .black.opacity(0.12), location: 0.44),
                               .init(color: .black.opacity(0.58), location: 0.66),
                               .init(color: .black.opacity(0.86), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// Keep section headings aligned with the artwork, even when the action wraps below.
struct FamilyHeading<Action: View>: View {
    let title: String
    var palette: FamilyPalette = .kitchen
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: FamilyLayout.gap))
        layout {
            Text(title).font(.ktTitle2).foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            action()
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.accent)
                .tint(palette.accent)
        }
    }
}

struct FamilyShortcut: View {
    var palette: FamilyPalette = .kitchen
    let icon: String
    let title: String
    let subtitle: String
    var showsChevron = true
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(spacing: FamilyLayout.gap) {
            if !size.isAccessibilitySize {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .frame(width: FamilyLayout.target, height: FamilyLayout.target)
                    .background(palette.accent.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(palette.ink)
                Text(subtitle).font(.subheadline).foregroundStyle(palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct FamilyFilter: View {
    var palette: FamilyPalette = .kitchen
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark") }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? palette.onAccent : palette.ink)
            .padding(.horizontal, palette == .stories ? 10 : 14)
            .frame(minHeight: FamilyLayout.target)
            .background(selected ? palette.accent : palette.secondarySurface, in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct FamilyCheck: View {
    let checked: Bool
    let label: String
    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(checked ? Theme.accent : Theme.muted)
                .frame(width: FamilyLayout.target, height: FamilyLayout.target)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(checked ? .isSelected : [])
        .accessibilityHint(hint)
    }
}

/// Keep cached rows usable. A failed refresh without rows is not an empty library.
struct FamilyLoadNotice: View {
    let state: LibraryPhase.Display
    let subject: String
    var palette: FamilyPalette = .kitchen
    let retry: @MainActor () async -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        switch state {
        case .ready:
            EmptyView()
        case .loading:
            ProgressView("Se încarcă \(subject)…")
                .foregroundStyle(palette.muted)
                .tint(palette.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, FamilyLayout.section)
        case .cached, .unavailable:
            FamilyLayout.row(size) {
                VStack(alignment: .leading, spacing: 5) {
                    Label("Nu am putut actualiza \(subject).", systemImage: "icloud.slash")
                        .font(.headline).foregroundStyle(palette.ink)
                    Text(state == .cached ? "Vezi ce este salvat pe telefon." : "Verifică legătura la internet și încearcă din nou.")
                        .font(.subheadline).foregroundStyle(palette.muted)
                }
                .accessibilityElement(children: .combine)
                .frame(maxWidth: .infinity, alignment: .leading)
                Button { Task { await retry() } } label: {
                    Text("Reîncearcă").font(.headline)
                        .foregroundStyle(palette.accent)
                        .frame(minHeight: FamilyLayout.target)
                        .contentShape(Rectangle())
                }
                .accessibilityHint("Actualizează \(subject)")
                .buttonStyle(PressableStyle())
            }
            .padding(14)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(palette.accent.opacity(0.2)))
        }
    }
}

/// Sections can wrap or stack instead of truncating the Romanian labels.
struct FamilySections<Item: Hashable>: View {
    var palette: FamilyPalette = .kitchen
    let items: [Item]
    let selection: Item
    let label: (Item) -> String
    let select: (Item) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        layout {
            ForEach(items, id: \.self) { item in
                let selected = selection == item
                Button {
                    if !selected { Haptics.select(); select(item) }
                } label: {
                    Text(label(item))
                        .font((items.count > 3 ? Font.footnote : Font.subheadline).weight(selected ? .bold : .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? palette.surface : .clear, in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(palette.secondarySurface, in: RoundedRectangle(cornerRadius: 13))
    }
}

extension View {
    func storyPaper() -> some View {
        self.background { FamilyPaper(palette: .stories).ignoresSafeArea() }
            .tint(FamilyPalette.stories.accent)
    }
}

struct StoryActionStyle: ButtonStyle {
    var primary = true
    @Environment(\.isEnabled) private var isEnabled
    private var colors: FamilyPalette { .stories }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(primary ? colors.onAccent : colors.accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(primary ? colors.accent : colors.secondarySurface, in: RoundedRectangle(cornerRadius: 18))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
    }
}
