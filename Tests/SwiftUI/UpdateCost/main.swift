// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// SwiftUI test app "UpdateCost" (Docs/SwiftUI.md, SU2 step 6): what one
// update of a SwiftUI view costs MinkarViewEngine's AppKit backend. A window
// shows 50 rows (a text and a colored square each, in stacks, padded); its
// root view is replaced 200 times with other strings and square widths, and
// each time the window is drawn. It prints:
//   window UpdateCost
//   views N constraints M     (M: layout constraints left in the tree)
//   update-ms median X p95 Y  (one update where every text changes: the
//                              engine's layout, its commit to the views and
//                              the window's drawing)
//   update-ms-same-text median X p95 Y
//                             (200 more updates where only the squares
//                              change, as most updates leave most texts)
//   ok: ... / FAIL: ...       (the last update's strings and widths shown)
//   failures N
// and exits with the number of failures. Run inside a session.
import AppKit
import SwiftUI

let rows = 50
let updates = 200

struct RowsView: View {
    var round: Int
    /// The texts' round: the same in every update of the second series,
    /// where only the squares change.
    var textRound: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(0..<rows, id: \.self) { i in
                HStack(spacing: 6) {
                    Color.blue.frame(width: Double(10 + (i + round) % 20), height: 8)
                    Text("Row \(i) round \(textRound ?? round)")
                }
            }
        }
        .padding(10)
    }
}

func descendants(of view: NSView) -> [NSView] {
    view.subviews.flatMap { [$0] + descendants(of: $0) }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 60, y: 60, width: 360, height: 760),
    styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "UpdateCost"
let host = NSHostingView(rootView: RowsView(round: 0))
host.frame = window.contentLayoutRect
window.contentView = host
window.makeKeyAndOrderFront(nil)
print("window UpdateCost")

DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    var times: [Double] = []
    for round in 1...updates {
        let start = DispatchTime.now().uptimeNanoseconds
        host.rootView = RowsView(round: round)
        window.display()
        times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    }
    var sameText: [Double] = []
    for round in 1...updates {
        let start = DispatchTime.now().uptimeNanoseconds
        host.rootView = RowsView(round: updates + round, textRound: updates)
        window.display()
        sameText.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    }
    let all = descendants(of: host)
    let constraints = ([host] + all).reduce(0) { $0 + $1.constraints.count }
    print("views \(all.count) constraints \(constraints)")
    times.sort()
    print(String(format: "update-ms median %.2f p95 %.2f", times[times.count / 2], times[times.count * 95 / 100]))
    sameText.sort()
    print(String(format: "update-ms-same-text median %.2f p95 %.2f", sameText[sameText.count / 2], sameText[sameText.count * 95 / 100]))

    var failures = 0
    func check(_ what: String, _ condition: Bool, _ detail: String = "") {
        print(condition ? "ok: \(what)" : "FAIL: \(what) \(detail)")
        if !condition { failures += 1 }
    }
    let strings = all.compactMap { ($0 as? NSTextField)?.stringValue }
    check("the last update's strings are shown", strings.contains("Row 49 round \(updates)"),
          "(\(strings.suffix(2)))")
    let labels = all.compactMap { $0 as? NSTextField }
    if let first = labels.first(where: { $0.stringValue == "Row 0 round \(updates)" }),
       let second = labels.first(where: { $0.stringValue == "Row 1 round \(updates)" }) {
        let a = first.convert(first.bounds, to: host)
        let b = second.convert(second.bounds, to: host)
        check("the rows are top to bottom", b.minY >= a.maxY - 1, "(\(a) \(b))")
    } else {
        check("the rows are top to bottom", false, "(labels not found)")
    }
    print("failures \(failures)")
    exit(Int32(failures))
}
app.run()
