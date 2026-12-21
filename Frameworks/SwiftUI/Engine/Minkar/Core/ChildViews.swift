// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// One or two child views kept as their own nodes, for the modifiers that
// wrap their content (frame, padding, overlay, background, environment).
// SwiftCrossUI used its generated tuple views for this; they are not built
// (SU2 step 2). Rendered directly they lay their children out as a group.

/// A child view's node and the view, as the layout system takes them.
@MainActor
private func layoutable<V: View>(_ node: AnyViewGraphNode<V>, _ view: V) -> LayoutSystem.LayoutableChild {
    LayoutSystem.LayoutableChild(
        computeLayout: { proposedSize, environment in
            node.computeLayout(with: view, proposedSize: proposedSize, environment: environment)
        },
        commit: { node.commit() },
        tag: "\(type(of: view))"
    )
}

/// The node of one child view.
public final class OneChildNodes<Child0: View>: StackChildren {
    var child0: AnyViewGraphNode<Child0>
    var stackLayoutCache = StackLayoutCache.initial

    public var widgets: [AnyWidget] { [child0.widget] }
    public var erasedNodes: [ErasedViewGraphNode] { [ErasedViewGraphNode(wrapping: child0)] }

    init<Backend: BaseAppBackend>(_ view0: Child0, backend: Backend, environment: EnvironmentValues) {
        child0 = AnyViewGraphNode(for: view0, backend: backend, environment: environment)
    }
}

/// The nodes of two child views.
public final class TwoChildNodes<Child0: View, Child1: View>: StackChildren {
    var child0: AnyViewGraphNode<Child0>
    var child1: AnyViewGraphNode<Child1>
    var stackLayoutCache = StackLayoutCache.initial

    public var widgets: [AnyWidget] { [child0.widget, child1.widget] }
    public var erasedNodes: [ErasedViewGraphNode] {
        [ErasedViewGraphNode(wrapping: child0), ErasedViewGraphNode(wrapping: child1)]
    }

    init<Backend: BaseAppBackend>(
        _ view0: Child0, _ view1: Child1, backend: Backend, environment: EnvironmentValues
    ) {
        child0 = AnyViewGraphNode(for: view0, backend: backend, environment: environment)
        child1 = AnyViewGraphNode(for: view1, backend: backend, environment: environment)
    }
}

/// Lays its children out as a group, as Group does.
@MainActor
protocol GroupedChildren: TypeSafeView {}

extension GroupedChildren {
    func asWidget<Backend: BaseAppBackend>(_ children: Children, backend: Backend) -> Backend.Widget {
        Group(content: self).asWidget(children, backend: backend)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: Children, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        Group(content: self).computeLayout(
            widget, children: children, proposedSize: proposedSize,
            environment: environment, backend: backend)
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: Children, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        Group(content: self).commit(
            widget, children: children, layout: layout, environment: environment, backend: backend)
    }
}

/// One child view: what a stack's or a group's content is (the public
/// initializers wrap it, as SwiftCrossUI's result builder did).
public struct OneChild<View0: View>: View, GroupedChildren {
    typealias Children = OneChildNodes<View0>
    var view0: View0
    public var body = EmptyView()

    init(_ view0: View0) { self.view0 = view0 }

    func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> Children {
        Children(view0, backend: backend, environment: environment)
    }

    func layoutableChildren<Backend: BaseAppBackend>(backend: Backend, children: Children)
        -> [LayoutSystem.LayoutableChild]
    {
        [layoutable(children.child0, view0)]
    }
}

/// Two child views.
struct TwoChildren<View0: View, View1: View>: View, GroupedChildren {
    typealias Children = TwoChildNodes<View0, View1>
    var view0: View0
    var view1: View1
    var body = EmptyView()

    init(_ view0: View0, _ view1: View1) {
        self.view0 = view0
        self.view1 = view1
    }

    func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> Children {
        Children(view0, view1, backend: backend, environment: environment)
    }

    func layoutableChildren<Backend: BaseAppBackend>(backend: Backend, children: Children)
        -> [LayoutSystem.LayoutableChild]
    {
        [layoutable(children.child0, view0), layoutable(children.child1, view1)]
    }
}
