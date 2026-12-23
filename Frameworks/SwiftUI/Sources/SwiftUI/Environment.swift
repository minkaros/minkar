// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit
import Combine

/// Values a view reads from its context.
public struct EnvironmentValues {
    internal var values: [ObjectIdentifier: Any] = [:]
    public init() {}

    internal subscript<Value>(key key: Any.Type, default value: Value) -> Value {
        get { values[ObjectIdentifier(key)] as? Value ?? value }
        set { values[ObjectIdentifier(key)] = newValue }
    }

    public var font: Font? {
        get { self[key: FontKey.self, default: nil] }
        set { self[key: FontKey.self, default: nil] = newValue }
    }
    public var foregroundColor: Color? {
        get { self[key: ForegroundColorKey.self, default: nil] }
        set { self[key: ForegroundColorKey.self, default: nil] = newValue }
    }
    /// Whether the controls in the view respond to the user (default true).
    public var isEnabled: Bool {
        get { self[key: IsEnabledKey.self, default: true] }
        set { self[key: IsEnabledKey.self, default: true] = newValue }
    }
    /// The most lines a text shows (nil: as many as it needs).
    public var lineLimit: Int? {
        get { self[key: LineLimitKey.self, default: nil] }
        set { self[key: LineLimitKey.self, default: nil] = newValue }
    }
    public var controlSize: ControlSize {
        get { self[key: ControlSizeKey.self, default: .regular] }
        set { self[key: ControlSizeKey.self, default: .regular] = newValue }
    }
    /// How the lines of a text with more than one are aligned.
    public var multilineTextAlignment: TextAlignment {
        get { self[key: TextAlignmentKey.self, default: .leading] }
        set { self[key: TextAlignmentKey.self, default: .leading] = newValue }
    }

    /// An object put in the environment by its type (environmentObject(_:)).
    internal subscript<Object>(object key: ObjectIdentifier) -> Object? {
        get { values[key] as? Object }
        set { values[key] = newValue }
    }

    // Minkar's own values: what the controls are given by their modifiers.
    internal var buttonStyle: ButtonStyleKind {
        get { self[key: ButtonStyleKey.self, default: .automatic] }
        set { self[key: ButtonStyleKey.self, default: .automatic] = newValue }
    }
    internal var keyboardShortcut: KeyboardShortcut? {
        get { self[key: KeyboardShortcutKey.self, default: nil] }
        set { self[key: KeyboardShortcutKey.self, default: nil] = newValue }
    }
    internal var help: String? {
        get { self[key: HelpKey.self, default: nil] }
        set { self[key: HelpKey.self, default: nil] = newValue }
    }
    internal var onSubmit: (() -> Void)? {
        get { self[key: SubmitKey.self, default: nil] }
        set { self[key: SubmitKey.self, default: nil] = newValue }
    }
    internal var textFieldRounded: Bool {
        get { self[key: TextFieldStyleKey.self, default: false] }
        set { self[key: TextFieldStyleKey.self, default: false] = newValue }
    }
    internal var textSelectable: Bool {
        get { self[key: TextSelectionKey.self, default: false] }
        set { self[key: TextSelectionKey.self, default: false] = newValue }
    }
    internal var listStyle: ListStyleKind {
        get { self[key: ListStyleKey.self, default: .automatic] }
        set { self[key: ListStyleKey.self, default: .automatic] = newValue }
    }
    internal var scrollContentBackground: Visibility {
        get { self[key: ScrollBackgroundKey.self, default: .automatic] }
        set { self[key: ScrollBackgroundKey.self, default: .automatic] = newValue }
    }
    internal var scrollTargets: ScrollTargets? {
        get { self[key: ScrollTargetsKey.self, default: nil] }
        set { self[key: ScrollTargetsKey.self, default: nil] = newValue }
    }
}

private enum FontKey {}
private enum ForegroundColorKey {}
private enum IsEnabledKey {}
private enum LineLimitKey {}
private enum ControlSizeKey {}
private enum TextAlignmentKey {}
private enum ButtonStyleKey {}
private enum KeyboardShortcutKey {}
private enum HelpKey {}
private enum SubmitKey {}
private enum TextFieldStyleKey {}
private enum TextSelectionKey {}
private enum ListStyleKey {}
private enum ScrollBackgroundKey {}
private enum ScrollTargetsKey {}

/// The sizes of a control.
public enum ControlSize: CaseIterable, Hashable, Sendable {
    case mini
    case small
    case regular
    case large
    case extraLarge

    internal var nsControlSize: NSControlSize {
        switch self {
        case .mini: return .mini
        case .small: return .small
        case .regular: return .regular
        case .large, .extraLarge: return .large
        }
    }
}

/// How lines of text are aligned.
@frozen public enum TextAlignment: Hashable, CaseIterable, Sendable {
    case leading
    case center
    case trailing
}

/// Whether something is shown.
@frozen public enum Visibility: Hashable, CaseIterable, Sendable {
    case automatic
    case visible
    case hidden
}

