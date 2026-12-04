import Foundation

/// Historique annuler / rétablir par instantanés d'état (types valeur).
///
/// Les états manipulés (une `Room`) sont des structures légères : un instantané complet
/// est plus fiable qu'un journal de commandes inverses, et la mémoire reste bornée par `limit`.
public struct UndoHistory<State: Equatable>: Sendable where State: Sendable {
    public private(set) var undoStack: [State] = []
    public private(set) var redoStack: [State] = []
    public let limit: Int

    public init(limit: Int = 100) {
        self.limit = Swift.max(1, limit)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Enregistre l'état **avant** une modification. Ignore les doublons consécutifs.
    public mutating func record(_ before: State) {
        if undoStack.last == before { return }
        undoStack.append(before)
        if undoStack.count > limit { undoStack.removeFirst(undoStack.count - limit) }
        redoStack.removeAll()
    }

    /// Annule : renvoie l'état à restaurer et mémorise `current` pour rétablir.
    public mutating func undo(current: State) -> State? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        return previous
    }

    public mutating func redo(current: State) -> State? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        return next
    }

    public mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}
