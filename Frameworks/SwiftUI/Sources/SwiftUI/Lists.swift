// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Scrolling and lists: NSScrollView and NSSplitView as platform views, their
// content drawn by the engine in a NodeHostView.

import AppKit

/// The horizontal or the vertical dimension.
@frozen public enum Axis: Int8, CaseIterable, Hashable, Sendable {
    case horizontal
    case vertical

    /// A set of axes.
    public struct Set: OptionSet, Hashable, Sendable {
        public let rawValue: Int8
        public init(rawValue: Int8) { self.rawValue = rawValue }
        public static var horizontal: Axis.Set { Axis.Set(rawValue: 1 << 0) }
        public static var vertical: Axis.Set { Axis.Set(rawValue: 1 << 1) }
    }
}

// MARK: Scroll views

/// Content that scrolls.
public struct ScrollView<Content: View>: View {
    public var content: Content
    public var axes: Axis.Set
    public var showsIndicators: Bool
    public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content()
    }
    public typealias Body = Never
}

extension ScrollView: PrimitiveView {
    func makeNode() -> ViewNode {
        let content = ViewNode(kind: .vstack(alignment: .center, spacing: nil), children: ViewNode.makeList(self.content))
        return .platform(PlatformScroll(document: content, axes: axes, showsIndicators: showsIndicators))
    }
}

/// A scroll view whose document is a node tree, as long as the tree's ideal
/// length along the axes that scroll and as wide as the scroll view across
/// them.
internal struct PlatformScroll: PlatformView {
    let document: ViewNode
    let axes: Axis.Set
    let showsIndicators: Bool
    var background: NSColor? = nil

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let scroll = DocumentScrollView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        scroll.documentView = NodeHostView(document)
        scroll.borderType = NSNoBorder
        updateView(scroll, environment)
        return scroll
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let scroll = view as? DocumentScrollView, let host = scroll.documentView as? NodeHostView else { return }
        scroll.axes = axes
        scroll.hasVerticalScroller = showsIndicators && axes.contains(.vertical)
        scroll.hasHorizontalScroller = showsIndicators && axes.contains(.horizontal)
        if let background, environment.scrollContentBackground != .hidden {
            scroll.drawsBackground = true
            scroll.backgroundColor = background
        } else {
            scroll.drawsBackground = false
        }
        host.node = document.within(environment)
        scroll.sizeDocument()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        guard let scroll = view as? DocumentScrollView, let host = scroll.documentView as? NodeHostView else { return .zero }
        // Along an axis that scrolls, as long as it is offered; across it, as
        // the content needs.
        let ideal = host.size(ProposedViewSize(
            width: axes.contains(.horizontal) ? nil : proposal.width,
            height: axes.contains(.vertical) ? nil : proposal.height))
        func pick(_ scrolls: Bool, _ proposed: CGFloat?, _ ideal: CGFloat) -> CGFloat {
            guard let proposed, proposed.isFinite else { return ideal }
            return scrolls ? proposed : min(proposed, ideal)
        }
        let size = CGSize(width: pick(axes.contains(.horizontal), proposal.width, ideal.width),
                          height: pick(axes.contains(.vertical), proposal.height, ideal.height))
        scroll.pendingSize = size
        return size
    }
}

/// An NSScrollView that sizes its NodeHostView document when it is resized.
internal final class DocumentScrollView: NSScrollView {
    var axes: Axis.Set = .vertical
    var pendingSize: CGSize?

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        sizeDocument()
    }

    func sizeDocument() {
        guard let host = documentView as? NodeHostView else { return }
        let visible = contentView.bounds.size
        let ideal = host.size(ProposedViewSize(
            width: axes.contains(.horizontal) ? nil : visible.width,
            height: axes.contains(.vertical) ? nil : visible.height))
        let size = NSSize(
            width: axes.contains(.horizontal) ? max(ideal.width, visible.width) : visible.width,
            height: axes.contains(.vertical) ? max(ideal.height, visible.height) : visible.height)
        if host.frame.size != size { host.setFrameSize(size) } else { host.update() }
    }
}

