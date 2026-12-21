// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// AppKit's Swift API of API 23 and 24 (14.0, 15.0) that IINA and iTerm2
// import (group cr/cyberduck-skim-swift, 19 Dec 2026): item badges, menu
// section headers, symbol images set with a transition, and the cursors
// for resizing a frame. Minkar's own, written from the public
// documentation of AppKit's Swift API and the names (demangled) of the
// symbols. A binary built against a later SDK binds them to AppKit, which
// re-exports this library (Frameworks/AppKit/libswiftAppKit.tbd).

import ObjectiveC
import Symbols

// MARK: - Badges

/// A badge shown on an item: a count, a short text, or a dot.
@available(macOS 14.0, *)
public struct NSItemBadge: Hashable, Sendable {
    internal enum _Kind: Hashable, Sendable {
        case count(Int)
        case text(String)
        case indicator
    }

    internal let _kind: _Kind

    public static func count(_ count: Int) -> NSItemBadge {
        NSItemBadge(_kind: .count(count))
    }

    public static func text(_ text: String) -> NSItemBadge {
        NSItemBadge(_kind: .text(text))
    }

    public static var indicator: NSItemBadge {
        NSItemBadge(_kind: .indicator)
    }
}

/// A badge kept with its item (an associated object: the item's instance
/// variables stay as they are).
@available(macOS 14.0, *)
internal final class _NSItemBadgeBox: NSObject {
    let badge: NSItemBadge

    init(_ badge: NSItemBadge) {
        self.badge = badge
    }
}

private var _toolbarItemBadgeKey: UInt8 = 0

@available(macOS 14.0, *)
extension NSToolbarItem {
    /// The item's badge. Kept and given back; Minkar's toolbar does not
    /// draw badges yet (a noisy stub when one is set).
    public var badge: NSItemBadge? {
        get {
            (objc_getAssociatedObject(self, &_toolbarItemBadgeKey) as? _NSItemBadgeBox)?.badge
        }
        set {
            objc_setAssociatedObject(self, &_toolbarItemBadgeKey, newValue.map { _NSItemBadgeBox($0) },
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            if newValue != nil {
                _minkarStub("NSToolbarItem.badge (the badge is kept, not drawn)")
            }
        }
    }
}

// MARK: - Menus

@available(macOS 14.0, *)
extension NSMenuItem {
    /// An item that heads a section of a menu: its title, not chosen.
    public static func sectionHeader(title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
}

// MARK: - Symbol images

@available(macOS 14.0, *)
extension NSImageView {
    /// Sets the image, changing to it with the transition. Minkar shows
    /// the new image at once (a noisy stub for the transition).
    public func setSymbolImage<T: ContentTransitionSymbolEffect & SymbolEffect>(_ image: NSImage, contentTransition: T,
                                                                               options: SymbolEffectOptions = .default) {
        self.image = image
        _minkarStub("NSImageView.setSymbolImage(_:contentTransition:options:) (the transition is not animated)")
    }
}

// MARK: - Frame resize cursors

@available(macOS 15.0, *)
extension NSCursor {
    /// Which ways a frame's edge or corner can be dragged.
    public enum FrameResizeDirection: Hashable, Sendable {
        case inward
        case outward

        /// A set of directions.
        public struct Set: OptionSet, Hashable, Sendable {
            public let rawValue: UInt

            public init(rawValue: UInt) {
                self.rawValue = rawValue
            }

            public static var inward: Set { Set(rawValue: 1 << 0) }
            public static var outward: Set { Set(rawValue: 1 << 1) }
            public static var all: Set { Set(rawValue: (1 << 0) | (1 << 1)) }
        }
    }

    /// The cursor for dragging the frame's edge or corner at position the
    /// ways given (AppKit's +frameResizeCursorFromPosition:inDirections:;
    /// the two sets have the same bits).
    public static func frameResize(position: NSCursorFrameResizePosition, directions: FrameResizeDirection.Set) -> NSCursor {
        typealias Function = @convention(c) (AnyClass, Selector, UInt, UInt) -> Unmanaged<NSCursor>
        let selector = Selector(("frameResizeCursorFromPosition:inDirections:"))
        let implementation = class_getMethodImplementation(object_getClass(NSCursor.self), selector)!
        let function = unsafeBitCast(implementation, to: Function.self)
        return function(NSCursor.self, selector, position.rawValue, directions.rawValue).takeUnretainedValue()
    }
}
