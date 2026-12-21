// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit
@_spi(Backends) @_implementationOnly import MinkarViewEngine
@_implementationOnly import MinkarViewEngineAppKit

/// Where MinkarViewEngine lays out and draws a node tree in a host view.
///
/// A host's node tree becomes the engine's views (EngineView), which a
/// view graph of the engine keeps for the host: on each render the graph
/// compares the new views with the last ones, lays them out in the host's
/// size and updates the AppKit views under the host. The public layer
/// keeps the state; the engine only lays out and draws.
internal enum Engine {
    /// The engine's side of each host.
    @MainActor private static var renderers: [ObjectIdentifier: Renderer] = [:]

    @MainActor static func render(_ node: ViewNode, in host: NSView) {
        let renderer: Renderer
        if let existing = renderers[ObjectIdentifier(host)], existing.host === host {
            renderer = existing
        } else {
            renderer = Renderer(host: host, root: EngineView(node: node, environment: EnvironmentValues()))
            renderers[ObjectIdentifier(host)] = renderer
            pruneRenderers()
        }
        renderer.update(EngineView(node: node, environment: EnvironmentValues()))
    }

    /// The size the tree takes when offered proposed (nil: its ideal size).
    @MainActor static func size(of node: ViewNode, proposed: CGSize?) -> CGSize {
        let backend = AppKitBackend()
        var environment = MinkarViewEngine.EnvironmentValues(backend: backend)
        environment.window = measuringWindow
        let graph = ViewGraph(
            for: EngineView(node: node, environment: EnvironmentValues()),
            backend: backend,
            environment: environment)
        let proposal = proposed.map { ProposedViewSize(Double($0.width), Double($0.height)) }
            ?? ProposedViewSize.unspecified
        let result = graph.computeLayout(proposedSize: proposal, environment: environment)
        return CGSize(width: result.size.width, height: result.size.height)
    }

    /// The engine lays out only views that are in a window; a tree measured
    /// before it is shown is laid out as if in this one, never ordered in.
    @MainActor private static let measuringWindow = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
        styleMask: [.borderless], backing: .buffered, defer: true)

    nonisolated(unsafe) private static var warned: Set<String> = []

    /// Says once that something is not done yet (Minkar's noisy stubs).
    static func warnOnce(_ what: String) {
        if warned.insert(what).inserted {
            NSLog("SwiftUI: %@ (not implemented yet, noisy stub)", what)
        }
    }

    /// Hosts that went away leave their renderers behind until here.
    @MainActor private static func pruneRenderers() {
        renderers = renderers.filter { $0.value.host != nil }
    }
}

/// A host's view graph and the AppKit view it draws in.
@MainActor private final class Renderer {
    weak var host: NSView?
    let backend = AppKitBackend()
    let graph: ViewGraph<EngineView>
    let environment: MinkarViewEngine.EnvironmentValues
    let rootWidget: NSView

    init(host: NSView, root: EngineView) {
        self.host = host
        environment = MinkarViewEngine.EnvironmentValues(backend: backend)
        graph = ViewGraph(for: root, backend: backend, environment: environment)
        rootWidget = graph.rootNode.concreteNode(for: AppKitBackend.self).widget
        // The backend places its views with constraints; the root is placed
        // by its frame, in the host's coordinates (see update).
        rootWidget.translatesAutoresizingMaskIntoConstraints = true
        host.addSubview(rootWidget)
    }

    /// Lays the tree out in the host's size. A host that is not in a window
    /// yet is laid out when it moves into one (viewDidMoveToWindow): the
    /// engine's layout needs the window (its scale factor, its alerts).
    /// The backend's window actions (alerts, sheets, dismissing) cast it to
    /// its own NSCustomWindow: before the public layer routes them, the
    /// backend takes any NSWindow.
    func update(_ root: EngineView) {
        guard let host, let window = host.window else { return }
        var environment = self.environment
        environment.window = window
        let proposal = ProposedViewSize(Double(host.bounds.width), Double(host.bounds.height))
        let result = graph.computeLayout(with: root, proposedSize: proposal, environment: environment)
        graph.commit()
        // A tree smaller than its host is centered in it, as documented for
        // NSHostingView; one larger starts at the host's top leading corner.
        let size = CGSize(width: result.size.width, height: result.size.height)
        let x = max(0, ((host.bounds.width - size.width) / 2).rounded(.down))
        let y = max(0, ((host.bounds.height - size.height) / 2).rounded(.down))
        rootWidget.frame = NSRect(
            x: x, y: host.isFlipped ? y : host.bounds.height - y - size.height,
            width: size.width, height: size.height)
    }
}

