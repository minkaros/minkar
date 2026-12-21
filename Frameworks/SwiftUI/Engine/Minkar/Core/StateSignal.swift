// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Tells the view graph that a @State value changed. SwiftCrossUI's
// observation stack (Publisher, ObservableObject, Published) is not built
// (SU2 step 2); this is the one signal the engine's own state needs.

import Foundation

/// A property whose changes update the views that hold it.
protocol StateChangeSource: DynamicProperty {
    var didChange: StateSignal { get }
}

/// A list of observers called each time a state value is set.
final class StateSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var nextID = 0
    private var observers: [Int: () -> Void] = [:]

    init() {}

    /// Calls every observer.
    func send() {
        lock.lock()
        let current = Array(observers.values)
        lock.unlock()
        for observer in current {
            observer()
        }
    }

    /// Calls `closure` on each change until the result is cancelled.
    func observe(with closure: @escaping () -> Void) -> Cancellable {
        lock.lock()
        let id = nextID
        nextID += 1
        observers[id] = closure
        lock.unlock()
        return Cancellable { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.observers[id] = nil
            self.lock.unlock()
        }
    }

    /// Runs `action` on the backend's main thread after a change. Changes
    /// that arrive before the pending update runs are merged into it, so
    /// the update always sees the latest values.
    func observeAsUIUpdater<Backend: BaseAppBackend>(
        backend: Backend,
        action: @escaping @MainActor @Sendable () -> Void
    ) -> Cancellable {
        let pending = PendingFlag()
        return observe {
            guard pending.claim() else { return }
            backend.runInMainThread {
                pending.clear()
                action()
            }
        }
    }
}

/// Whether an update is already queued.
private final class PendingFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var queued = false

    /// Marks an update as queued; false if one already was.
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if queued { return false }
        queued = true
        return true
    }

    func clear() {
        lock.lock()
        queued = false
        lock.unlock()
    }
}
