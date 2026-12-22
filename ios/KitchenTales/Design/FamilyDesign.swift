import SwiftUI
import UIKit

enum FamilyPalette: Hashable {
    case kitchen, stories

    var accent: Color { self == .kitchen ? Theme.accent : Color(light: 0x215B60, dark: 0xFFDA8B) }
    var ink: Color { self == .kitchen ? Theme.text : Color(light: 0x18363A, dark: 0xF9F4E9) }
    var muted: Color { self == .kitchen ? Theme.muted : Color(light: 0x446165, dark: 0xBED3D4) }
    var paper: Color { self == .kitchen ? Theme.background : Color(light: 0xFAF3E6, dark: 0x11262D) }
    var surface: Color { self == .kitchen ? Theme.surface : Color(light: 0xFFFCF6, dark: 0x1C373D) }
    var onAccent: Color { self == .kitchen ? Theme.onAccent : Color(light: 0xFFFFFF, dark: 0x11262D) }
    var secondarySurface: Color { self == .kitchen ? Theme.surface2 : Color(light: 0xDFEAE5, dark: 0x254148) }
    var photoInk: Color { Color(hex: self == .kitchen ? 0x402619 : 0x113B40) }
}

enum FamilyLayout {
    static let gutter: CGFloat = 20
    static let gap: CGFloat = 12
    static let section: CGFloat = 24
    static let overlap: CGFloat = 28
    static let target: CGFloat = 44

    static func columns(_ size: DynamicTypeSize) -> [GridItem] {
        if size.isAccessibilitySize { return [GridItem(.flexible(), alignment: .top)] }
        return [GridItem(.adaptive(minimum: 136), spacing: gap, alignment: .top)]
    }

    static func row(_ size: DynamicTypeSize) -> AnyLayout {
        size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: gap))
                                 : AnyLayout(HStackLayout(spacing: gap))
    }
}

/// The two halves of the C3 drawing are independent tiles. Decode each once.
struct FamilyPaper: View {
    let palette: FamilyPalette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let tiles: [FamilyPalette: UIImage] = {
        guard let source = UIImage(named: "FamilyPatterns")?.cgImage else { return [:] }
        let width = source.width / 2
        var result: [FamilyPalette: UIImage] = [:]
        for palette in [FamilyPalette.kitchen, .stories] {
            let rect = CGRect(x: palette == .stories ? width : 0, y: 0, width: width, height: source.height)
            if let crop = source.cropping(to: rect) {
                result[palette] = UIImage(cgImage: crop, scale: CGFloat(width) / 390, orientation: .up)
            }
        }
        return result
    }()

    var body: some View {
        let dark = scheme == .dark
        palette.paper.overlay {
            if contrast == .standard && !reduceTransparency {
                Image(uiImage: PaperGrain.tile(dark: dark)).resizable(resizingMode: .tile)
                if let tile = Self.tiles[palette] {
                    let pattern = Image(uiImage: tile).resizable(resizingMode: .tile)
                    Group {
                        if dark { pattern.colorInvert().blendMode(.screen) }
                        else { pattern.blendMode(.multiply) }
                    }
                    .opacity(dark ? 0.11 : (palette == .kitchen ? 0.12 : 0.085))
                }
            }
        }
        .compositingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func familyCircle(_ palette: FamilyPalette = .kitchen, size: CGFloat = FamilyLayout.target) -> some View {
        self.font(.system(size: 18, weight: .semibold))
            .foregroundStyle(palette.photoInk)
            .frame(width: size, height: size)
            .background(Color(hex: 0xFFF9EE), in: Circle())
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
        .frame(maxWidth: .infinity, minHeight: palette == .stories ? 330 : 300)
        .background {
            palette.photoInk.overlay { art() }
                .overlay {
                    if opaque || contrast == .increased || size.isAccessibilitySize {
                        palette.photoInk
                    } else {
                        LinearGradient(colors: [.black.opacity(0.76), .black.opacity(0.58), .black.opacity(0.55),
                                                .black.opacity(0.62), .black.opacity(0.9)],
                                       startPoint: .top, endPoint: .bottom)
                        LinearGradient(colors: [.black.opacity(0.46), .clear], startPoint: .leading, endPoint: .trailing)
                    }
                }
                .clipped().ignoresSafeArea(edges: .top).accessibilityHidden(true)
        }
    }
}

struct FamilyShortcut: View {
    var palette: FamilyPalette = .kitchen
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: FamilyLayout.gap) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(palette.accent)
                .frame(width: 44, height: 44)
                .background(palette.accent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(palette.ink)
                Text(subtitle).font(.subheadline).foregroundStyle(palette.muted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(palette.muted)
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
