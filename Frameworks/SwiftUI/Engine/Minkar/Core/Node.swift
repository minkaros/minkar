// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

/// What SwiftUI.framework's public layer hands the engine: a tree of nodes,
/// each one a kind of view the engine lays out and draws. The engine's own
/// layout (LayoutSystem) places the stacks; the rest is placed here.
@_spi(Backends) public struct Node: TypeSafeView {
    public enum Kind {
        case empty
        /// Its children in a stack of the enclosing stack's orientation, or
        /// vertical at the root.
        case group
        case text(String, font: Font?, color: Color?)
        case fill(Color)
        case spacer(minLength: Double?)
        case stack(Orientation, alignment: StackAlignment, spacing: Int?)
        case padding(top: Int, bottom: Int, leading: Int, trailing: Int)
        case frame(width: Double?, height: Double?, alignment: Alignment)
        /// The child at `main` sizes it; the ones before it are drawn behind
        /// it and the ones after it in front, each offered the main child's
        /// size and placed by `alignment`.
        case layered(alignment: Alignment, main: Int)
        case shape(
            path: @MainActor (Path.Rect) -> Path, fill: Color?, stroke: Color?,
            style: StrokeStyle?)
        /// Its one child is made when the node is offered a size.
        case geometry(@MainActor (ViewSize) -> Node)
        /// A view of the platform's own (an NSView), made, updated and
        /// measured by its content; it has no children.
        case platform(any PlatformContent)
        /// Its children over one another, the stack as large as the largest
        /// of them, each placed by `alignment`.
        case zstack(alignment: Alignment)
        /// Its one child in a frame whose size is kept between a minimum and a
        /// maximum, each optional, as documented for frame(minWidth:...).
        case flexFrame(FlexFrame)

        /// Nodes of different tags need different widgets.
        var tag: Int {
            switch self {
            case .empty: 0
            case .group: 1
            case .text: 2
            case .fill: 3
            case .spacer: 4
            case .stack: 5
            case .padding: 6
            case .frame: 7
            case .layered: 8
            case .shape: 9
            case .geometry: 10
            case .zstack: 11
            case .flexFrame: 12
            // Each type of platform view needs its own widget.
            case .platform(let content): 1000 &+ (content.typeTag & 0x3fff_ffff_ffff_ffff)
            }
        }
    }

    public var kind: Kind
    public var children: [Node]

    public init(_ kind: Kind, children: [Node] = []) {
        self.kind = kind
        self.children = children
    }

    /// The stacks' spacing when none is given (SwiftCrossUI's, no source cited).
    static let defaultSpacing = 10
    /// A spacer's and a geometry reader's length when none is proposed
    /// (SwiftCrossUI's, no source cited).
    static let idealSpacerLength = 8.0
    static let idealLength = 10.0

    public var body: NoContent { NoContent() }

    func children<Backend: BaseAppBackend>(
        backend: Backend,
        snapshots: [ViewGraphSnapshotter.NodeSnapshot]?,
        environment: EnvironmentValues
    ) -> NodeChildren {
        let storage = NodeChildren()
        if case .geometry = kind { return storage }
        storage.nodes = children.map {
            AnyViewGraphNode(for: $0, backend: backend, environment: environment)
        }
        storage.tags = children.map(\.kind.tag)
        return storage
    }

    func asWidget<Backend: BaseAppBackend>(_ children: NodeChildren, backend: Backend) -> Backend.Widget {
        switch kind {
        case .text:
            return backend.createTextView()
        case .fill(let color):
            return color.asWidget(backend: backend)
        case .shape:
            guard let paths = backend as? any BaseAppBackend & BackendFeatures.Paths else {
                fatalError("'\(Backend.self)' does not implement 'BackendFeatures.Paths'")
            }
            return Self.makePathWidget(paths, children) as! Backend.Widget
        case .platform(let content):
            return content.makeWidget() as! Backend.Widget
        default:
            let container = backend.createContainer()
            for (index, widget) in children.widgets(for: backend).enumerated() {
                backend.insert(widget, into: container, at: index)
            }
            return container
        }
    }

