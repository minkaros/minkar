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
        /// Its one child, with an id (ForEach's, .id(_:), .tag(_:)).
        case identified(AnyHashable)
        /// A view of AppKit's own.
        case platform(any PlatformView)
        case zstack(alignment: Alignment)
        case flexFrame(minWidth: CGFloat?, idealWidth: CGFloat?, maxWidth: CGFloat?,
                       minHeight: CGFloat?, idealHeight: CGFloat?, maxHeight: CGFloat?,
                       alignment: Alignment)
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
        guard let context = MakeContext.current else { return makeHere(view) }
        return context.enter(V.self) { makeHere(view) }
    }

    /// A view's node in the current place: its properties set first.
    private static func makeHere<V: View>(_ view: V) -> ViewNode {
        if let primitive = view as? PrimitiveView { return primitive.makeNode() }
        if let representable = view as? any NSViewRepresentable { return represented(representable) }
        if V.Body.self == Never.self { return ViewNode(kind: .empty) }
        var view = view
        MakeContext.current?.link(&view)
        return make(view.body)
    }

    private static func represented<R: NSViewRepresentable>(_ representable: R) -> ViewNode {
        .platform(RepresentedView(representable: representable))
    }

    /// A view's node with an explicit identity (ForEach's ids, .id(_:)).
    static func make<V: View>(_ view: V, id: AnyHashable) -> ViewNode {
        guard let context = MakeContext.current else { return makeHere(view) }
        return context.enter(id: id) { make(view) }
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

    nonisolated(unsafe) private static var rendering = false
    nonisolated(unsafe) private static var pending = false

    /// Redraws the hosts now; a change made while they draw (a binding set
    /// by a view's update) redraws them once they are done.
    static func invalidate() {
        // A change made off the main thread (a task's action) or while the
        // hosts draw redraws them on the main thread's next turn.
        guard !rendering, Thread.isMainThread else { return invalidateSoon() }
        rendering = true
        defer { rendering = false }
        for case let host as HostView in hosts.allObjects { host.update() }
    }

    /// Redraws the hosts once, on the main run loop's next turn (an object
    /// says it will change before it does).
    static func invalidateSoon() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async {
            pending = false
            invalidate()
        }
    }
}
