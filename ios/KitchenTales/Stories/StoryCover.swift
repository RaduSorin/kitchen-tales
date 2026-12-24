import SwiftUI

/// A story's cover: its picture when it has one, else the drawn scene (sky, glow, hills, emoji)
/// the web app draws, so a story looks the same in both apps.
struct StoryCover: View {
    let story: Story
    var cornerRadius: CGFloat = 12
    var showsEmoji = true
    /// Told which picture the cover shows, nil for a drawn one (the player's glow).
    var onPicture: (@MainActor (UIImage?) -> Void)?
    @Environment(StoryStore.self) private var store
    @State private var image: UIImage?

    init(story: Story, cornerRadius: CGFloat = 12, showsEmoji: Bool = true, onPicture: (@MainActor (UIImage?) -> Void)? = nil) {
        self.story = story
        self.cornerRadius = cornerRadius
        self.showsEmoji = showsEmoji
        self.onPicture = onPicture
        // A cover seen before in this run shows at once, without the drawn one flashing first.
        _image = State(initialValue: story.coverKey.flatMap { CoverImages.shared.image($0) })
    }

    var body: some View {
        ZStack {
            DrawnCover(scene: CoverScene.of(story), emoji: showsEmoji ? story.emoji : nil)
            if let image {
                Color(hex: 0xF4EFE6)
                // Fills the space it is given without asking for more: a square cover in a wide
                // hero must not push the hero's text off screen.
                Color.clear
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipped()
                    .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: story.coverKey) { await load() }
        .onChange(of: image, initial: true) { onPicture?(image) }
        .accessibilityHidden(true)
    }

    private func load() async {
        guard let key = story.coverKey else { image = nil; return }
        if let hit = CoverImages.shared.image(key) { image = hit; return }
        if let demo = DemoPhotos.cover(key) { image = demo; return }
        if let saved = await CoverImages.shared.saved(key) { image = saved; return }
        // One more try a moment later: with a shelf of covers asking at once, a link can fail,
        // and the story would keep its drawn cover here while the player shows the picture.
        for attempt in 0..<2 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(1.5)) }
            guard !Task.isCancelled else { return }
            if let links = store.links, let url = await links.url(for: key, ref: story.fileRef),
               let loaded = try? await URLSession.shared.data(from: url), let picture = UIImage(data: loaded.0) {
                CoverImages.shared.keep(picture, key, data: loaded.0)
                withAnimation(.easeOut(duration: 0.2)) { image = picture }
                return
            }
        }
    }
}

/// Covers already downloaded: in memory for this run, and on disk (in Caches) so the next start
/// shows them at once instead of the drawn covers. A new cover gets a new key, so a kept file
/// never goes stale.
@MainActor final class CoverImages {
    static let shared = CoverImages()
    private let cache = NSCache<NSString, UIImage>()
    private nonisolated static let folder: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("story-covers", isDirectory: true)
    }()

    func image(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }

    func keep(_ image: UIImage, _ key: String, data: Data? = nil) {
        cache.setObject(image, forKey: key as NSString)
        guard let data else { return }
        let file = Self.file(key)
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }

    /// The copy kept on disk from an earlier run, read off the main thread.
    func saved(_ key: String) async -> UIImage? {
        let file = Self.file(key)
        let data = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: file) }.value
        guard let data, let picture = UIImage(data: data) else { return nil }
        cache.setObject(picture, forKey: key as NSString)
        return picture
    }

    private nonisolated static func file(_ key: String) -> URL {
        let name = key.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" ? String($0) : "_" }.joined()
        return folder.appendingPathComponent(name)
    }
}

/// The illustrated cover from src/components/StoryCover.tsx, drawn natively.
struct DrawnCover: View {
    let scene: CoverScene
    var emoji: String?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: [Color(hex: scene.top), Color(hex: scene.bottom)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: scene.glow).opacity(0.75), .clear], center: UnitPoint(x: 0.5, y: 0.42),
                               startRadius: 0, endRadius: min(w, h) * 0.45)
                Ellipse().fill(Color(hex: scene.hill).opacity(0.75))
                    .frame(width: w * 1.1, height: h * 0.42)
                    .position(x: w * 0.2, y: h * 0.98)
                Ellipse().fill(Color(hex: scene.hill))
                    .frame(width: w * 1.2, height: h * 0.38)
                    .position(x: w * 0.85, y: h * 1.04)
                if let emoji {
                    Text(emoji)
                        .font(.system(size: min(w, h) * 0.38))
                        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                        .position(x: w / 2, y: h * 0.44)
                }
            }
        }
    }
}

/// A square cover with the title under it, for the shelves on Acasă and in Favorite.
struct CoverTile: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let story: Story
    var width: CGFloat = 132
    /// The folder under the title (Acasă), or the length (inside a folder).
    var showsFolder = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            StoryCover(story: story)
                .frame(width: width, height: width)
                .overlay(alignment: .bottomTrailing) {
                    if let minutes = story.minutesLabel {
                        Text(minutes)
                            .font(.system(.caption2, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(.black.opacity(0.5)))
                            .padding(7)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if PlaybackMemory.isNew(story) {
                        Text("Nou")
                            .font(.system(.caption2, weight: .bold))
                            .foregroundStyle(Theme.Night.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.Night.gold))
                            .padding(7)
                    }
                }
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
            if let p = StoryProgress.of(story) {
                StoryProgressLine(value: p).padding(.top, 7)
            }
            Text(story.title)
                .font(.system(.subheadline, weight: .bold))
                .foregroundStyle(Theme.text)
                // More lines once the text is large, so a title is read and not just its start.
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                .padding(.top, 6)
            if let line = Self.line(story, showsFolder: showsFolder) {
                Text(line).font(.system(.footnote)).foregroundStyle(Theme.Night.muted).lineLimit(1)
            }
        }
        .frame(width: width, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "mai sunt 6 min" once started, else the folder (Acasă) or the length (inside a folder).
    static func line(_ story: Story, showsFolder: Bool) -> String? {
        if let left = StoryProgress.left(story) { return left }
        return showsFolder ? StoryLibrary.folderOf(story) : story.minutesLabel
    }
}