    private static func makePathWidget<B: BaseAppBackend & BackendFeatures.Paths>(
        _ backend: B, _ storage: NodeChildren
    ) -> B.Widget {
        storage.backendPath = backend.createPath()
        storage.oldPath = nil
        return backend.createPathWidget()
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget,
        children storage: NodeChildren,
        proposedSize: ProposedViewSize,
        environment: EnvironmentValues,
        backend: Backend
    ) -> ViewLayoutResult {
        if case .geometry = kind {} else {
            storage.update(to: children, in: widget, backend: backend, environment: environment)
        }
        switch kind {
        case .empty:
            return ViewLayoutResult(size: .zero, preferences: .default)
        case .text(let string, let font, let color):
            let environment = Self.textEnvironment(environment, font: font, color: color)
            backend.updateTextView(widget, content: string, environment: environment)
            // Text is never proposed zero or infinity: an infinite proposal is
            // none, and zero is one point, so a line keeps its height.
            func dimension(_ value: Double?) -> Int? {
                value.flatMap { $0 == .infinity ? nil : $0 }.map(LayoutSystem.roundSize).map { max(1, $0) }
            }
            var size = backend.size(
                of: string, whenDisplayedIn: widget,
                proposedWidth: dimension(proposedSize.width),
                proposedHeight: dimension(proposedSize.height),
                environment: environment)
            if proposedSize.width == 0 && size.x == 1 { size.x = 0 }
            return .leafView(size: ViewSize(size))
        case .fill(let color):
            return color.computeLayout(
                widget, proposedSize: proposedSize, environment: environment, backend: backend)
        case .spacer(let minLength):
            var size = ViewSize.zero
            if environment.usesZStackLayout {
                size = proposedSize.replacingUnspecifiedDimensions(
                    by: ViewSize(Self.idealSpacerLength, Self.idealSpacerLength))
            } else {
                let axis = environment.layoutOrientation
                size[component: axis] = max(minLength ?? 0, proposedSize[component: axis] ?? Self.idealSpacerLength)
            }
            return ViewLayoutResult(
                size: size, participateInStackLayoutsWhenEmpty: true,
                preferences: PreferenceValues.default.with(\.layoutPriority, -Double.infinity))
        case .group, .stack:
            var cache = storage.stackLayoutCache
            let result = LayoutSystem.computeStackLayout(
                container: widget, children: storage.layoutable(children),
                cache: &cache, proposedSize: proposedSize,
                environment: stackEnvironment(environment), backend: backend,
                inheritStackLayoutParticipation: isGroup)
            storage.stackLayoutCache = cache
            return result
        case .padding(let top, let bottom, let leading, let trailing):
            let horizontal = Double(leading + trailing)
            let vertical = Double(top + bottom)
            var proposal = proposedSize
            proposal.width = proposedSize.width.map { max($0 - horizontal, 0) }
            proposal.height = proposedSize.height.map { max($0 - vertical, 0) }
            let child = storage.layout(0, children, proposal, environment)
            return ViewLayoutResult(
                size: ViewSize(child.size.width + horizontal, child.size.height + vertical),
                childResults: [child])
        case .frame(let width, let height, _):
            let child = storage.layout(
                0, children, ProposedViewSize(width ?? proposedSize.width, height ?? proposedSize.height),
                environment)
            return ViewLayoutResult(
                size: ViewSize(width ?? child.size.width, height ?? child.size.height),
                childResults: [child])
        case .layered(_, let main):
            guard storage.nodes.indices.contains(main) else {
                return ViewLayoutResult(size: .zero, preferences: .default)
            }
            let mainResult = storage.layout(main, children, proposedSize, environment)
            var results: [ViewLayoutResult] = []
            var size = mainResult.size
            for index in storage.nodes.indices {
                let result = index == main
                    ? mainResult
                    : storage.layout(index, children, ProposedViewSize(mainResult.size), environment)
                if index != main {
                    size.width = max(size.width, result.size.width)
                    size.height = max(size.height, result.size.height)
                }
                results.append(result)
            }
            // A layer behind or in front does not make the main child larger.
            return ViewLayoutResult(size: mainResult.size, childResults: results)
        case .shape:
            return .leafView(size: proposedSize.replacingUnspecifiedDimensions(
                by: ViewSize(Self.idealLength, Self.idealLength)))
        case .platform(let content):
            content.update(widget as AnyObject)
            return .leafView(size: content.size(
                of: widget as AnyObject, proposal: proposedSize,
                horizontal: environment.layoutOrientation == .horizontal))
        case .zstack:
            var size = ViewSize.zero
            var results: [ViewLayoutResult] = []
            for index in storage.nodes.indices {
                let result = storage.layout(index, children, proposedSize, environment.with(\.usesZStackLayout, true))
                size.width = max(size.width, result.size.width)
                size.height = max(size.height, result.size.height)
                results.append(result)
            }
            return ViewLayoutResult(size: size, childResults: results)
        case .flexFrame(let frame):
            guard !storage.nodes.isEmpty else { return ViewLayoutResult(size: .zero, preferences: .default) }
            let width = proposedSize.width ?? frame.idealWidth
            let height = proposedSize.height ?? frame.idealHeight
            let child = storage.layout(
                0, children,
                ProposedViewSize(
                    width.map { FlexFrame.clamp($0, frame.minWidth, frame.maxWidth) },
                    height.map { FlexFrame.clamp($0, frame.minHeight, frame.maxHeight) }),
                environment)
            return ViewLayoutResult(
                size: ViewSize(
                    FlexFrame.size(child: child.size.width, proposal: width, min: frame.minWidth, max: frame.maxWidth),
                    FlexFrame.size(child: child.size.height, proposal: height, min: frame.minHeight, max: frame.maxHeight)),
                childResults: [child])
        case .geometry(let content):
            let size = proposedSize.replacingUnspecifiedDimensions(by: ViewSize(Self.idealLength, Self.idealLength))
            let child = content(size)
            storage.update(to: [child], in: widget, backend: backend, environment: environment)
            let result = storage.layout(
                0, [child], ProposedViewSize(size), environment.with(\.layoutAlignment, .leading))
            return ViewLayoutResult(size: size, childResults: [result])
        }
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget,
        children storage: NodeChildren,
        layout: ViewLayoutResult,
        environment: EnvironmentValues,
        backend: Backend
    ) {
        let size = layout.size.vector
        switch kind {
        case .empty, .spacer:
            return
        case .text:
            backend.setSize(of: widget, to: size)
        case .fill(let color):
            color.commit(widget, layout: layout, environment: environment, backend: backend)
        case .group, .stack:
            var cache = storage.stackLayoutCache
            LayoutSystem.commitStackLayout(
                container: widget, children: storage.layoutable(children), cache: &cache,
                layout: layout, environment: stackEnvironment(environment), backend: backend)
            storage.stackLayoutCache = cache
        case .padding(let top, _, let leading, _):
            _ = storage.nodes.first?.commit()
            backend.setSize(of: widget, to: size)
            if !storage.nodes.isEmpty {
                backend.setPosition(ofChildAt: 0, in: widget, to: SIMD2(leading, top))
            }
        case .frame(_, _, let alignment):
            backend.setSize(of: widget, to: size)
            if let child = storage.nodes.first?.commit() {
                backend.setPosition(
                    ofChildAt: 0, in: widget, to: alignment.position(ofChild: child.size.vector, in: size))
            }
        case .layered(let alignment, _):
            for (index, node) in storage.nodes.enumerated() {
                let child = node.commit().size.vector
                backend.setPosition(
                    ofChildAt: index, in: widget, to: alignment.position(ofChild: child, in: size))
            }
            backend.setSize(of: widget, to: size)
        case .shape(let makePath, let fill, let stroke, let style):
            guard let paths = backend as? any BaseAppBackend & BackendFeatures.Paths else {
                fatalError("'\(Backend.self)' does not implement 'BackendFeatures.Paths'")
            }
            Self.drawPath(
                paths, widget, storage, layout: layout, environment: environment,
                path: makePath, fill: fill, stroke: stroke, style: style)
        case .geometry:
            _ = storage.nodes.first?.commit()
            if !storage.nodes.isEmpty {
                backend.setPosition(ofChildAt: 0, in: widget, to: .zero)
            }
            backend.setSize(of: widget, to: size)
        case .platform:
            backend.setSize(of: widget, to: size)
        case .zstack(let alignment):
            for (index, node) in storage.nodes.enumerated() {
                let child = node.commit().size.vector
                backend.setPosition(
                    ofChildAt: index, in: widget, to: alignment.position(ofChild: child, in: size))
            }
            backend.setSize(of: widget, to: size)
        case .flexFrame(let frame):
            backend.setSize(of: widget, to: size)
            if let child = storage.nodes.first?.commit() {
                backend.setPosition(
                    ofChildAt: 0, in: widget, to: frame.alignment.position(ofChild: child.size.vector, in: size))
            }
        }
    }

