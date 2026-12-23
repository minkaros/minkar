// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit

/// An AppKit view that shows a SwiftUI view.
open class NSHostingView<Content: View>: NSView {
    public var rootView: Content {
        didSet { update() }
    }

    public required init(rootView: Content) {
        self.rootView = rootView
        super.init(frame: .zero)
        ViewNode.hosts.add(self)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("NSHostingView is not made from an archive")
    }

    open override var isFlipped: Bool { true }

    // Minkar's AppKit has no layout pass yet (layout, needsLayout,
    // intrinsicContentSize): the tree is laid out again when the view's size
    // or window changes, and when a state it reads changes.
    open override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        update()
    }

    open override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        update()
    }

    private let context = MakeContext()

    internal func update() {
        let root = rootView
        Engine.render(context.make { ViewNode.make(root) }, in: self)
    }
}

/// A window controller's view controller that shows a SwiftUI view.
open class NSHostingController<Content: View>: NSViewController {
    public var rootView: Content {
        get { hostingView.rootView }
        set { hostingView.rootView = newValue }
    }
    private let hostingView: NSHostingView<Content>

    public init(rootView: Content) {
        hostingView = NSHostingView(rootView: rootView)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("NSHostingController is not made from an archive")
    }

    open override func loadView() { view = hostingView }
}

extension NSHostingView: HostView {}
