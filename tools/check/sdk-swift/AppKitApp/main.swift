// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
import AppKit

final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 320, height: 120),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let label = NSTextField(labelWithString: "Swift and AppKit, from the SDK")
        label.frame = NSRect(x: 20, y: 48, width: 280, height: 22)
        window.title = "AppKitApp"
        window.contentView?.addSubview(label)
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let delegate = Delegate()
let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
