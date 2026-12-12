// The current RekapDocument, in memory only: the edit ledger (edited cells live in the document's
// facilities), undo, and the export state. Everything is released on discard, a new file or quit.
import Foundation
import Observation
import SLIKEngine

@MainActor
@Observable
final class SessionStore {
    enum State: Equatable { case empty, loaded, exported, cleared }

    private(set) var document: RekapDocument?
    private(set) var state: State = .empty
    /// Edited after the last export (leaving asks again).
    private(set) var editedSinceExport = false
    /// Engine of the open document (keeps the PDF open in the reader for the page viewer).
    @ObservationIgnored private(set) var engine: SLIKEngine?
    private var undoStack: [RekapDocument] = []

    var canUndo: Bool { !undoStack.isEmpty }

    /// True when leaving would lose work ("Hapus rekap ini?").
    var needsDiscardPrompt: Bool {
        guard document != nil else { return false }
        return state != .exported || editedSinceExport
    }

    func load(_ doc: RekapDocument, engine: SLIKEngine) {
        clear()
        document = doc
        self.engine = engine
        state = .loaded
    }

    /// Applies an edit (or merge) and records the previous document for undo.
    func update(_ change: (inout RekapDocument) -> Void) {
        guard var d = document else { return }
        let before = d
        change(&d)
        guard d != before else { return }
        undoStack.append(before)
        if undoStack.count > 50 { undoStack.removeFirst() }
        document = d
        if state == .exported { editedSinceExport = true }
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        document = previous
        if state == .exported { editedSinceExport = true }
    }

    func markExported() {
        guard document != nil else { return }
        state = .exported
        editedSinceExport = false
    }

    /// Releases the document, the PDF bytes held by the reader, and the undo history.
    func clear() {
        let e = engine
        engine = nil
        if let e { Task { await e.close() } }
        document = nil
        undoStack = []
        editedSinceExport = false
        state = state == .empty ? .empty : .cleared
    }
}
