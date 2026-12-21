// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The engine's tests without a screen (Docs/SwiftUI.md, SU2): MinkarViewEngine
// laid out on DummyBackend, which measures a text as 2/3 of the font's point
// size per character by the font's line height, and pads by 10. One line per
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

/// A stack's children as a list: the engine has no result builders (SU2
/// step 2); the public layer hands its children over the same way.
@MainActor func list(_ views: [AnyView]) -> some View {
    ForEach(Array(views.indices), id: \.self) { views[$0] }
}

/// The first container, breadth first, holding `count` widgets: the list of
/// a stack's children sits in its own container inside the stack's.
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
        let (text, _) = layout(Text("Engine"))
        check("a text is as wide as its characters and one line high",
              text.size.width == charWidth * 6 && text.size.height == line, "\(text.size)")

        // A vertical stack: the widest child, the heights and the spacing.
        let (stack, _) = layout(VStack(spacing: 8) {
            list([AnyView(Text("One")), AnyView(Text("Three"))])
        })
        check("a vertical stack is as wide as its widest child",
              stack.size.width == charWidth * 5, "\(stack.size)")
        check("a vertical stack adds its children's heights and its spacing",
              stack.size.height == line * 2 + 8, "\(stack.size)")

        // Padding: 10 on every edge (DummyBackend's default amount).
        let (padded, _) = layout(Text("Pad").padding())
        check("padding adds the backend's amount on every edge",
              padded.size.width == charWidth * 3 + 20 && padded.size.height == line + 20, "\(padded.size)")

        // A fixed frame is its own size whatever is proposed.
        let (framed, _) = layout(Text("Frame").frame(width: 120, height: 40), ProposedViewSize(300, 300))
        check("a fixed frame keeps its size", framed.size.width == 120 && framed.size.height == 40, "\(framed.size)")

        // A spacer between two texts takes what is left of the proposal.
        let (spread, spreadNode) = layout(HStack(spacing: 0) {
            list([AnyView(Text("AA")), AnyView(Spacer(minLength: 0)), AnyView(Text("BB"))])
        }, ProposedViewSize(200, 100))
        check("a horizontal stack with a spacer takes the proposed width",
              spread.size.width == 200 && spread.size.height == line, "\(spread.size)")
        let root: DummyBackend.Widget = spreadNode.widget
        let container = container(withChildren: 3, in: root)
        let xs = container?.children.map { $0.position.x } ?? []
        check("the spacer pushes the second text to the trailing edge",
              xs.count == 3 && Double(xs[2]) == 200 - charWidth * 2, "\(xs)")

        // Laying out again with a smaller proposal shrinks the result.
        let again = spreadNode.computeLayout(proposedSize: ProposedViewSize(120, 100), environment: environment)
        _ = spreadNode.commit()
        check("a new proposal lays the same node out again",
              again.size.width == 120, "\(again.size)")

        print("failures \(failures)")
        exit(Int32(failures))
    }
}
