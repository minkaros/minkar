// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit
import ObjectiveC

/// A view AppKit draws: the engine lays it out like any other and leaves its
/// drawing to the NSView it makes. NSViewRepresentable is one; so are the
/// controls (buttons, text fields, lists).
internal protocol PlatformView {
    func makeView(_ environment: EnvironmentValues) -> NSView
    func updateView(_ view: NSView, _ environment: EnvironmentValues)
    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize
    func dismantleView(_ view: NSView)
}

extension PlatformView {
    func dismantleView(_ view: NSView) {}

    /// The size of a view by its own intrinsic size, the proposal in a
    /// dimension where it has none.
    func intrinsicSize(_ proposal: ProposedViewSize, view: NSView) -> CGSize {
        let intrinsic = view.intrinsicContentSize
        func pick(_ value: CGFloat, _ proposed: CGFloat?) -> CGFloat {
            if value >= 0 { return value }
            return proposed.flatMap { $0.isFinite ? $0 : nil } ?? 10
        }
        return CGSize(width: pick(intrinsic.width, proposal.width), height: pick(intrinsic.height, proposal.height))
    }
}

extension ViewNode {
    static func platform(_ view: some PlatformView) -> ViewNode { ViewNode(kind: .platform(view)) }
}

/// A proposal of a size: a dimension left nil asks for the view's ideal size.
@frozen public struct ProposedViewSize: Equatable, Sendable {
    public var width: CGFloat?
    public var height: CGFloat?
    @inlinable public init(width: CGFloat?, height: CGFloat?) {
        self.width = width
        self.height = height
    }
    @inlinable public init(_ size: CGSize) { self.init(width: size.width, height: size.height) }
    public static let zero = ProposedViewSize(width: 0, height: 0)
    public static let unspecified = ProposedViewSize(width: nil, height: nil)
    public static let infinity = ProposedViewSize(width: .infinity, height: .infinity)
    @inlinable public func replacingUnspecifiedDimensions(by size: CGSize = CGSize(width: 10, height: 10)) -> CGSize {
        CGSize(width: width ?? size.width, height: height ?? size.height)
    }
}

/// A proposal as the platform views' layout hooks are given it.
public struct _ProposedSize: Equatable {
    internal var width: CGFloat?
    internal var height: CGFloat?
    internal init(width: CGFloat?, height: CGFloat?) {
        self.width = width
        self.height = height
    }
}

/// How a platform view takes part in layout: Minkar's layout asks for none.
public struct _LayoutTraits: Equatable {
    internal init() {}
}

/// Options of a platform view's layout.
public struct _PlatformViewRepresentableLayoutOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
}

/// The views a platform view contains, as accessibility sees them.
public enum _IdentifiedViewTree {
    case empty
}

/// The context of a change: none is animated in Minkar yet.
public struct Transaction {
    internal var disablesAnimations = false
    public init() {}
}

/// An AppKit view in a SwiftUI view hierarchy.
public protocol NSViewRepresentable: View where Body == Never {
    associatedtype NSViewType: NSView
    associatedtype Coordinator = Void
    typealias Context = NSViewRepresentableContext<Self>

    func makeNSView(context: Context) -> NSViewType
    func updateNSView(_ nsView: NSViewType, context: Context)
    static func dismantleNSView(_ nsView: NSViewType, coordinator: Coordinator)
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSViewType, context: Context) -> CGSize?
    static func _layoutOptions(_ provider: NSViewType) -> _PlatformViewRepresentableLayoutOptions
    func makeCoordinator() -> Coordinator
    func _identifiedViewTree(in nsView: NSViewType) -> _IdentifiedViewTree
    func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for nsView: NSViewType)
    func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, nsView: NSViewType)
    static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs)
    static var _invalidatesSizeOnConstraintChanges: Bool { get }
}

extension NSViewRepresentable {
    public static func dismantleNSView(_ nsView: NSViewType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSViewType, context: Context) -> CGSize? { nil }
    public static func _layoutOptions(_ provider: NSViewType) -> _PlatformViewRepresentableLayoutOptions { [] }
    public func _identifiedViewTree(in nsView: NSViewType) -> _IdentifiedViewTree { .empty }
    public func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for nsView: NSViewType) {}
    public func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, nsView: NSViewType) {}
    public static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs) {}
    public static var _invalidatesSizeOnConstraintChanges: Bool { true }
    public var body: Never {
        fatalError("\(Self.self) is an AppKit view and has no body")
    }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        _ViewOutputs(node: .platform(RepresentedView(representable: view.value)))
    }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _ViewListOutputs(nodes: [.platform(RepresentedView(representable: view.value))])
    }
}

