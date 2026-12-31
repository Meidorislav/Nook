import AppIntents
import Foundation

/// A configured Focus can request dimming. Nook never needs to know its name.
struct NookFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Dim Nook lights"
    static let changed = Notification.Name("NookFocusFilter.changed")

    @Parameter(title: "Dim decorative lights", default: false)
    var dim: Bool

    var displayRepresentation: DisplayRepresentation {
        dim ? DisplayRepresentation(title: "Dim decorative lights")
            : DisplayRepresentation(title: "Keep normal lighting")
    }

    static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [Self] {
        let suggestion = Self()
        suggestion.dim = true
        return [suggestion]
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: Self.changed, object: dim)
        return .result()
    }

    static func dimming() async -> Bool? {
        do { return try await Self.current.dim }
        catch SetFocusFilterIntentError.notFound { return false }
        catch { return nil }
    }
}