/// Changes a value of the environment of a view with a function.
@frozen public struct _EnvironmentKeyTransformModifier<Value>: ViewModifier {
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var transform: (inout Value) -> Void
    @inlinable public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, transform: @escaping (inout Value) -> Void) {
        self.keyPath = keyPath
        self.transform = transform
    }
    public typealias Body = Never
}

extension _EnvironmentKeyTransformModifier: EnvironmentModifier {
    var change: (inout EnvironmentValues) -> Void {
        let keyPath = self.keyPath, transform = self.transform
        return { transform(&$0[keyPath: keyPath]) }
    }
}

extension View {
    @inlinable public func transformEnvironment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, transform: @escaping (inout V) -> Void) -> some View {
        modifier(_EnvironmentKeyTransformModifier(keyPath: keyPath, transform: transform))
    }
    @inlinable public func disabled(_ disabled: Bool) -> some View {
        transformEnvironment(\.isEnabled) { $0 = $0 && !disabled }
    }
    @inlinable public func lineLimit(_ number: Int?) -> some View {
        environment(\.lineLimit, number)
    }
    @inlinable public func controlSize(_ controlSize: ControlSize) -> some View {
        environment(\.controlSize, controlSize)
    }
    @inlinable public func multilineTextAlignment(_ alignment: TextAlignment) -> some View {
        environment(\.multilineTextAlignment, alignment)
    }
    /// Puts an object in the environment of the view, for its
    /// EnvironmentObject properties of the object's type.
    @inlinable public func environmentObject<T: ObservableObject>(_ object: T) -> some View {
        environment(T.environmentStore, object)
    }
}

extension ObservableObject {
    /// Where the environment keeps an object of this type.
    public static var environmentStore: WritableKeyPath<EnvironmentValues, Self?> {
        \EnvironmentValues.[object: ObjectIdentifier(Self.self)]
    }
}

/// An object a view takes from its environment, put there by an ancestor
/// with environmentObject(_:); the view is redrawn when it changes.
@frozen @propertyWrapper public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {
    @usableFromInline internal var _store: ObjectType?
    public init() { _store = nil }
    @inlinable public var wrappedValue: ObjectType {
        if let store = _store { return store }
        error()
    }
    public var projectedValue: Wrapper {
        Wrapper(root: wrappedValue)
    }
    @usableFromInline internal func error() -> Never {
        fatalError("No ObservableObject of type \(ObjectType.self) found. A View.environmentObject(_:) for \(ObjectType.self) may be missing as an ancestor of this view.")
    }

    /// Bindings to the object's properties.
    @dynamicMemberLookup @frozen public struct Wrapper {
        internal let root: ObjectType
        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            let root = self.root
            return Binding(get: { root[keyPath: keyPath] }, set: { root[keyPath: keyPath] = $0 })
        }
    }
}

extension EnvironmentObject: ViewField {
    static func _link(_ pointer: UnsafeMutableRawPointer, slot: Int, in context: MakeContext) {
        let object: ObjectType? = context.environment[object: ObjectIdentifier(ObjectType.self)]
        pointer.assumingMemoryBound(to: EnvironmentObject<ObjectType>.self).pointee._store = object
        if let object { context.observe(object) }
    }
}

/// An object a view is given; the view is redrawn when it changes.
@frozen @propertyWrapper public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {
    public var wrappedValue: ObjectType
    public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }
    public init(initialValue: ObjectType) { self.init(wrappedValue: initialValue) }
    public var projectedValue: Wrapper { Wrapper(root: wrappedValue) }

    /// Bindings to the object's properties.
    @dynamicMemberLookup @frozen public struct Wrapper {
        internal let root: ObjectType
        public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
            let root = self.root
            return Binding(get: { root[keyPath: keyPath] }, set: { root[keyPath: keyPath] = $0 })
        }
    }
}

extension ObservedObject: ViewField {
    static func _link(_ pointer: UnsafeMutableRawPointer, slot: Int, in context: MakeContext) {
        context.observe(pointer.assumingMemoryBound(to: ObservedObject<ObjectType>.self).pointee.wrappedValue)
    }
}

/// An object a view owns: made once, kept while the view stays in its place.
@frozen @propertyWrapper public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {
    @usableFromInline internal var thunk: () -> ObjectType
    @usableFromInline internal var _object: ObjectType?
    @inlinable public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) {
        self.thunk = thunk
        _object = nil
    }
    public var wrappedValue: ObjectType {
        _object ?? thunk()
    }
    public var projectedValue: ObservedObject<ObjectType>.Wrapper {
        ObservedObject<ObjectType>.Wrapper(root: wrappedValue)
    }
}

extension StateObject: ViewField {
    static func _link(_ pointer: UnsafeMutableRawPointer, slot: Int, in context: MakeContext) {
        let property = pointer.assumingMemoryBound(to: StateObject<ObjectType>.self)
        let object: ObjectType
        if let kept = context.object(at: slot) as? ObjectType {
            object = kept
        } else {
            object = property.pointee.thunk()
            context.setObject(object, at: slot)
        }
        property.pointee._object = object
        context.observe(object)
    }
}
