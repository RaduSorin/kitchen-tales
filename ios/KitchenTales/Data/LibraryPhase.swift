/// A refresh may succeed for the main collection but fail for a related list.
/// A successful empty response is authoritative. A missing response is not.
enum LibraryPhase: Equatable {
    case idle, loading, loaded, failed(String)

    enum Display: Equatable {
        case ready, loading, cached, unavailable

        var canDisplay: Bool { self == .ready || self == .cached }
    }

    func display(hasContent: Bool, incomplete: Bool = false) -> Display {
        switch self {
        case .idle, .loading:
            return hasContent ? .ready : .loading
        case .loaded where !incomplete:
            return .ready
        case .loaded, .failed:
            return hasContent ? .cached : .unavailable
        }
    }
}