extension NSViewRepresentable where Coordinator == Void {
    public func makeCoordinator() -> Coordinator { () }
}

/// What a representable's methods are given.
public struct NSViewRepresentableContext<Representable: NSViewRepresentable> {
    public let coordinator: Representable.Coordinator
    public var transaction: Transaction
    public var environment: EnvironmentValues
    internal init(coordinator: Representable.Coordinator, environment: EnvironmentValues) {
        self.coordinator = coordinator
        self.transaction = Transaction()
        self.environment = environment
    }
}

/// A representable as a platform view: its coordinator is made before its
/// view and kept with it.
internal struct RepresentedView<Representable: NSViewRepresentable>: PlatformView {
    let representable: Representable

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let coordinator = representable.makeCoordinator()
        let view = representable.makeNSView(context: Self.context(coordinator, environment))
        objc_setAssociatedObject(view, &coordinatorKey, CoordinatorBox(coordinator), .OBJC_ASSOCIATION_RETAIN)
        return view
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let view = view as? Representable.NSViewType, let coordinator = Self.coordinator(of: view) else { return }
        representable.updateNSView(view, context: Self.context(coordinator, environment))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        guard let nsView = view as? Representable.NSViewType, let coordinator = Self.coordinator(of: nsView) else {
            return intrinsicSize(proposal, view: view)
        }
        var size = representable.sizeThatFits(
            proposal, nsView: nsView, context: Self.context(coordinator, EnvironmentValues()))
            ?? intrinsicSize(proposal, view: view)
        representable._overrideSizeThatFits(
            &size, in: _ProposedSize(width: proposal.width, height: proposal.height), nsView: nsView)
        return size
    }

    func dismantleView(_ view: NSView) {
        guard let view = view as? Representable.NSViewType, let coordinator = Self.coordinator(of: view) else { return }
        Representable.dismantleNSView(view, coordinator: coordinator)
    }

    private static func context(_ coordinator: Representable.Coordinator, _ environment: EnvironmentValues) -> Representable.Context {
        NSViewRepresentableContext(coordinator: coordinator, environment: environment)
    }

    private static func coordinator(of view: NSView) -> Representable.Coordinator? {
        (objc_getAssociatedObject(view, &coordinatorKey) as? CoordinatorBox<Representable.Coordinator>)?.value
    }
}

nonisolated(unsafe) private var coordinatorKey: UInt8 = 0

private final class CoordinatorBox<Value> {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// An AppKit view that shows a node tree made by its SwiftUI host: what a
/// control shows inside it (a button's label, a list's rows).
internal class NodeHostView: NSView {
    var node: ViewNode {
        didSet { update() }
    }

    init(_ node: ViewNode) {
        self.node = node
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("NodeHostView is not made from an archive") }

    override var isFlipped: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        update()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        update()
    }

    func update() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.update() }
            return
        }
        MainActor.assumeIsolated { Engine.render(node, in: self) }
    }

    /// Clicks it answers: how many in a row, and what they do.
    var clicks: (count: Int, action: () -> Void)?
    var pointingCursor = false {
        didSet { if pointingCursor != oldValue { window?.invalidateCursorRects(for: self) } }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard clicks != nil else { return super.hitTest(point) }
        let local = superview.map { convert(point, from: $0) } ?? point
        return bounds.contains(local) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        if clicks == nil { super.mouseDown(with: event) }
    }

    override func mouseUp(with event: NSEvent) {
        guard let clicks else { return super.mouseUp(with: event) }
        if event.clickCount == clicks.count, bounds.contains(convert(event.locationInWindow, from: nil)) {
            clicks.action()
        }
    }

    override func resetCursorRects() {
        if pointingCursor { addCursorRect(bounds, cursor: .pointingHand) }
    }

    /// The tree's size for a proposal (nil: its ideal size).
    func size(_ proposal: ProposedViewSize) -> CGSize {
        MainActor.assumeIsolated {
            Engine.size(of: node, proposed: proposal.width == nil && proposal.height == nil ? nil
                : CGSize(width: proposal.width ?? .infinity, height: proposal.height ?? .infinity))
        }
    }
}
