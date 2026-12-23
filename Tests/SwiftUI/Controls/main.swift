// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// SwiftUI test app "Controls" (Docs/SwiftUI.md, SU2 step 7): what IINA's
// SwiftUI windows use, each checked once the window is drawn, one line per
// check ("ok: ..." or "FAIL: ..."), then the number of failures:
//   - a child view's @State keeps its value when its parent is drawn again;
//   - @EnvironmentObject finds the object an ancestor put in the environment,
//     and the views are drawn again when the object changes;
//   - an NSViewRepresentable's view and coordinator are made once and its
//     view is updated with each new value;
//   - a Button is an AppKit button that runs its action;
//   - a TextField writes what is typed to its binding;
//   - a List's row selects itself when clicked;
//   - ScrollViewReader scrolls a list to the row it names;
//   - .task runs once, while its view is shown;
//   - frame(maxWidth: .infinity) takes the width it is offered.
// Run inside a session (launchctl asuser); the image test does that.
import AppKit
import Combine
import SwiftUI

final class Model: ObservableObject {
    @Published var title = "first title"
}

/// Counts its views, updates and coordinators.
final class Probe {
    static var made = 0
    static var updates = 0
    static var coordinators: Set<ObjectIdentifier> = []
    static var lastValue = ""
}

final class ProbeView: NSView {
    var value = ""
}

struct Represented: NSViewRepresentable {
    var value: String

    final class Coordinator {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> ProbeView {
        Probe.made += 1
        return ProbeView(frame: .zero)
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        Probe.updates += 1
        Probe.coordinators.insert(ObjectIdentifier(context.coordinator))
        nsView.value = value
        Probe.lastValue = value
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ProbeView, context: Context) -> CGSize? {
        CGSize(width: 30, height: 12)
    }
}

struct Counter: View {
    @State private var count = 0
    var body: some View {
        Button("Count \(count)") { count += 1 }
    }
}

struct TitleLabel: View {
    @EnvironmentObject var model: Model
    var body: some View { Text("title: \(model.title)") }
}

struct ControlsView: View {
    @EnvironmentObject var model: Model
    @State private var typed = ""
    @State private var selection: Int? = nil
    @State private var taskRuns = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Counter()
            TitleLabel()
            Represented(value: model.title)
            TextField("Type here", text: $typed)
            Text("typed: \(typed)")
            Text("task runs: \(taskRuns)")
                .task { taskRuns += 1 }
            Color.green.frame(maxWidth: .infinity, minHeight: 10, maxHeight: 10)
            ScrollViewReader { proxy in
                List(selection: $selection) {
                    ForEach(0..<40) { row in
                        Text("Row \(row)")
                    }
                }
                .frame(height: 100)
                Button("Scroll to bottom") { proxy.scrollTo(39, anchor: .bottom) }
            }
            Text("selected: \(selection.map(String.init) ?? "none")")
        }
        .padding(10)
    }
}

final class Checker {
    var failures = 0

    func check(_ what: String, _ condition: Bool, _ detail: @autoclosure () -> String = "") {
        if condition {
            print("ok: \(what)")
        } else {
            failures += 1
            print("FAIL: \(what) \(detail())")
        }
    }

    func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    func labels(_ host: NSView) -> [String] {
        descendants(of: host).compactMap { view -> String? in
            guard let field = view as? NSTextField, !field.isEditable else { return nil }
            return field.stringValue
        }
    }

    func button(_ host: NSView, _ prefix: String) -> NSButton? {
        descendants(of: host).compactMap { $0 as? NSButton }.first { $0.title.hasPrefix(prefix) }
    }

    func click(_ view: NSView) {
        guard let window = view.window else { return }
        let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        for type in [NSEventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                type == .leftMouseDown ? view.mouseDown(with: event) : view.mouseUp(with: event)
            }
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 100, y: 100, width: 360, height: 420),
    styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "Controls"
let model = Model()
let host = NSHostingView(rootView: AnyView(ControlsView().environmentObject(model)))
host.frame = window.contentLayoutRect
window.contentView = host
window.makeKeyAndOrderFront(nil)
print("window Controls")

let checker = Checker()
func after(_ seconds: Double, _ body: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: body)
}

after(2) {
    let c = checker
    c.check("the environment object's title is shown", c.labels(host).contains("title: first title"), "\(c.labels(host))")
    c.check("the representable's view is made once", Probe.made == 1, "(\(Probe.made))")
    c.check("the representable's view is updated with its value", Probe.lastValue == "first title", Probe.lastValue)
    c.check("the task ran once", c.labels(host).contains("task runs: 1"), "\(c.labels(host))")
    if let green = c.descendants(of: host).first(where: { abs($0.frame.height - 10) < 0.5 && $0.frame.width > 200 }) {
        c.check("frame(maxWidth: .infinity) takes the offered width", abs(green.frame.width - (host.bounds.width - 20)) < 1.5,
                "(\(green.frame.width) of \(host.bounds.width - 20))")
    } else {
        c.check("frame(maxWidth: .infinity) takes the offered width", false, "(no 10-point-high view wider than 200)")
    }
    if let counter = c.button(host, "Count") {
        counter.performClick(nil)
    } else {
        c.check("the counter is an AppKit button", false, "\(c.descendants(of: host).compactMap { ($0 as? NSButton)?.title })")
    }
    after(1) {
        c.check("the button ran its action and its view's state changed", c.button(host, "Count 1") != nil,
                "\(c.descendants(of: host).compactMap { ($0 as? NSButton)?.title })")
        model.title = "second title"
        after(1) {
            c.check("the views are drawn again when the object changes", c.labels(host).contains("title: second title"), "\(c.labels(host))")
            c.check("a child's state is kept when its parent is drawn again", c.button(host, "Count 1") != nil,
                    "\(c.descendants(of: host).compactMap { ($0 as? NSButton)?.title })")
            c.check("the representable's view is still the first one", Probe.made == 1, "(\(Probe.made))")
            c.check("the representable's view got the new value", Probe.lastValue == "second title", Probe.lastValue)
            c.check("the representable keeps one coordinator", Probe.coordinators.count == 1, "(\(Probe.coordinators.count))")
            c.check("the task did not run again", c.labels(host).contains("task runs: 1"), "\(c.labels(host))")
            let fields = c.descendants(of: host).compactMap { $0 as? NSTextField }.filter(\.isEditable)
            if let field = fields.first {
                field.stringValue = "hello"
                field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
            }
            if let row = c.descendants(of: host).first(where: { view in
                view.subviews.contains { sub in c.descendants(of: sub).contains { ($0 as? NSTextField)?.stringValue == "Row 2" } }
                    && view.className.contains("ListRow") }) {
                c.click(row)
            }
            c.button(host, "Scroll to bottom")?.performClick(nil)
            after(1) {
                c.check("the text field wrote to its binding", c.labels(host).contains("typed: hello"), "\(c.labels(host))")
                c.check("a clicked row is selected", c.labels(host).contains("selected: 2"), "\(c.labels(host))")
                let clips = c.descendants(of: host).compactMap { $0 as? NSClipView }
                c.check("the list scrolled to its last row", clips.contains { $0.bounds.origin.y > 100 },
                        "\(clips.map(\.bounds.origin.y))")
                print("failures \(c.failures)")
                exit(Int32(c.failures))
            }
        }
    }
}
app.run()
