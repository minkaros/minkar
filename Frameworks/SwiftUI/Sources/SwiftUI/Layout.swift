// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import CoreGraphics

/// An edge of a rectangle.
@frozen public enum Edge: Int8, CaseIterable {
    case top, leading, bottom, trailing

    /// A set of edges.
    @frozen public struct Set: OptionSet {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public init(_ e: Edge) { self.init(rawValue: 1 << e.rawValue) }
        public static let top = Set(.top)
        public static let leading = Set(.leading)
        public static let bottom = Set(.bottom)
        public static let trailing = Set(.trailing)
        public static let all: Set = [.top, .leading, .bottom, .trailing]
        public static let horizontal: Set = [.leading, .trailing]
        public static let vertical: Set = [.top, .bottom]
    }
}

/// Distances from the edges of a rectangle.
@frozen public struct EdgeInsets: Equatable {
    public var top: CGFloat
    public var leading: CGFloat
    public var bottom: CGFloat
    public var trailing: CGFloat
    @inlinable public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }
    @inlinable public init() { self.init(top: 0, leading: 0, bottom: 0, trailing: 0) }
    public init(_all value: CGFloat) { self.init(top: value, leading: value, bottom: value, trailing: value) }
}

/// Where views line up across a horizontal stack's axis.
@frozen public struct HorizontalAlignment: Equatable {
    @usableFromInline internal let key: Int
    internal init(key: Int) { self.key = key }
    public static let leading = HorizontalAlignment(key: 0)
    public static let center = HorizontalAlignment(key: 1)
    public static let trailing = HorizontalAlignment(key: 2)
}

/// Where views line up across a vertical stack's axis.
@frozen public struct VerticalAlignment: Equatable {
    @usableFromInline internal let key: Int
    internal init(key: Int) { self.key = key }
    public static let top = VerticalAlignment(key: 0)
    public static let center = VerticalAlignment(key: 1)
    public static let bottom = VerticalAlignment(key: 2)
}

/// Where a view lies in a larger frame.
@frozen public struct Alignment: Equatable {
    public var horizontal: HorizontalAlignment
    public var vertical: VerticalAlignment
    @inlinable public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {
        self.horizontal = horizontal
        self.vertical = vertical
    }
    public static let center = Alignment(horizontal: .center, vertical: .center)
    public static let top = Alignment(horizontal: .center, vertical: .top)
    public static let bottom = Alignment(horizontal: .center, vertical: .bottom)
    public static let leading = Alignment(horizontal: .leading, vertical: .center)
    public static let trailing = Alignment(horizontal: .trailing, vertical: .center)
    public static let topLeading = Alignment(horizontal: .leading, vertical: .top)
    public static let topTrailing = Alignment(horizontal: .trailing, vertical: .top)
    public static let bottomLeading = Alignment(horizontal: .leading, vertical: .bottom)
    public static let bottomTrailing = Alignment(horizontal: .trailing, vertical: .bottom)
}

/// A root that lays out a list of views.
public protocol _VariadicView_Root {}
public protocol _VariadicView_ViewRoot: _VariadicView_Root {}
public protocol _VariadicView_UnaryViewRoot: _VariadicView_ViewRoot {}

public enum _VariadicView {
    /// A root and the views it lays out.
    @frozen public struct Tree<Root: _VariadicView_Root, Content> {
        public var root: Root
        public var content: Content
        @inlinable public init(_ root: Root, @ViewBuilder content: () -> Content) {
            self.root = root
            self.content = content()
        }
        @inlinable public init(root: Root, content: Content) {
            self.root = root
            self.content = content
        }
    }
}

extension _VariadicView.Tree: View where Root: _VariadicView_ViewRoot, Content: View {
    public typealias Body = Never
}

/// A root Minkar lays out itself.
internal protocol PrimitiveRoot {
    func makeNode(children: [ViewNode]) -> ViewNode
}

