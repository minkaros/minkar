// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import Foundation

/// Values a view reads from its context.
public struct EnvironmentValues {
    internal var values: [ObjectIdentifier: Any] = [:]
    public init() {}
    public var font: Font? {
        get { values[ObjectIdentifier(FontKey.self)] as? Font }
        set { values[ObjectIdentifier(FontKey.self)] = newValue }
    }
    public var foregroundColor: Color? {
        get { values[ObjectIdentifier(ForegroundColorKey.self)] as? Color }
        set { values[ObjectIdentifier(ForegroundColorKey.self)] = newValue }
    }
}

private enum FontKey {}
private enum ForegroundColorKey {}

/// Storage a view owns; a change redraws the views that read it.
@frozen @propertyWrapper public struct State<Value>: DynamicProperty {
    @usableFromInline internal var _value: Value
    @usableFromInline internal var _location: StateBox<Value>?
    public init(wrappedValue value: Value) {
        _value = value
        _location = StateBox(value)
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

@usableFromInline internal final class StateBox<Value> {
    var value: Value { didSet { ViewNode.invalidate() } }
    init(_ value: Value) { self.value = value }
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