    private static func drawPath<B: BaseAppBackend & BackendFeatures.Paths, W>(
        _ backend: B, _ widget: W, _ storage: NodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, path makePath: @MainActor (Path.Rect) -> Path,
        fill: Color?, stroke: Color?, style: StrokeStyle?
    ) {
        let widget = widget as! B.Widget
        let bounds = Path.Rect(x: 0, y: 0, width: layout.size.width, height: layout.size.height)
        let path = makePath(bounds)
        let pointsChanged = storage.oldPath?.actions != path.actions
        storage.oldPath = path
        let backendPath = storage.backendPath as! B.Path
        backend.updatePath(
            backendPath, path, bounds: bounds, pointsChanged: pointsChanged, environment: environment)
        backend.setSize(of: widget, to: layout.size.vector)
        backend.renderPath(
            backendPath, container: widget,
            strokeColor: (stroke ?? .clear).resolve(in: environment),
            fillColor: (fill ?? .clear).resolve(in: environment),
            overrideStrokeStyle: style)
    }

    private var isGroup: Bool {
        if case .group = kind { return true }
        return false
    }

    private func stackEnvironment(_ environment: EnvironmentValues) -> EnvironmentValues {
        guard case .stack(let orientation, let alignment, let spacing) = kind else {
            return environment
        }
        return environment
            .with(\.layoutOrientation, orientation)
            .with(\.layoutAlignment, alignment)
            .with(\.layoutSpacing, spacing ?? Self.defaultSpacing)
            .with(\.usesZStackLayout, false)
    }

