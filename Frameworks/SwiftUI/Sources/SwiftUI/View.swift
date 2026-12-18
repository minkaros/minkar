// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The View protocol and what the system's views are made of. Names and
// signatures come from the symbols the designated apps import and from the
// public documentation (Docs/SwiftUI.md); the graph types are Minkar's own,
// opaque to clients.

/// A part of an app's user interface.
public protocol View {
    associatedtype Body: View
    @ViewBuilder var body: Body { get }
    static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs
    static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs
    static func _viewListCount(inputs: _ViewListCountInputs) -> Int?
}

/// A value of the view graph: opaque to clients.
public struct _GraphValue<Value> {
    internal var value: Value
}

public struct _ViewInputs {
    internal var node: ViewNode?
}

public struct _ViewOutputs {
    internal var node: ViewNode?
}

public struct _ViewListInputs {
    internal var node: ViewNode?
}

public struct _ViewListOutputs {
    internal var nodes: [ViewNode]
}

public struct _ViewListCountInputs {
    internal init() {}
}

extension View {
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        _ViewOutputs(node: ViewNode.make(view.value))
    }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _ViewListOutputs(nodes: ViewNode.makeList(view.value))
    }
    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? {
        nil
    }
}

/// A view with no body of its own: Minkar draws it.
internal protocol PrimitiveView {
    func makeNode() -> ViewNode
}

extension View where Body == Never {
    public var body: Never {
        fatalError("\(Self.self) is drawn by the system and has no body")
    }
}

extension Never: View {
    public typealias Body = Never
}

/// A view that shows nothing.
@frozen public struct EmptyView: View {
    @inlinable public init() {}
    public typealias Body = Never
}

extension EmptyView: PrimitiveView {
    func makeNode() -> ViewNode { ViewNode(kind: .empty) }
}

/// Views in a tuple, as a view builder makes them.
@frozen public struct TupleView<T>: View {
    public var value: T
    @inlinable public init(_ value: T) { self.value = value }
    public typealias Body = Never
}

extension TupleView: PrimitiveView {
    func makeNode() -> ViewNode {
        ViewNode(kind: .group, children: Mirror(reflecting: value).children.compactMap { ViewNode.make(any: $0.value) })
    }
}

/// One of two views, as `if` and `else` in a view builder make them.
@frozen public struct _ConditionalContent<TrueContent, FalseContent> {
    @frozen public enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }
    public let storage: Storage
    @usableFromInline internal init(storage: Storage) { self.storage = storage }
}

extension _ConditionalContent: View where TrueContent: View, FalseContent: View {
    public typealias Body = Never
}

extension _ConditionalContent: PrimitiveView where TrueContent: View, FalseContent: View {
    func makeNode() -> ViewNode {
        switch storage {
        case .trueContent(let v): return ViewNode.make(v)
        case .falseContent(let v): return ViewNode.make(v)
        }
    }
}

extension Optional: View where Wrapped: View {
    public typealias Body = Never
}

extension Optional: PrimitiveView where Wrapped: View {
    func makeNode() -> ViewNode {
        switch self {
        case .some(let v): return ViewNode.make(v)
        case .none: return ViewNode(kind: .empty)
        }
    }
}

/// A type-erased view.
@frozen public struct AnyView: View {
    internal var storage: AnyViewStorageBase
    public init<V: View>(_ view: V) { storage = AnyViewStorage(view) }
    public typealias Body = Never
}

extension AnyView: PrimitiveView {
    func makeNode() -> ViewNode { storage.makeNode() }
}

@usableFromInline internal class AnyViewStorageBase {
    func makeNode() -> ViewNode { ViewNode(kind: .empty) }
}

internal final class AnyViewStorage<V: View>: AnyViewStorageBase {
    let view: V
    init(_ view: V) { self.view = view }
    override func makeNode() -> ViewNode { ViewNode.make(view) }
}

/// Views shown as one, for modifiers to apply to all of them.
@frozen public struct Group<Content> {
    public var content: Content
    public typealias Body = Never
}

extension Group: View where Content: View {
    @inlinable public init(@ViewBuilder content: () -> Content) { self.content = content() }
}

extension Group: PrimitiveView where Content: View {
    func makeNode() -> ViewNode { ViewNode(kind: .group, children: [ViewNode.make(content)]) }
}