/// The views a scroll view reader can scroll to, by id.
internal final class ScrollTargets {
    private var views: [AnyHashable: WeakView] = [:]

    func register(_ id: AnyHashable, _ view: NSView) { views[id] = WeakView(view) }

    func scroll(to id: AnyHashable, anchor: UnitPoint?, retry: Bool = true) {
        guard let view = views[id]?.view, view.window != nil else {
            // A row added in the same change is drawn on the next turn.
            if retry { DispatchQueue.main.async { self.scroll(to: id, anchor: anchor, retry: false) } }
            return
        }
        guard let clip = view.enclosingScrollView?.contentView else {
            view.scrollToVisible(view.bounds)
            return
        }
        let frame = clip.convert(view.bounds, from: view)
        let visible = clip.bounds
        var origin = visible.origin
        if let anchor {
            // The anchor of the view at the same anchor of the visible area.
            origin.y = frame.minY + frame.height * anchor.y - visible.height * anchor.y
            origin.x = frame.minX + frame.width * anchor.x - visible.width * anchor.x
        } else {
            if frame.maxY > visible.maxY { origin.y = frame.maxY - visible.height }
            if frame.minY < origin.y { origin.y = frame.minY }
        }
        let document = (clip.documentView as? NSView)?.frame.size ?? .zero
        origin.y = max(0, min(origin.y, document.height - visible.height))
        origin.x = max(0, min(origin.x, document.width - visible.width))
        clip.scroll(to: origin)
        view.enclosingScrollView?.reflectScrolledClipView(clip)
    }
}

private struct WeakView {
    weak var view: NSView?
    init(_ view: NSView) { self.view = view }
}

/// Scrolls the scroll views of a ScrollViewReader's content.
public struct ScrollViewProxy {
    internal let targets: ScrollTargets
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        targets.scroll(to: AnyHashable(id), anchor: anchor)
    }
}

/// A view whose content can scroll its scroll views to the views it names.
@frozen public struct ScrollViewReader<Content: View>: View {
    public var content: (ScrollViewProxy) -> Content
    @inlinable public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) {
        self.content = content
    }
    public typealias Body = Never
}

extension ScrollViewReader: PrimitiveView {
    func makeNode() -> ViewNode {
        let targets: ScrollTargets
        if let context = MakeContext.current {
            let slot = context.slot(0)
            if let kept = context.object(at: slot) as? ScrollTargets {
                targets = kept
            } else {
                targets = ScrollTargets()
                context.setObject(targets, at: slot)
            }
        } else {
            targets = ScrollTargets()
        }
        let change: (inout EnvironmentValues) -> Void = { $0.scrollTargets = targets }
        let content = self.content(ScrollViewProxy(targets: targets))
        let node = MakeContext.current.map { $0.with(change) { ViewNode.make(content) } } ?? ViewNode.make(content)
        return ViewNode(kind: .environment(change), children: [node])
    }
}

// MARK: Lists

/// Rows in a column that scrolls; the user can select one when the list is
/// given a selection.
public struct List<SelectionValue: Hashable, Content: View>: View {
    internal var selection: Binding<SelectionValue?>?
    internal var content: Content
    public init(selection: Binding<SelectionValue?>?, @ViewBuilder content: () -> Content) {
        self.selection = selection
        self.content = content()
    }
    public typealias Body = Never
}

extension List where SelectionValue == Never {
    public init(@ViewBuilder content: () -> Content) {
        self.init(selection: nil, content: content)
    }
}

