import SwiftUI
import UIKit

enum FamilyLayout {
    static let gutter: CGFloat = 16
    static let gap: CGFloat = 16
    static let section: CGFloat = 24
    static let overlap: CGFloat = 24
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
            .frame(maxWidth: .infinity, alignment: .topLeading)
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

/// Over a photo that reaches the top edge: dark enough under the clock that iOS writes it in white,
/// gone by the middle of the picture.
struct LeadShade: View {
    private static let stops: [Gradient.Stop] = [
        .init(color: .black.opacity(0.78), location: 0), .init(color: .black.opacity(0.55), location: 0.18),
        .init(color: .clear, location: 0.6),
    ]

    var body: some View {
        LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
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

/// "3 persoane · 9 titluri" on one line, or on two that break between the parts, without a dot left
/// hanging at the end of the first.
struct DetailLine: View {
    let text: String

    var body: some View {
        let lines = Self.breaks(text)
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1)
            ForEach(lines, id: \.self) { Text($0) }
            Text(text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    /// Every way to put the parts on two lines, the fullest first line first.
    static func breaks(_ text: String) -> [String] {
        let parts = text.components(separatedBy: " · ")
        guard parts.count > 1 else { return [] }
        return (1..<parts.count).reversed().map { cut in
            parts[..<cut].joined(separator: " · ") + "\n" + parts[cut...].joined(separator: " · ")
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
                DetailLine(text: subtitle).font(.subheadline).foregroundStyle(palette.muted)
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
            .padding(.horizontal, palette == .stories ? 8 : 16)
            .frame(minHeight: FamilyLayout.target)
            .background(selected ? palette.accent : palette.secondarySurface, in: Capsule())
            .animation(.snappy(duration: 0.22), value: selected)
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
                VStack(alignment: .leading, spacing: 4) {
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
            .padding(16)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(palette.accent.opacity(0.2)))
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var thumb

    var body: some View {
        let slide: Animation? = reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.85)
        let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(items, id: \.self) { item in
                let selected = selection == item
                Button {
                    if !selected { Haptics.select(); select(item) }
                } label: {
                    Text(label(item))
                        .font((items.count > 3 ? Font.footnote : Font.subheadline).weight(selected ? .bold : .regular))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(palette.ink)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: Theme.Radius.small)
                                    .fill(palette.surface)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .animation(slide, value: selection)
        .padding(4)
        .background(palette.secondarySurface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
    }
}

/// Behind a button that floats at the bottom: the page fades out instead of stopping at a bar.
struct FamilyFade: View {
    var palette: FamilyPalette = .kitchen

    var body: some View {
        // The same short fade under a single button and under a taller foot, whose words need solid paper.
        VStack(spacing: 0) {
            LinearGradient(colors: [palette.paper.opacity(0), palette.paper], startPoint: .top, endPoint: .bottom)
                .frame(height: 24)
            palette.paper
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
    }
}

extension View {
    /// The ground of every screen: the paper with the drawn kitchen or story pattern.
    func paperGround(_ palette: FamilyPalette = .kitchen) -> some View {
        self.background { FamilyPaper(palette: palette).ignoresSafeArea() }
    }

    func storyPaper() -> some View {
        self.paperGround(.stories)
            .tint(FamilyPalette.stories.accent)
    }
}

struct StoryActionStyle: ButtonStyle {
    var primary = true
    func makeBody(configuration: Configuration) -> some View {
        ActionButtonLabel(configuration: configuration, primary: primary, palette: .stories)
    }
}
