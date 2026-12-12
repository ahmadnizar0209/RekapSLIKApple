// Screen state machine Start -> Processing -> Review (-> Result card over Review), plus one presented
// pop-up at a time. A pop-up raised while another is showing waits in line.
import Foundation
import Observation
import SLIKEngine

enum Screen: Equatable {
    case start
    case processing
    case review
}

/// Pop-ups (Dialogs.swift draws them).
enum Dialog: Equatable, Identifiable {
    case typeMismatch(detected: DebtorType)
    case multiIdentity(count: Int)
    case flagsConfirm(count: Int)
    case discard(name: String, intent: DiscardIntent)
    case saveFailed(SaveFailure)
    /// macOS free version: 0 of 7 exports left (WeeklyLimitPanel).
    case weeklyLimit
    case thanks
    case purchaseFailed
    case restoreResult(found: Bool)

    var id: String {
        switch self {
        case .typeMismatch: "typeMismatch"
        case .multiIdentity: "multiIdentity"
        case .flagsConfirm: "flagsConfirm"
        case .discard: "discard"
        case .saveFailed: "saveFailed"
        case .weeklyLimit: "weeklyLimit"
        case .thanks: "thanks"
        case .purchaseFailed: "purchaseFailed"
        case .restoreResult: "restoreResult"
        }
    }
}

@MainActor
@Observable
final class AppRouter {
    var screen: Screen = .start
    /// The pop-up on screen (nil = none).
    private(set) var dialog: Dialog?
    @ObservationIgnored private var queue: [Dialog] = []

    func present(_ d: Dialog) {
        if dialog == nil { dialog = d } else if dialog != d && !queue.contains(d) { queue.append(d) }
    }

    /// Closes the current pop-up and shows the next waiting one.
    func dismissDialog() {
        dialog = queue.isEmpty ? nil : queue.removeFirst()
    }

    /// Drops every pop-up (new document, cancel).
    func clearDialogs() { queue = []; dialog = nil }
}
