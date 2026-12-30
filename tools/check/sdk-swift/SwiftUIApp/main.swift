// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
import AppKit
import SwiftUI

struct Content: View {
    @State private var count = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Swift and SwiftUI, from the SDK")
            Button("Pressed \(count) times") { count += 1 }
        }
        .padding(20)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 320, height: 140),
                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "SwiftUIApp"
window.contentView = NSHostingView(rootView: Content())
window.makeKeyAndOrderFront(nil)
app.run()
