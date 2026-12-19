// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// SwiftUI test app "Charts" (Docs/SwiftUI.md, decision 4): a window whose
// content is a chart built from the pieces iTerm2 imports (a rule and a
// rectangle mark, a foreground and a line style, an axis with a grid line,
// a tick and a label, an overlay and a selection). Charts is noisy stubs for
// now, so the app checks that all of it is accepted and shown without a
// crash, that each stub says so once, and what already works: the values
// a chart plots. It prints "ok: ..." or "FAIL: ..." lines, then exits with
// the number of failures. Run inside a session (launchctl asuser); the image
// test does that, and reads the stubs' messages from its standard error.
import AppKit
import Charts
import SwiftUI

struct ChartView: View {
    @State var selection: Double?

    var body: some View {
        Chart {
            RuleMark(x: .value("Time", 3.0))
                .lineStyle(StrokeStyle(lineWidth: 2))
            RectangleMark(xStart: .value("Start", 1.0), xEnd: .value("End", 2.0),
                          yStart: .value("Low", 0), yEnd: .value("High", 10))
                .foregroundStyle(Color.blue)
        }
        .chartXAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel { Text("\(value.as(Double.self) ?? 0)") }
            }
        }
        .chartOverlay { proxy in
            Color.clear.frame(width: proxy.position(forX: 1.0) ?? 0, height: 1)
        }
        .chartXSelection(value: $selection)
    }
}

var failures = 0
func check(_ what: String, _ condition: Bool) {
    if condition {
        print("ok: \(what)")
    } else {
        failures += 1
        print("FAIL: \(what)")
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 100, y: 100, width: 320, height: 240),
    styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "Charts"
let host = NSHostingView(rootView: ChartView())
host.frame = window.contentLayoutRect
window.contentView = host
window.makeKeyAndOrderFront(nil)
print("window Charts")

check("a Double is plottable as itself", 2.5.primitivePlottable == 2.5 && Double(primitivePlottable: 2.5) == 2.5)
check("an Int is plottable as itself", 7.primitivePlottable == 7 && Int(primitivePlottable: 7) == 7)

DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    check("the chart is shown in its window", host.window === window && window.isVisible)
    print("failures \(failures)")
    exit(Int32(failures))
}
app.run()
