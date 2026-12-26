import SwiftUI

/// The picture at the top of the editor, edge to edge like on the recipe page.
enum EditorPicture {
    static func height(photo: Bool) -> CGFloat { photo ? 300 : 200 }
}

/// While a recipe is being read or written: already laid out like the editor that follows, so the
/// text only fills in under the picture.
struct RecipeReadingView: View {
    let draft: RecipeDraft

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: EditorPicture.height(photo: true))
                    .clipped()
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 16) {
                    Text(Self.title(draft.mode))
                        .font(.ktTitle).foregroundStyle(Theme.text)
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing: 8) {
                        ProgressView().tint(Theme.accent)
                        Text(draft.importing).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                    }
                    if let host { Label(host, systemImage: "link").font(.ktCallout).foregroundStyle(Theme.muted) }
                    ReadingLines()
                    Text("Vei putea verifica ingredientele și pașii înainte de salvare.")
                        .font(.ktCallout).foregroundStyle(Theme.muted)
                    Button("Oprește") { draft.cancelImport() }.buttonStyle(.ktSecondaryWide)
                }
                .familyPanel(.kitchen)
            }
        }
        .ignoresSafeArea(edges: .top)
        .paperGround()
    }

    static func title(_ mode: RecipeDraft.Mode) -> String {
        mode == .ai ? "Pregătim sugestia" : "Se citește rețeta"
    }

    private var host: String? {
        guard draft.mode == .paste, let link = EditorText.asLink(draft.paste) else { return nil }
        return URL(string: link)?.host
    }

    /// The first page being read, out of focus; the drawn card when there is no photo.
    @ViewBuilder private var picture: some View {
        if draft.mode == .photo, let page = draft.pages.first {
            Color.clear.overlay {
                Image(uiImage: page).resizable().scaledToFill().scaleEffect(1.25).blur(radius: 24)
            }
        } else {
            RecipeLabel(category: "")
        }
    }
}

/// The lines the recipe will fill, breathing while it is read.
private struct ReadingLines: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false
    private static let widths: [CGFloat] = [0.82, 0.64, 1, 0.74]

    var body: some View {
        let breath: Animation? = reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever()
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Self.widths, id: \.self) { width in
                Capsule().fill(Theme.surface2)
                    .frame(height: 16)
                    .scaleEffect(x: width, anchor: .leading)
            }
        }
        .opacity(dim ? 0.5 : 1)
        .animation(breath, value: dim)
        .onAppear { if !reduceMotion { dim = true } }
        .accessibilityHidden(true)
    }
}
