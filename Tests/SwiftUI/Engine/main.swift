// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The engine's tests without a screen (Docs/SwiftUI.md, SU2): MinkarViewEngine
// laid out on DummyBackend, which measures a text as 2/3 of the font's point
// size per character by the font's line height. The views are the engine's
// own nodes (Engine/Minkar/Core/Node.swift, SU2 step 4). One line per
// check, "ok: ..." or "FAIL: ...", then "failures N"; the exit status is the
// number of failures. Built into /usr/local/tests/swiftui-engine-tests by
// Frameworks/SwiftUI; minkar-tests' image/swiftui-engine.sh runs it.
import Foundation
@_spi(Backends) import MinkarViewEngine
import MinkarViewEngineDummy

@MainActor var failures = 0

@MainActor func check(_ what: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok {
        print("ok: \(what)")
    } else {
        failures += 1
        print("FAIL: \(what) \(detail())")
    }
}

/// Short names for the nodes the public layer hands the engine.
@MainActor func text(_ string: String) -> Node { Node(.text(string, font: nil, color: nil)) }
@MainActor func vstack(_ spacing: Int? = nil, _ children: [Node]) -> Node {
    Node(.stack(.vertical, alignment: .center, spacing: spacing), children: children)
}
@MainActor func hstack(_ spacing: Int? = nil, _ children: [Node]) -> Node {
    Node(.stack(.horizontal, alignment: .center, spacing: spacing), children: children)
}
@MainActor func padding(_ amount: Int, _ child: Node) -> Node {
    Node(.padding(top: amount, bottom: amount, leading: amount, trailing: amount), children: [child])
}

/// The first container, breadth first, holding `count` widgets.
@MainActor func container(withChildren count: Int, in root: DummyBackend.Widget) -> DummyBackend.Container? {
    var queue = [root]
    while !queue.isEmpty {
        let widget = queue.removeFirst()
        if let found = widget as? DummyBackend.Container, found.children.count == count {
            return found
        }
        queue.append(contentsOf: widget.getChildren())
    }
    return nil
}

@main
struct EngineTests {
    @MainActor static let backend = DummyBackend()
    @MainActor static let window = backend.createWindow(withDefaultSize: nil, id: "engine-tests")
    @MainActor static let environment = EnvironmentValues(backend: backend).with(\.window, window)

    @MainActor static func node<V: View>(_ view: V) -> ViewGraphNode<V, DummyBackend> {
        ViewGraphNode(for: view, backend: backend, environment: environment)
    }

    @MainActor static func layout<V: View>(_ view: V, _ proposal: ProposedViewSize = .unspecified)
        -> (ViewLayoutResult, ViewGraphNode<V, DummyBackend>)
    {
        let n = node(view)
        let result = n.computeLayout(proposedSize: proposal, environment: environment)
        _ = n.commit()
        return (result, n)
    }

    @MainActor static func main() {
        let font = environment.resolvedFont
        let charWidth = Double(Int(font.pointSize) * 2 / 3)
        let line = Double(Int(font.lineHeight))

        // A text: its characters' width by one line.
        let (one, _) = layout(text("Engine"))
        check("a text is as wide as its characters and one line high",
              one.size.width == charWidth * 6 && one.size.height == line, "\(one.size)")

        // A vertical stack: the widest child, the heights and the spacing.
        let (stack, _) = layout(vstack(8, [text("One"), text("Three")]))
        check("a vertical stack is as wide as its widest child",
              stack.size.width == charWidth * 5, "\(stack.size)")
        check("a vertical stack adds its children's heights and its spacing",
              stack.size.height == line * 2 + 8, "\(stack.size)")
        let (spaced, _) = layout(vstack(nil, [text("One"), text("Two")]))
        check("a stack without a spacing uses the default of 10",
              spaced.size.height == line * 2 + 10, "\(spaced.size)")

        // Padding adds its amount on every edge.
        let (padded, _) = layout(padding(10, text("Pad")))
        check("padding adds its amount on every edge",
              padded.size.width == charWidth * 3 + 20 && padded.size.height == line + 20, "\(padded.size)")

        // A fixed frame is its own size whatever is proposed.
        let (framed, _) = layout(
            Node(.frame(width: 120, height: 40, alignment: .center), children: [text("Frame")]),
            ProposedViewSize(300, 300))
        check("a fixed frame keeps its size", framed.size.width == 120 && framed.size.height == 40, "\(framed.size)")

        // A spacer between two texts takes what is left of the proposal.
        let (spread, spreadNode) = layout(
            hstack(0, [text("AA"), Node(.spacer(minLength: 0)), text("BB")]), ProposedViewSize(200, 100))
        check("a horizontal stack with a spacer takes the proposed width",
              spread.size.width == 200 && spread.size.height == line, "\(spread.size)")
        let root: DummyBackend.Widget = spreadNode.widget
        let xs = container(withChildren: 3, in: root)?.children.map { $0.position.x } ?? []
        check("the spacer pushes the second text to the trailing edge",
              xs.count == 3 && Double(xs[2]) == 200 - charWidth * 2, "\(xs)")

        // Laying out again with a smaller proposal shrinks the result.
        let again = spreadNode.computeLayout(proposedSize: ProposedViewSize(120, 100), environment: environment)
        _ = spreadNode.commit()
        check("a new proposal lays the same node out again",
              again.size.width == 120, "\(again.size)")

        // Layers: the main child sizes them, the others are offered its size.
        let (layered, layeredNode) = layout(Node(
            .layered(alignment: .center, main: 1),
            children: [Node(.fill(.black)), text("Main"), text("A")]))
        check("layers take the main child's size",
              layered.size.width == charWidth * 4 && layered.size.height == line, "\(layered.size)")
        let layers = container(withChildren: 3, in: layeredNode.widget)?.children.map { $0.position.x } ?? []
        check("a smaller layer in front is centered on the main child",
              layers.count == 3 && Double(layers[2]) == ((charWidth * 4 - charWidth) / 2).rounded(.down), "\(layers)")

        // A geometry reader takes the proposal and makes its child from it.
        var offered = ViewSize.zero
        let (geometry, _) = layout(Node(.geometry({ size in
            offered = size
            return text("G")
        })), ProposedViewSize(80, 30))
        check("a geometry reader takes the proposed size and passes it on",
              geometry.size.width == 80 && geometry.size.height == 30 && offered.width == 80, "\(geometry.size) \(offered)")

        // An update that changes a child's kind and adds a child.
        let updating = node(vstack(0, [text("One")]))
        _ = updating.computeLayout(proposedSize: .unspecified, environment: environment)
        _ = updating.commit()
        let changed = updating.computeLayout(
            with: vstack(0, [Node(.fill(.black)), text("Two"), text("Three")]),
            proposedSize: ProposedViewSize(50, 100), environment: environment)
        _ = updating.commit()
        let stackWidget: DummyBackend.Widget = updating.widget
        check("an update replaces a child of another kind and adds the new ones",
              stackWidget.getChildren().count == 3 && changed.size.height > line * 2,
              "\(stackWidget.getChildren().count) \(changed.size)")
        let shrunk = updating.computeLayout(
            with: vstack(0, [text("One")]), proposedSize: .unspecified, environment: environment)
        _ = updating.commit()
        check("an update with fewer children removes the rest",
              stackWidget.getChildren().count == 1 && shrunk.size.height == line,
              "\(stackWidget.getChildren().count) \(shrunk.size)")

        print("failures \(failures)")
        exit(Int32(failures))
    }
}