    private static func textEnvironment(
        _ environment: EnvironmentValues, font: Font?, color: Color?
    ) -> EnvironmentValues {
        var environment = environment
        if let font { environment = environment.with(\.font, font) }
        if let color { environment = environment.with(\.foregroundColor, color) }
        return environment
    }
}

/// A node's view-graph children, kept from one update to the next: a child
/// whose kind is unchanged keeps its node and widget, any other is made anew.
@_spi(Backends) public final class NodeChildren: ViewGraphNodeChildren {
    var nodes: [AnyViewGraphNode<Node>] = []
    var tags: [Int] = []
    var stackLayoutCache = StackLayoutCache.initial
    var backendPath: Any?
    var oldPath: Path?
    /// The platform contents last given, to dismantle their views when they go.
    var platforms: [(any PlatformContent)?] = []

    public var widgets: [AnyWidget] { nodes.map(\.widget) }
    public var erasedNodes: [ErasedViewGraphNode] { nodes.map(ErasedViewGraphNode.init(wrapping:)) }

    @MainActor func update<Backend: BaseAppBackend>(
        to children: [Node], in container: Backend.Widget, backend: Backend,
        environment: EnvironmentValues
    ) {
        let newTags = children.map(\.kind.tag)
        defer {
            platforms = children.map {
                if case .platform(let content) = $0.kind { return content }
                return nil
            }
        }
        guard newTags != tags else { return }
        stackLayoutCache = .initial
        while nodes.count > children.count {
            dismantle(nodes.count - 1)
            nodes.removeLast()
            tags.removeLast()
            backend.remove(childAt: nodes.count, from: container)
        }
        for (index, child) in children.enumerated() {
            if index < nodes.count, tags[index] == newTags[index] { continue }
            let node = AnyViewGraphNode(for: child, backend: backend, environment: environment)
            if index < nodes.count {
                dismantle(index)
                backend.remove(childAt: index, from: container)
                nodes[index] = node
                tags[index] = newTags[index]
            } else {
                nodes.append(node)
                tags.append(newTags[index])
            }
            backend.insert(node.widget.into(), into: container, at: index)
        }
    }