/// A node tree as the engine's views. The public environment (font,
/// foreground color) is applied while the tree is translated, so that the
/// shapes' colors and the texts' fonts are resolved as the public layer
/// defines them.
private struct EngineView: MinkarViewEngine.View {
    let node: ViewNode
    let environment: EnvironmentValues

    var body: some MinkarViewEngine.View {
        MinkarViewEngine.Group { Self.translate(node, environment) }
    }

    static func translate(_ node: ViewNode, _ environment: EnvironmentValues) -> MinkarViewEngine.AnyView {
        let children = node.children
        switch node.kind {
        case .empty:
            return MinkarViewEngine.AnyView(MinkarViewEngine.EmptyView())
        case .group:
            return MinkarViewEngine.AnyView(MinkarViewEngine.Group {
                list(children, environment)
            })
        case .text(let string):
            var text = MinkarViewEngine.AnyView(MinkarViewEngine.Text(string))
            if let font = environment.font {
                text = MinkarViewEngine.AnyView(text.font(engineFont(font.nsFont)))
            }
            if let color = environment.foregroundColor {
                text = MinkarViewEngine.AnyView(text.foregroundColor(engineColor(color.nsColor)))
            }
            return text
        case .fill(let color):
            return MinkarViewEngine.AnyView(engineColor(color))
        case .spacer(let minLength):
            return MinkarViewEngine.AnyView(MinkarViewEngine.Spacer(minLength: minLength.map { Int($0.rounded()) }))
        case .vstack(let alignment, let spacing):
            return MinkarViewEngine.AnyView(MinkarViewEngine.VStack(
                alignment: horizontal(alignment), spacing: spacing.map { Int($0.rounded()) }
            ) {
                list(children, environment)
            })
        case .hstack(let alignment, let spacing):
            return MinkarViewEngine.AnyView(MinkarViewEngine.HStack(
                alignment: vertical(alignment), spacing: spacing.map { Int($0.rounded()) }
            ) {
                list(children, environment)
            })
        case .padding(let insets):
            return MinkarViewEngine.AnyView(single(children, environment).padding(MinkarViewEngine.EdgeInsets(
                top: Int(insets.top.rounded()), bottom: Int(insets.bottom.rounded()),
                leading: Int(insets.leading.rounded()), trailing: Int(insets.trailing.rounded()))))
        case .frame(let width, let height, let alignment):
            return MinkarViewEngine.AnyView(single(children, environment).frame(
                width: width.map(Double.init), height: height.map(Double.init),
                alignment: engineAlignment(alignment)))
        case .layered(let alignment, let mainIndex):
            // The main child sizes the stack; the ones before it are drawn
            // behind it, the ones after it in front.
            guard children.indices.contains(mainIndex) else {
                return MinkarViewEngine.AnyView(MinkarViewEngine.ZStack(alignment: engineAlignment(alignment)) {
                    list(children, environment)
                })
            }
            let behind = Array(children[..<mainIndex])
            let front = Array(children[(mainIndex + 1)...])
            var view = translate(children[mainIndex], environment)
            if !behind.isEmpty {
                view = MinkarViewEngine.AnyView(view.background(alignment: engineAlignment(alignment)) {
                    list(behind, environment)
                })
            }
            if !front.isEmpty {
                view = MinkarViewEngine.AnyView(view.overlay(alignment: engineAlignment(alignment)) {
                    list(front, environment)
                })
            }
            return view
        case .environment(let change):
            var inner = environment
            change(&inner)
            return single(children, inner)
        case .clip:
            // The engine clips a view to its frame only: the clip path's own
            // outline is not applied yet (noisy, once).
            Engine.warnOnce("clipShape and clipped draw without their path's outline")
            return single(children, environment)
        case .shape(let path, let fill, let stroke):
            let shape = PathShape(make: path)
            if let stroke {
                return MinkarViewEngine.AnyView(shape.stroke(
                    engineColor(stroke.0(environment)), style: engineStroke(stroke.1)))
            }
            let text: NSColor = .textColor
            let color = fill?(environment) ?? environment.foregroundColor?.nsColor ?? text
            return MinkarViewEngine.AnyView(shape.fill(engineColor(color)))
        case .geometry(let content):
            return MinkarViewEngine.AnyView(MinkarViewEngine.GeometryReader { proxy in
                translate(content(CGSize(width: proxy.size.width, height: proxy.size.height)), environment)
            })
        }
    }