extension List {
    @inlinable public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(
        _ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where SelectionValue == Never, Content == ForEach<Data, ID, RowContent> {
        self.init { ForEach(data, id: id, content: rowContent) }
    }
    @inlinable public init<Data: RandomAccessCollection, RowContent: View>(
        _ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent
    ) where SelectionValue == Never, Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable {
        self.init { ForEach(data, content: rowContent) }
    }
}

extension List: PrimitiveView {
    func makeNode() -> ViewNode {
        let rows = ViewNode.makeList(content).flatMap(ViewNode.rows)
        let selection = self.selection.map { binding in
            Binding<AnyHashable?>(
                get: { binding.wrappedValue.map(AnyHashable.init) },
                set: { binding.wrappedValue = $0?.base as? SelectionValue })
        }
        let environment = MakeContext.current?.environment ?? EnvironmentValues()
        let style = environment.listStyle
        let rowNodes = rows.enumerated().map { index, row -> ViewNode in
            let id = row.id ?? AnyHashable(index)
            let selectable = selection != nil && !(row.id?.base is SectionPart)
            return .platform(ListRow(id: id, content: row.node, selection: selectable ? selection : nil, style: style))
        }
        let document = ViewNode(kind: .vstack(alignment: .leading, spacing: 0), children: rowNodes)
        return .platform(PlatformScroll(
            document: ViewNode(kind: .padding(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)), children: [document]),
            axes: .vertical, showsIndicators: true,
            background: style == .sidebar ? .windowBackgroundColor : .controlBackgroundColor))
    }
}

extension ViewNode {
    /// A list's rows: groups opened, each with its id (ForEach's) if it has one.
    static func rows(_ node: ViewNode) -> [(id: AnyHashable?, node: ViewNode)] {
        switch node.kind {
        case .group:
            return node.children.flatMap(rows)
        case .empty:
            return []
        case .identified(let id):
            return [(id, node.children.count == 1 ? node.children[0] : ViewNode(kind: .group, children: node.children))]
        default:
            return [(nil, node)]
        }
    }
}

/// A row of a list: its content padded, its background showing whether it is
/// selected; a click selects it.
internal struct ListRow: PlatformView {
    let id: AnyHashable
    let content: ViewNode
    let selection: Binding<AnyHashable?>?
    let style: ListStyleKind

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let row = ListRowView(node(environment, selected: false))
        updateView(row, environment)
        return row
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let row = view as? ListRowView else { return }
        let selected = selection?.wrappedValue == id
        row.selected = selected
        row.node = node(environment, selected: selected)
        if let selection {
            let id = self.id
            row.clicks = (1, { selection.wrappedValue = id })
        } else {
            row.clicks = nil
        }
        // Registered once it is in a window: the rows made to measure the
        // list are not, and go away.
        row.target = environment.scrollTargets.map { ($0, id) }
    }

    private func node(_ environment: EnvironmentValues, selected: Bool) -> ViewNode {
        let padded = ViewNode(kind: .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)), children: [content])
        let full = ViewNode(kind: .flexFrame(minWidth: nil, idealWidth: nil, maxWidth: .infinity,
                                             minHeight: nil, idealHeight: nil, maxHeight: nil,
                                             alignment: .leading), children: [padded])
        guard selected else { return full.within(environment) }
        var inner = environment
        inner.foregroundColor = Color(nsColor: .alternateSelectedControlTextColor)
        return full.within(inner)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        guard let row = view as? NodeHostView else { return .zero }
        let size = row.size(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? size.width, height: size.height)
    }
}

internal final class ListRowView: NodeHostView {
    var selected = false {
        didSet { if selected != oldValue { needsDisplay = true } }
    }
    /// The reader that can scroll to the row, and the row's id.
    var target: (ScrollTargets, AnyHashable)? {
        didSet { register() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        register()
    }

    private func register() {
        guard window != nil, let (targets, id) = target else { return }
        targets.register(id, self)
    }
    override func draw(_ dirtyRect: NSRect) {
        guard selected else { return }
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 0), xRadius: 4, yRadius: 4).fill()
    }
}

/// How a list looks.
public protocol ListStyle {}

/// A list in a window's sidebar.
public struct SidebarListStyle: ListStyle {
    public init() {}
}

/// A list without decoration.
public struct PlainListStyle: ListStyle {
    public init() {}
}

/// The platform's default list.
public struct DefaultListStyle: ListStyle {
    public init() {}
}

/// A list whose rows have alternating backgrounds.
public struct InsetListStyle: ListStyle {
    public init() {}
}