    /// A platform view that leaves the tree is dismantled by its content.
    @MainActor private func dismantle(_ index: Int) {
        guard platforms.indices.contains(index), let content = platforms[index] else { return }
        let widget: AnyObject = nodes[index].widget.into()
        content.dismantle(widget)
    }

    @MainActor func layout(
        _ index: Int, _ children: [Node], _ proposal: ProposedViewSize, _ environment: EnvironmentValues
    ) -> ViewLayoutResult {
        nodes[index].computeLayout(
            with: children.indices.contains(index) ? children[index] : nil,
            proposedSize: proposal, environment: environment)
    }

    @MainActor func layoutable(_ children: [Node]) -> [LayoutSystem.LayoutableChild] {
        nodes.enumerated().map { index, node in
            let child = children.indices.contains(index) ? children[index] : nil
            return LayoutSystem.LayoutableChild(
                computeLayout: { proposal, environment in
                    node.computeLayout(with: child, proposedSize: proposal, environment: environment)
                },
                commit: { node.commit() })
        }
    }
}

/// The body of a view that has none: the engine never asks for it.
@_spi(Backends) public struct NoContent: View {
    public var body: NoContent { fatalError("NoContent has no body") }

    public func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?,
        environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        NodeChildren()
    }

    public func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        backend.createContainer()
    }

    public func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize, environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        ViewLayoutResult(size: .zero, preferences: .default)
    }

    public func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend
    ) {}
}

/// What a platform node shows: a view of the platform's own, which the
/// content makes once, updates on every layout and measures.
@_spi(Backends) @MainActor public protocol PlatformContent {
    /// Equal for contents that may share a view (the same type of view).
    nonisolated var typeTag: Int { get }
    func makeWidget() -> AnyObject
    func update(_ widget: AnyObject)
    /// Its size for a proposal; `horizontal` when it is in a horizontal stack.
    func size(of widget: AnyObject, proposal: ProposedViewSize, horizontal: Bool) -> ViewSize
    func dismantle(_ widget: AnyObject)
}

/// A frame with optional minimum, ideal and maximum sizes.
@_spi(Backends) public struct FlexFrame {
    public var minWidth: Double?, idealWidth: Double?, maxWidth: Double?
    public var minHeight: Double?, idealHeight: Double?, maxHeight: Double?
    public var alignment: Alignment

    public init(
        minWidth: Double?, idealWidth: Double?, maxWidth: Double?,
        minHeight: Double?, idealHeight: Double?, maxHeight: Double?, alignment: Alignment
    ) {
        self.minWidth = minWidth; self.idealWidth = idealWidth; self.maxWidth = maxWidth
        self.minHeight = minHeight; self.idealHeight = idealHeight; self.maxHeight = maxHeight
        self.alignment = alignment
    }

    static func clamp(_ value: Double, _ low: Double?, _ high: Double?) -> Double {
        var value = value
        if let high { value = min(value, high) }
        if let low { value = max(value, low) }
        return value
    }

    /// The frame's length in one dimension: the child's when neither bound
    /// is given; otherwise the proposal (the child's length when there is
    /// none) kept between the bounds, a missing bound being the child's.
    static func size(child: Double, proposal: Double?, min low: Double?, max high: Double?) -> Double {
        if low == nil && high == nil { return child }
        let lower = low ?? Swift.min(child, high ?? child)
        let upper = Swift.max(high ?? child, lower)
        let value = proposal ?? child
        return Swift.min(Swift.max(value, lower), upper)
    }
}
