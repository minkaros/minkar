// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// SwiftUI test app "Stacks" (Docs/SwiftUI.md, SU2): a window whose content
// is a SwiftUI view (texts, a vertical and a horizontal stack, colors with
// fixed frames, padding), shown by NSHostingView. Once the window is drawn
// the app checks what MinkarViewEngine made of it and prints one line per
// check, "ok: ..." or "FAIL: ...", then exits with the number of failures:
//   - the texts are AppKit labels under the host, with their strings;
//   - the stack lays the texts out top to bottom, leading aligned;
//   - the padded stack is centered in the host, as NSHostingView does;
//   - the colored squares are drawn in their colors, side by side.
// Run inside a session (launchctl asuser); the image test does that.
import AppKit
import SwiftUI

struct StacksView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("First line")
            Text("Second line")
            HStack(spacing: 10) {
                Color.red.frame(width: 40, height: 40)
                Color.blue.frame(width: 40, height: 40)
            }
        }
        .padding(20)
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

    /// Every view under view, depth first.
    func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    /// The color at a point of the host (in its flipped coordinates), read
    /// from the window as the window server shows it.
    func color(at point: NSPoint, in host: NSView) -> NSColor? {
        // The window server's number for the window, found by owner and
        // title (Minkar's NSWindow.windowNumber is not that number yet).
        let pid = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        guard let window = host.window,
              let entry = list.first(where: {
                  ($0[kCGWindowOwnerPID as String] as? Int).map(Int32.init) == pid
                      && $0[kCGWindowName as String] as? String == window.title }),
              let number = entry[kCGWindowNumber as String] as? Int,
              let image = CGWindowListCreateImage(
                .null, .optionIncludingWindow, CGWindowID(number),
                [.boundsIgnoreFraming, .bestResolution]) else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        let scale = CGFloat(rep.pixelsWide) / window.frame.width
        let inWindow = host.convert(point, to: nil)
        let x = Int(inWindow.x * scale)
        let y = Int((window.frame.height - inWindow.y) * scale)
        return rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
    }

    func describe(_ color: NSColor?) -> String {
        guard let color else { return "(none)" }
        return String(format: "(r %.2f g %.2f b %.2f)", color.redComponent, color.greenComponent, color.blueComponent)
    }

    func isClose(_ color: NSColor?, to expected: NSColor) -> Bool {
        guard let color, let expected = expected.usingColorSpace(.sRGB) else { return false }
        return abs(color.redComponent - expected.redComponent) < 0.1
            && abs(color.greenComponent - expected.greenComponent) < 0.1
            && abs(color.blueComponent - expected.blueComponent) < 0.1
    }

    func run(_ host: NSView) {
        let all = descendants(of: host)
        let labels = all.compactMap { $0 as? NSTextField }
        let strings = labels.map(\.stringValue)
        check("the engine made views under the host", !all.isEmpty, "(none)")
        check("the first text is a label", strings.contains("First line"), "\(strings)")
        check("the second text is a label", strings.contains("Second line"), "\(strings)")

        if let first = labels.first(where: { $0.stringValue == "First line" }),
           let second = labels.first(where: { $0.stringValue == "Second line" }) {
            let a = first.convert(first.bounds, to: host)
            let b = second.convert(second.bounds, to: host)
            check("the stack puts the second text below the first", b.minY >= a.maxY, "(\(a) \(b))")
            check("both texts start at the same x (leading alignment)", abs(a.minX - b.minX) < 1, "(\(a.minX) \(b.minX))")
            // The padded stack is centered in the host: as much room on the
            // left of the padding as on the right of the widest row (the
            // texts' fields draw their text 2 points in).
            let contentLeft = a.minX + 2 - 20
            let widest = max(a.width - 4, b.width - 4, 90)
            let contentRight = a.minX + 2 + widest + 20
            check("the padded stack is centered in the host",
                  abs(contentLeft - (host.bounds.width - contentRight)) <= 2,
                  "(left \(contentLeft), right \(host.bounds.width - contentRight))")
        }

        // The squares' row starts below the texts; sample its two squares'
        // centers, found from the second label's bottom.
        if let second = labels.first(where: { $0.stringValue == "Second line" }) {
            let row = second.convert(second.bounds, to: host).maxY + 8
            let left = second.convert(second.bounds, to: host).minX + 2
            let red = color(at: NSPoint(x: left + 20, y: row + 20), in: host)
            let blue = color(at: NSPoint(x: left + 40 + 10 + 20, y: row + 20), in: host)
            check("the first square is red", isClose(red, to: .systemRed), describe(red))
            check("the second square, 10 points to the right, is blue", isClose(blue, to: .systemBlue), describe(blue))
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(
    contentRect: NSRect(x: 100, y: 100, width: 320, height: 240),
    styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "Stacks"
let host = NSHostingView(rootView: StacksView())
host.frame = window.contentLayoutRect
window.contentView = host
window.makeKeyAndOrderFront(nil)
print("window Stacks")

let checker = Checker()
DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    checker.run(host)
    print("failures \(checker.failures)")
    exit(Int32(checker.failures))
}
app.run()