    /// Children in a stack: each translated, in order.
    static func list(_ children: [ViewNode], _ environment: EnvironmentValues) -> some MinkarViewEngine.View {
        MinkarViewEngine.ForEach(Array(children.indices), id: \.self) { index in
            translate(children[index], environment)
        }
    }

    /// A modifier's content: its one child, or its children in a group.
    static func single(_ children: [ViewNode], _ environment: EnvironmentValues) -> MinkarViewEngine.AnyView {
        if children.count == 1 { return translate(children[0], environment) }
        return MinkarViewEngine.AnyView(MinkarViewEngine.Group { list(children, environment) })
    }
}

/// A public layer's shape (a path made for a rectangle) as the engine's.
private struct PathShape: MinkarViewEngine.Shape, @unchecked Sendable {
    let make: (CGRect) -> Path

    func path(in bounds: MinkarViewEngine.Path.Rect) -> MinkarViewEngine.Path {
        let rect = CGRect(x: bounds.origin.x, y: bounds.origin.y, width: bounds.size.x, height: bounds.size.y)
        return enginePath(make(rect).cgPath)
    }
}

/// A CGPath as the engine's path. The engine's paths have no close
/// element: a closed subpath gets a line back to its start.
private func enginePath(_ cgPath: CGPath) -> MinkarViewEngine.Path {
    final class Builder {
        var path = MinkarViewEngine.Path()
        var start = SIMD2<Double>(0, 0)
    }
    let builder = Builder()
    withExtendedLifetime(builder) {
        CGPathApply(cgPath, Unmanaged.passUnretained(builder).toOpaque()) { info, pointer in
            let builder = Unmanaged<Builder>.fromOpaque(info!).takeUnretainedValue()
            let element = pointer.pointee
            func point(_ i: Int) -> SIMD2<Double> {
                SIMD2(Double(element.points[i].x), Double(element.points[i].y))
            }
            switch element.type {
            case kCGPathElementMoveToPoint:
                builder.start = point(0)
                builder.path = builder.path.move(to: builder.start)
            case kCGPathElementAddLineToPoint:
                builder.path = builder.path.addLine(to: point(0))
            case kCGPathElementAddQuadCurveToPoint:
                builder.path = builder.path.addQuadCurve(control: point(0), to: point(1))
            case kCGPathElementAddCurveToPoint:
                builder.path = builder.path.addCubicCurve(control1: point(0), control2: point(1), to: point(2))
            case kCGPathElementCloseSubpath:
                builder.path = builder.path.addLine(to: builder.start)
            default:
                break
            }
        }
    }
    return builder.path.fillRule(.winding)
}

private func engineColor(_ color: NSColor) -> MinkarViewEngine.Color {
    let black: NSColor = .black
    let rgb: NSColor = color.usingColorSpace(.sRGB) ?? color.usingColorSpace(.deviceRGB) ?? black
    return MinkarViewEngine.Color(
        red: Double(rgb.redComponent), green: Double(rgb.greenComponent),
        blue: Double(rgb.blueComponent), opacity: Double(rgb.alphaComponent))
}

private func engineFont(_ font: NSFont) -> MinkarViewEngine.Font {
    let bold = NSFontManager.shared.traits(of: font).contains(.boldFontMask)
    return .system(size: Double(font.pointSize), weight: bold ? .bold : nil)
}

private func engineStroke(_ style: StrokeStyle) -> MinkarViewEngine.StrokeStyle {
    let cap: MinkarViewEngine.StrokeCap
    switch style.lineCap {
    case .round: cap = .round
    case .square: cap = .square
    default: cap = .butt
    }
    let join: MinkarViewEngine.StrokeJoin
    switch style.lineJoin {
    case .round: join = .round
    case .bevel: join = .bevel
    default: join = .miter(limit: Double(style.miterLimit))
    }
    return MinkarViewEngine.StrokeStyle(width: Double(style.lineWidth), cap: cap, join: join)
}

private func horizontal(_ alignment: HorizontalAlignment) -> MinkarViewEngine.HorizontalAlignment {
    switch alignment {
    case .leading: return .leading
    case .trailing: return .trailing
    default: return .center
    }
}

private func vertical(_ alignment: VerticalAlignment) -> MinkarViewEngine.VerticalAlignment {
    switch alignment {
    case .top: return .top
    case .bottom: return .bottom
    default: return .center
    }
}

private func engineAlignment(_ alignment: Alignment) -> MinkarViewEngine.Alignment {
    MinkarViewEngine.Alignment(horizontal: horizontal(alignment.horizontal), vertical: vertical(alignment.vertical))
}