extension ListStyle where Self == SidebarListStyle {
    public static var sidebar: SidebarListStyle { SidebarListStyle() }
}

extension ListStyle where Self == PlainListStyle {
    public static var plain: PlainListStyle { PlainListStyle() }
}

extension ListStyle where Self == InsetListStyle {
    public static var inset: InsetListStyle { InsetListStyle() }
}

internal enum ListStyleKind {
    case automatic, sidebar, plain, inset
}

extension View {
    public func listStyle<S: ListStyle>(_ style: S) -> some View {
        let kind: ListStyleKind
        switch style {
        case is SidebarListStyle: kind = .sidebar
        case is PlainListStyle: kind = .plain
        case is InsetListStyle: kind = .inset
        default: kind = .automatic
        }
        return environment(\.listStyle, kind)
    }

    /// Whether the scroll views in the view draw their background.
    public func scrollContentBackground(_ visibility: Visibility) -> some View {
        environment(\.scrollContentBackground, visibility)
    }
}

// MARK: Split views

/// Views one above another with dividers the user can drag between them.
public struct VSplitView<Content: View>: View {
    internal var content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public typealias Body = Never
}

/// Views side by side with dividers the user can drag between them.
public struct HSplitView<Content: View>: View {
    internal var content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public typealias Body = Never
}

extension VSplitView: PrimitiveView {
    func makeNode() -> ViewNode { .platform(PlatformSplit(panes: ViewNode.makeList(content), vertical: false)) }
}

extension HSplitView: PrimitiveView {
    func makeNode() -> ViewNode { .platform(PlatformSplit(panes: ViewNode.makeList(content), vertical: true)) }
}

internal struct PlatformSplit: PlatformView {
    let panes: [ViewNode]
    /// NSSplitView's sense: vertical dividers, panes side by side.
    let vertical: Bool

    func makeView(_ environment: EnvironmentValues) -> NSView {
        let split = NSSplitView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        split.isVertical = vertical
        split.dividerStyle = .thin
        updateView(split, environment)
        return split
    }

    func updateView(_ view: NSView, _ environment: EnvironmentValues) {
        guard let split = view as? NSSplitView else { return }
        while split.subviews.count > panes.count { split.subviews.last?.removeFromSuperview() }
        for (index, pane) in panes.enumerated() {
            if index < split.subviews.count, let host = split.subviews[index] as? NodeHostView {
                host.node = pane.within(environment)
            } else {
                split.addSubview(NodeHostView(pane.within(environment)))
            }
        }
        split.adjustSubviews()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, view: NSView, horizontal: Bool) -> CGSize {
        guard let split = view as? NSSplitView else { return .zero }
        let sizes = split.subviews.compactMap { ($0 as? NodeHostView)?.size(.unspecified) }
        let dividers = CGFloat(max(0, sizes.count - 1)) * split.dividerThickness
        let ideal = vertical
            ? CGSize(width: sizes.map(\.width).reduce(0, +) + dividers, height: sizes.map(\.height).max() ?? 0)
            : CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(0, +) + dividers)
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal.width,
                      height: proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? ideal.height)
    }
}

// MARK: Depth stacks

/// The layout of views over one another.
@frozen public struct _ZStackLayout: _VariadicView_UnaryViewRoot {
    public var alignment: Alignment
    @inlinable public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }
}

extension _ZStackLayout: PrimitiveRoot {
    func makeNode(children: [ViewNode]) -> ViewNode {
        ViewNode(kind: .zstack(alignment: alignment), children: children)
    }
}

/// Views over one another, the first at the back.
@frozen public struct ZStack<Content: View>: View {
    @usableFromInline internal var _tree: _VariadicView.Tree<_ZStackLayout, Content>
    @inlinable public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) {
        _tree = .init(root: _ZStackLayout(alignment: alignment), content: content())
    }
    public typealias Body = Never
}

extension ZStack: PrimitiveView {
    func makeNode() -> ViewNode { _tree.makeNode() }
}
