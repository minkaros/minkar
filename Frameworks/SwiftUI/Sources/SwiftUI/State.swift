// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import Foundation

/// Storage a view owns; a change redraws the views that read it.
@frozen @propertyWrapper public struct State<Value>: DynamicProperty {
    @usableFromInline internal var _value: Value
    @usableFromInline internal var _location: AnyLocation<Value>?
    public init(wrappedValue value: Value) {
        _value = value
        _location = AnyLocation(value)
    }
    public init(initialValue value: Value) { self.init(wrappedValue: value) }
    public var wrappedValue: Value {
        get { _location?.value ?? _value }
        nonmutating set { _location?.value = newValue }
    }
    public var projectedValue: Binding<Value> {
        let box = _location
        let fallback = _value
        return Binding(get: { box?.value ?? fallback }, set: { box?.value = $0 })
    }
}

extension State where Value: ExpressibleByNilLiteral {
    @inlinable public init() { self.init(wrappedValue: nil) }
}

/// A property a view's owner updates before drawing it.
public protocol DynamicProperty {}

/// Where a state's value is kept: its view's host keeps it from one render
/// to the next while the view stays in its place (MakeContext).
@usableFromInline internal final class AnyLocation<Value> {
    var value: Value { didSet { ViewNode.invalidate() } }
    init(_ value: Value) { self.value = value }
}

extension State: ViewField {
    static func _link(_ pointer: UnsafeMutableRawPointer, slot: Int, in context: MakeContext) {
        let state = pointer.assumingMemoryBound(to: State<Value>.self)
        if let kept = context.object(at: slot) as? AnyLocation<Value> {
            state.pointee._location = kept
        } else {
            let location = state.pointee._location ?? AnyLocation(state.pointee._value)
            state.pointee._location = location
            context.setObject(location, at: slot)
        }
    }
}

/// A two-way connection to a value stored elsewhere.
@frozen @propertyWrapper @dynamicMemberLookup public struct Binding<Value> {
    @usableFromInline internal let getter: () -> Value
    @usableFromInline internal let setter: (Value) -> Void
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        getter = get
        setter = set
    }
    public static func constant(_ value: Value) -> Binding<Value> { Binding(get: { value }, set: { _ in }) }
    public var wrappedValue: Value {
        get { getter() }
        nonmutating set { setter(newValue) }
    }
    public var projectedValue: Binding<Value> { self }
    public subscript<Subject>(dynamicMember keyPath: WritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding<Subject>(get: { self.wrappedValue[keyPath: keyPath] }, set: { self.wrappedValue[keyPath: keyPath] = $0 })
    }
}
