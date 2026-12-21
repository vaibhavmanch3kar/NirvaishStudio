import Foundation

/// Undo and redo as snapshots of the timeline. The timeline is a small value
/// type (it holds ranges, never media), so whole snapshots are cheap.
struct EditHistory: Equatable {
    private(set) var undoStack: [Timeline] = []
    private(set) var redoStack: [Timeline] = []
    var limit = 100

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Call with the timeline as it was *before* an edit was applied.
    mutating func record(_ previous: Timeline) {
        undoStack.append(previous)
        if undoStack.count > limit {
            undoStack.removeFirst(undoStack.count - limit)
        }
        redoStack.removeAll()
    }

    /// Returns the timeline to restore, or nil if there is nothing to undo.
    mutating func undo(current: Timeline) -> Timeline? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        return previous
    }

    mutating func redo(current: Timeline) -> Timeline? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        return next
    }
}
