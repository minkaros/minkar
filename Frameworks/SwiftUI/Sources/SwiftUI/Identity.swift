// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

@_spi(Reflection) import Swift
import AppKit
import Combine

/// What a host keeps between two of its renders: the storage of the views'
/// states, found again by each view's place in the tree (its identity: the
/// path of child positions and types from the root, or the id a ForEach
/// gives it), and the objects the views observe.
///
/// While a host makes its node tree (ViewNode.make), the context is the
/// current one: each view entering the tree takes the next position under
/// its parent, and the properties of a view that has a body (State,
/// ObservedObject, EnvironmentObject) are set in the view's own value before
/// its body is asked for, as the documentation describes them: a state
/// keeps its value for as long as its view stays in the same place.
internal final class MakeContext {
    /// The context of the host being made, if one is.
    nonisolated(unsafe) static var current: MakeContext?

    /// Storage by slot (a view's identity and the field's place in it).
    private var storage: [Int: AnyObject] = [:]
    private var visited: Set<Int> = []
    /// Objects observed, by identity, and those observed in this render.
    private var observations: [ObjectIdentifier: AnyCancellable] = [:]
    private var observed: Set<ObjectIdentifier> = []

    /// The identities of the views being made, innermost last, each with
    /// the number of children it has made so far.
    private var path: [(key: Int, children: Int)] = [(0, 0)]
    /// The environment of the view being made.
    var environment = EnvironmentValues()

    /// Makes a tree in this context, then forgets what the tree no longer has.
    func make(_ body: () -> ViewNode) -> ViewNode {
        let outer = MakeContext.current
        MakeContext.current = self
        path = [(0, 0)]
        environment = EnvironmentValues()
        visited.removeAll(keepingCapacity: true)
        observed.removeAll(keepingCapacity: true)
        let node = body()
        MakeContext.current = outer
        storage = storage.filter { visited.contains($0.key) }
        observations = observations.filter { observed.contains($0.key) }
        return node
    }

    /// Makes a view in the next place under the current one.
    func enter<R>(_ type: Any.Type, _ body: () -> R) -> R {
        let index = path[path.count - 1].children
        path[path.count - 1].children += 1
        var hasher = Hasher()
        hasher.combine(path[path.count - 1].key)
        hasher.combine(index)
        hasher.combine(ObjectIdentifier(type))
        return within(hasher.finalize(), body)
    }

    /// Makes a view whose identity is an explicit id (ForEach, .id(_:)).
    func enter<R>(id: AnyHashable, _ body: () -> R) -> R {
        var hasher = Hasher()
        hasher.combine(path[path.count - 1].key)
        hasher.combine(id)
        return within(hasher.finalize(), body)
    }

    private func within<R>(_ key: Int, _ body: () -> R) -> R {
        path.append((key, 0))
        defer { path.removeLast() }
        return body()
    }

    /// The place the current view is in, to make more of the tree there
    /// later (a geometry reader's content, made when it gets its size).
    func resume() -> (key: Int, environment: EnvironmentValues) {
        (path[path.count - 1].key, environment)
    }

    func make<R>(at place: (key: Int, environment: EnvironmentValues), _ body: () -> R) -> R {
        let outer = MakeContext.current, outerPath = path, outerEnvironment = environment
        MakeContext.current = self
        path = [(place.key, 0)]
        environment = place.environment
        defer {
            MakeContext.current = outer
            path = outerPath
            environment = outerEnvironment
        }
        return body()
    }

    /// Makes part of the tree in a changed environment.
    func with<R>(_ change: (inout EnvironmentValues) -> Void, _ body: () -> R) -> R {
        let outer = environment
        change(&environment)
        defer { environment = outer }
        return body()
    }

    /// The storage of one of the current view's fields.
    func slot(_ field: Int) -> Int {
        var hasher = Hasher()
        hasher.combine(path[path.count - 1].key)
        hasher.combine(field)
        let slot = hasher.finalize()
        visited.insert(slot)
        return slot
    }

    func object(at slot: Int) -> AnyObject? { storage[slot] }
    func setObject(_ object: AnyObject, at slot: Int) { storage[slot] = object }

    /// Redraws the hosts when the object says it will change.
    func observe<O: ObservableObject>(_ object: O) {
        let id = ObjectIdentifier(object)
        observed.insert(id)
        guard observations[id] == nil else { return }
        observations[id] = object.objectWillChange.sink { _ in ViewNode.invalidateSoon() }
    }

    // MARK: The properties of a view

    /// Sets the properties of a view that has a body in its own value.
    func link<V>(_ view: inout V) {
        let fields = Self.fields(of: V.self)
        guard !fields.isEmpty else { return }
        withUnsafeMutableBytes(of: &view) { bytes in
            for (index, field) in fields.enumerated() {
                field.type._link(bytes.baseAddress! + field.offset, slot: slot(index), in: self)
            }
        }
    }

    private struct Field {
        var offset: Int
        var type: ViewField.Type
    }

    nonisolated(unsafe) private static var fieldCache: [ObjectIdentifier: [Field]] = [:]

    /// The fields of a struct that are linked, also inside its fields that
    /// are dynamic properties of their own (a property wrapper made of
    /// states), with their offsets.
    private static func fields(of type: Any.Type) -> [Field] {
        if let cached = fieldCache[ObjectIdentifier(type)] { return cached }
        var fields: [Field] = []
        func collect(_ type: Any.Type, base: Int) {
            _forEachField(of: type, options: [.ignoreUnknown]) { _, offset, fieldType, kind in
                if let linked = fieldType as? ViewField.Type {
                    fields.append(Field(offset: base + offset, type: linked))
                } else if fieldType is DynamicProperty.Type, kind == .struct {
                    collect(fieldType, base: base + offset)
                }
                return true
            }
        }
        collect(type, base: 0)
        fieldCache[ObjectIdentifier(type)] = fields
        return fields
    }
}

/// A property a view's host sets before asking the view for its body.
internal protocol ViewField {
    static func _link(_ pointer: UnsafeMutableRawPointer, slot: Int, in context: MakeContext)
}
