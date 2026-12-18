// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit

/// A view that shows a node tree: NSHostingView, whatever its content.
internal protocol HostView: AnyObject {
    func update()
}

/// The description of a view the engine lays out and draws: what the public
/// view types resolve to. MinkarViewEngine consumes it.
internal final class ViewNode {
    enum Kind {
        case empty
        case group
        case text(String)
        case fill(NSColor)
        case spacer(minLength: CGFloat?)
        case vstack(alignment: HorizontalAlignment, spacing: CGFloat?)
        case hstack(alignment: VerticalAlignment, spacing: CGFloat?)
        case padding(EdgeInsets)
        case frame(width: CGFloat?, height: CGFloat?, alignment: Alignment)
        case layered(alignment: Alignment, mainIndex: Int)
        case environment((inout EnvironmentValues) -> Void)
        case clip((CGRect) -> Path)
        case shape((CGRect) -> Path, fill: ((EnvironmentValues) -> NSColor)?,
                   stroke: ((EnvironmentValues) -> NSColor, StrokeStyle)?)
        case geometry((CGSize) -> ViewNode)
    }

    let kind: Kind
    let children: [ViewNode]

    init(kind: Kind, children: [ViewNode] = []) {
        self.kind = kind
        self.children = children
    }

    static let defaultPadding: CGFloat = 16

    /// A view's node: a primitive's own, or its body's.
    static func make<V: View>(_ view: V) -> ViewNode {
        if let primitive = view as? PrimitiveView { return primitive.makeNode() }
        if V.Body.self == Never.self { return ViewNode(kind: .empty) }
        return make(view.body)
    }

    static func make(any value: Any) -> ViewNode? {
        guard let view = value as? any View else { return nil }
        return make(view)
    }

    /// The nodes a stack lays out: a group's children are the stack's own.
    static func makeList<V: View>(_ view: V) -> [ViewNode] {
        let node = make(view)
        if case .group = node.kind { return node.children.flatMap(Self.flatten) }
        if case .empty = node.kind { return [] }
        return [node]
    }

    private static func flatten(_ node: ViewNode) -> [ViewNode] {
        if case .group = node.kind { return node.children.flatMap(flatten) }
        if case .empty = node.kind { return [] }
        return [node]
    }

    /// Hosts to redraw when a state changes.
    nonisolated(unsafe) static var hosts = NSHashTable<NSView>.weakObjects()

    static func invalidate() {
        for case let host as HostView in hosts.allObjects { host.update() }
    }
}
