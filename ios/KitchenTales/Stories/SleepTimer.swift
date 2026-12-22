import Foundation

/// The player's sleep timer. "Niciodată" is the default: stories go on until there is nothing left
/// to play. A timer works once and is then off again.
enum SleepTimer: Hashable, Sendable {
    case never
    /// Stop after this many stories, counting the one playing (1: at its end).
    case stories(Int)
    /// Stop after this many minutes of listening (paused time does not count).
    case minutes(Int)

    static let minuteChoices = [15, 30, 45, 60]
    static let storyChoices = [1, 2, 3, 5]

    /// The line in the menu.
    var title: String {
        switch self {
        case .never: "Niciodată"
        case .stories(1): "La sfârșitul poveștii"
        case .stories(let n): "După \(n) povești"
        case .minutes(let n): "După \(n) min"
        }
    }

    /// Seconds of listening at the start of a minutes timer, else 0.
    var seconds: Double {
        if case .minutes(let n) = self { return Double(n * 60) }
        return 0
    }

    /// The word under the moon in the player: "Oprire", "12 min", "2 povești".
    static func caption(_ timer: SleepTimer, left: Double) -> String {
        switch timer {
        case .never: "Oprire"
        case .stories(1): "1 poveste"
        case .stories(let n): "\(n) povești"
        case .minutes: "\(minutesLeft(left)) min"
        }
    }

    /// When it stops, in words ("Urmează"), nil when it does not stop with this story.
    static func note(_ timer: SleepTimer, storiesLeft: Int?, left: Double) -> String? {
        if storiesLeft == 0 { return "Se oprește după povestea asta." }
        if case .minutes = timer { return "Se oprește peste \(minutesLeft(left)) min." }
        return nil
    }

    static func minutesLeft(_ seconds: Double) -> Int { max(1, Int((seconds / 60).rounded(.up))) }

    /// Listening again after the timer stopped the player: it should stop again, not go on all night.
    var again: SleepTimer {
        if case .stories = self { return .stories(1) }
        return self
    }
}
