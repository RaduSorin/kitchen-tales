import SwiftUI
import UIKit
import Vision

// A recipe taken from Instagram, TikTok, YouTube or Facebook has a frame of the video as its photo:
// often blurred and with words or buttons over it. Such a photo is shown smaller, and only the part
// without words.

extension Recipe {
    private nonisolated static let videoHosts = ["instagram.com", "tiktok.com", "youtube.com", "youtu.be", "facebook.com", "fb.watch"]

    /// Whether the photo is a frame of the video the recipe came from.
    var photoFromVideo: Bool { hasPhoto && Self.isVideo(sourceUrl) }

    nonisolated static func isVideo(_ source: String?) -> Bool {
        guard let source, let host = URL(string: source)?.host()?.lowercased() else { return false }
        return videoHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

enum VideoPhoto {
    /// The least of the picture's height that is worth keeping on its own.
    static let least: CGFloat = 0.45

    /// The tallest band without words, as fractions of the height from the top; nil when the
    /// picture should stay whole (no words, or too little left without them).
    static func band(words: [ClosedRange<CGFloat>]) -> ClosedRange<CGFloat>? {
        guard !words.isEmpty else { return nil }
        var best: ClosedRange<CGFloat>?
        var free: CGFloat = 0
        func offer(_ end: CGFloat) {
            guard end > free, end - free > (best.map { $0.upperBound - $0.lowerBound } ?? 0) else { return }
            best = free...end
        }
        for word in words.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            offer(word.lowerBound)
            free = max(free, word.upperBound)
        }
        offer(1)
        guard let best, best.upperBound - best.lowerBound >= least else { return nil }
        return best
    }

    /// The picture without its words. Off the main thread: finding the words takes a moment.
    static func trimmed(_ image: UIImage) async -> UIImage {
        await Task.detached(priority: .userInitiated) { trim(image) }.value
    }

    private static func trim(_ image: UIImage) -> UIImage {
        guard let picture = image.cgImage, let clear = band(words: words(in: picture)) else { return image }
        let height = CGFloat(picture.height)
        let area = CGRect(x: 0, y: (clear.lowerBound * height).rounded(), width: CGFloat(picture.width),
                          height: ((clear.upperBound - clear.lowerBound) * height).rounded(.down))
        guard let part = picture.cropping(to: area) else { return image }
        return UIImage(cgImage: part, scale: image.scale, orientation: image.imageOrientation)
    }

    /// Where the words are, from the top, with a little room around them.
    private static func words(in picture: CGImage) -> [ClosedRange<CGFloat>] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: picture).perform([request])
        return (request.results ?? []).compactMap { found in
            // One or two letters are usually the food's texture, not a caption.
            guard let text = found.topCandidates(1).first, text.string.count > 2 else { return nil }
            let box = found.boundingBox
            let top = max(0, 1 - box.maxY - 0.015)
            return top...max(top, min(1, 1 - box.minY + 0.015))
        }
    }
}