extension _VariadicView.Tree: PrimitiveView where Root: _VariadicView_ViewRoot, Content: View {
    func makeNode() -> ViewNode {
        let children = ViewNode.makeList(content)
        if let root = root as? PrimitiveRoot { return root.makeNode(children: children) }
        return ViewNode(kind: .group, children: children)
    }
}

/// A vertical stack's layout.
@frozen public struct _VStackLayout: _VariadicView_UnaryViewRoot {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
}

extension _VStackLayout: PrimitiveRoot {
    func makeNode(children: [ViewNode]) -> ViewNode {
        ViewNode(kind: .vstack(alignment: alignment, spacing: spacing), children: children)
    }
}

/// A horizontal stack's layout.
@frozen public struct _HStackLayout: _VariadicView_UnaryViewRoot {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?
    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
}

extension _HStackLayout: PrimitiveRoot {
    func makeNode(children: [ViewNode]) -> ViewNode {
        ViewNode(kind: .hstack(alignment: alignment, spacing: spacing), children: children)
    }
}

/// Views one above another.
@frozen public struct VStack<Content: View>: View {
    @usableFromInline internal var _tree: _VariadicView.Tree<_VStackLayout, Content>
    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        _tree = .init(root: _VStackLayout(alignment: alignment, spacing: spacing), content: content())
    }
    public typealias Body = Never
}

extension VStack: PrimitiveView {
    func makeNode() -> ViewNode { _tree.makeNode() }
}

/// Views side by side.
@frozen public struct HStack<Content: View>: View {
    @usableFromInline internal var _tree: _VariadicView.Tree<_HStackLayout, Content>
    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        _tree = .init(root: _HStackLayout(alignment: alignment, spacing: spacing), content: content())
    }
    public typealias Body = Never
}

extension HStack: PrimitiveView {
    func makeNode() -> ViewNode { _tree.makeNode() }
}

/// Space that grows along its stack's axis.
@frozen public struct Spacer: View {
    public var minLength: CGFloat?
    @inlinable public init(minLength: CGFloat? = nil) { self.minLength = minLength }
    public typealias Body = Never
}

extension Spacer: PrimitiveView {
    func makeNode() -> ViewNode { ViewNode(kind: .spacer(minLength: minLength)) }
}

/// The size and coordinates a geometry reader gives its content.
public struct GeometryProxy {
    internal var _size: CGSize
    public var size: CGSize { _size }
}

/// A view whose content depends on the space it is given.
@frozen public struct GeometryReader<Content: View>: View {
    public var content: (GeometryProxy) -> Content
    @inlinable public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) {
        self.content = content
    }
    public typealias Body = Never
}

extension GeometryReader: PrimitiveView {
    func makeNode() -> ViewNode {
        let content = self.content
        let context = MakeContext.current, place = context?.resume()
        return ViewNode(kind: .geometry({ size in
            let make = { ViewNode.make(content(GeometryProxy(_size: size))) }
            guard let context, let place else { return make() }
            return context.make(at: place, make)
        }))
    }
}

/// A point in a view's unit space: (0, 0) its top leading corner, (1, 1) its
/// bottom trailing one.
@frozen public struct UnitPoint: Hashable {
    public var x: CGFloat
    public var y: CGFloat
    @inlinable public init() { self.init(x: 0, y: 0) }
    @inlinable public init(x: CGFloat, y: CGFloat) {
        self.x = x
        self.y = y
    }
    public static let zero = UnitPoint(x: 0, y: 0)
    public static let center = UnitPoint(x: 0.5, y: 0.5)
    public static let leading = UnitPoint(x: 0, y: 0.5)
    public static let trailing = UnitPoint(x: 1, y: 0.5)
    public static let top = UnitPoint(x: 0.5, y: 0)
    public static let bottom = UnitPoint(x: 0.5, y: 1)
    public static let topLeading = UnitPoint(x: 0, y: 0)
    public static let topTrailing = UnitPoint(x: 1, y: 0)
    public static let bottomLeading = UnitPoint(x: 0, y: 1)
    public static let bottomTrailing = UnitPoint(x: 1, y: 1)
}
