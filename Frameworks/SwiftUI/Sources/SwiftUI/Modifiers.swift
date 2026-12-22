// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import CoreGraphics

/// Changes a view into another.
public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = _ViewModifier_Content<Self>
    @ViewBuilder func body(content: Content) -> Body
}

extension ViewModifier where Body == Never {
    public func body(content: Content) -> Never {
        fatalError("\(Self.self) is applied by the system")
    }
}

/// The view a modifier changes, inside the modifier's body.
public struct _ViewModifier_Content<Modifier: ViewModifier>: View {
    internal var node: ViewNode
    public typealias Body = Never
}

extension _ViewModifier_Content: PrimitiveView {
    func makeNode() -> ViewNode { node }
}

/// A view with a modifier applied.
@frozen public struct ModifiedContent<Content, Modifier> {
    public var content: Content
    public var modifier: Modifier
    @inlinable public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }
}

extension ModifiedContent: View where Content: View, Modifier: ViewModifier {
    public typealias Body = Never
}

extension ModifiedContent: PrimitiveView where Content: View, Modifier: ViewModifier {
    func makeNode() -> ViewNode {
        if let writer = modifier as? EnvironmentModifier {
            let inner = MakeContext.current.map { $0.with(writer.change) { ViewNode.make(content) } }
                ?? ViewNode.make(content)
            return ViewNode(kind: .environment(writer.change), children: [inner])
        }
        let inner = ViewNode.make(content)
        if let primitive = modifier as? PrimitiveModifier {
            return primitive.apply(to: inner)
        }
        var modifier = self.modifier
        MakeContext.current?.link(&modifier)
        return ViewNode.make(modifier.body(content: _ViewModifier_Content(node: inner)))
    }
}

/// A modifier Minkar applies itself.
internal protocol PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode
}

extension View {
    @inlinable public func modifier<T>(_ modifier: T) -> ModifiedContent<Self, T> {
        ModifiedContent(content: self, modifier: modifier)
    }
}

/// Insets a view.
@frozen public struct _PaddingLayout: ViewModifier {
    public var edges: Edge.Set
    public var insets: EdgeInsets?
    @inlinable public init(edges: Edge.Set = .all, insets: EdgeInsets?) {
        self.edges = edges
        self.insets = insets
    }
    public typealias Body = Never
}

extension _PaddingLayout: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        let i = insets ?? EdgeInsets(_all: ViewNode.defaultPadding)
        return ViewNode(kind: .padding(EdgeInsets(
            top: edges.contains(.top) ? i.top : 0, leading: edges.contains(.leading) ? i.leading : 0,
            bottom: edges.contains(.bottom) ? i.bottom : 0, trailing: edges.contains(.trailing) ? i.trailing : 0)),
            children: [node])
    }
}

extension View {
    @inlinable public func padding(_ insets: EdgeInsets) -> some View {
        modifier(_PaddingLayout(edges: .all, insets: insets))
    }
    @inlinable public func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
        modifier(_PaddingLayout(edges: edges, insets: length.map { EdgeInsets(_all: $0) }))
    }
    @inlinable public func padding(_ length: CGFloat) -> some View {
        padding(.all, length)
    }
}

/// Gives a view a size.
@frozen public struct _FrameLayout: ViewModifier {
    @usableFromInline internal let width: CGFloat?
    @usableFromInline internal let height: CGFloat?
    @usableFromInline internal let alignment: Alignment
    public init(width: CGFloat?, height: CGFloat?, alignment: Alignment) {
        self.width = width
        self.height = height
        self.alignment = alignment
    }
    public typealias Body = Never
}

extension _FrameLayout: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        ViewNode(kind: .frame(width: width, height: height, alignment: alignment), children: [node])
    }
}

extension View {
    @inlinable public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(_FrameLayout(width: width, height: height, alignment: alignment))
    }
}

/// Draws a view behind another.
@frozen public struct _BackgroundModifier<Background: View>: ViewModifier {
    public var background: Background
    public var alignment: Alignment
    @inlinable public init(background: Background, alignment: Alignment = .center) {
        self.background = background
        self.alignment = alignment
    }
    public typealias Body = Never
}

extension _BackgroundModifier: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        ViewNode(kind: .layered(alignment: alignment, mainIndex: 1), children: [ViewNode.make(background), node])
    }
}

/// Draws a view over another.
@frozen public struct _OverlayModifier<Overlay: View>: ViewModifier {
    public var overlay: Overlay
    public var alignment: Alignment
    @inlinable public init(overlay: Overlay, alignment: Alignment = .center) {
        self.overlay = overlay
        self.alignment = alignment
    }
    public typealias Body = Never
}

extension _OverlayModifier: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        ViewNode(kind: .layered(alignment: alignment, mainIndex: 0), children: [node, ViewNode.make(overlay)])
    }
}

/// Fills the space behind a view with a style.
@frozen public struct _BackgroundStyleModifier<Style: ShapeStyle>: ViewModifier {
    public var style: Style
    public var ignoresSafeAreaEdges: Edge.Set
    @inlinable public init(style: Style, ignoresSafeAreaEdges: Edge.Set) {
        self.style = style
        self.ignoresSafeAreaEdges = ignoresSafeAreaEdges
    }
    public typealias Body = Never
}

extension _BackgroundStyleModifier: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        ViewNode(kind: .layered(alignment: .center, mainIndex: 1),
                 children: [ViewNode(kind: .fill(style.resolvedColor(in: EnvironmentValues()))), node])
    }
}

/// Writes a value into the environment of a view.
@frozen public struct _EnvironmentKeyWritingModifier<Value>: ViewModifier {
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var value: Value
    @inlinable public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, value: Value) {
        self.keyPath = keyPath
        self.value = value
    }
    public typealias Body = Never
}

extension _EnvironmentKeyWritingModifier: EnvironmentModifier {
    var change: (inout EnvironmentValues) -> Void {
        let keyPath = self.keyPath, value = self.value
        return { $0[keyPath: keyPath] = value }
    }
}

/// A modifier that changes its content's environment: applied while the
/// content is made (the views read it then) and when it is drawn.
internal protocol EnvironmentModifier {
    var change: (inout EnvironmentValues) -> Void { get }
}

extension View {
    @inlinable public func environment<V>(_ keyPath: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some View {
        modifier(_EnvironmentKeyWritingModifier(keyPath: keyPath, value: value))
    }
    @inlinable public func font(_ font: Font?) -> some View {
        environment(\.font, font)
    }
    @inlinable public func foregroundColor(_ color: Color?) -> some View {
        environment(\.foregroundColor, color)
    }
}

/// Clips a view to a shape.
@frozen public struct _ClipEffect<ClipShape: Shape> {
    public var shape: ClipShape
    public var style: FillStyle
    @inlinable public init(shape: ClipShape, style: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
    }
}

extension _ClipEffect: ViewModifier {
    public typealias Body = Never
}

extension _ClipEffect: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        let shape = self.shape
        return ViewNode(kind: .clip({ shape.path(in: $0) }), children: [node])
    }
}

extension View {
    @inlinable public func clipShape<S: Shape>(_ shape: S, style: FillStyle = FillStyle()) -> some View {
        modifier(_ClipEffect(shape: shape, style: style))
    }
}
