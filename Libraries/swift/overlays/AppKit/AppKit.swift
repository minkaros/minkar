// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The AppKit overlay (libswiftAppKit): the Swift API AppKit adds to its
// own and Foundation's types, as far as the designated apps import it
// (~/importados-swift.tsv of the swift-overlays group, 17 Dec 2026).
// Swift 5.4 does not have it in the open; Minkar's own, written from the
// public documentation of AppKit's Swift API (NSApplicationMain(_:_:),
// IndexPath(item:section:), NSRect's fill(using:) and clip(),
// NSEvent.SpecialKey, NSImage(imageLiteralResourceName:), NSSound.beep(),
// NSAnimationEffect.show(centeredAt:size:completionHandler:)), each on the
// function the tree's AppKit already has.
//
// NSAnimationEffect is an NSUInteger typedef in the tree's NSGraphics.h,
// not an enumeration: its method carries the apps' symbol name with
// @_silgen_name, on Int (Swift's NSUInteger), behind the MinkarABI SPI
// (a method of a one-word struct, the same calling convention).

@_exported import AppKit
@_exported import Foundation
@_implementationOnly import _MinkarAppKit

// MARK: - NSApplicationMain

/// NSApplicationMain(_:_:): runs the application (AppKit's
/// NSApplicationMain).
public func NSApplicationMain(_ argc: Int32,
                              _ argv: UnsafeMutablePointer<UnsafeMutablePointer<Int8>?>) -> Int32 {
    // The C function: in this module, NSApplicationMain names this one.
    return argv.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: Int(argc) + 1) {
        _minkar_NSApplicationMain(argc, $0)
    }
}

// MARK: - IndexPath for collection views

extension IndexPath {
    /// An index path for an item in a section: [section, item].
    public init(item: Int, section: Int) {
        self.init(indexes: [section, item])
    }

    /// The item: the index path's second index.
    public var item: Int {
        get { self[1] }
        set { self[1] = newValue }
    }

    /// The section: the index path's first index.
    public var section: Int {
        get { self[0] }
        set { self[0] = newValue }
    }
}

// MARK: - Drawing rectangles

extension CGRect {
    /// Fills the rectangle with the current color, composited with
    /// `operation` (NSRectFillUsingOperation).
    public func fill(using operation: NSCompositingOperation = NSCompositeSourceOver) {
        NSRectFillUsingOperation(self, operation)
    }

    /// fill(using:) under the apps' name for it: the tree's NSGraphics.h
    /// makes NSCompositingOperation a typedef of an untagged enumeration,
    /// which Swift mangles So22NSCompositingOperationa where the apps spell
    /// it ...V (the same word), behind the MinkarABI SPI.
    @_spi(MinkarABI)
    @_silgen_name("$sSo6CGRectV6AppKitE4fill5usingySo22NSCompositingOperationV_tF")
    public func _minkarFill(using operation: NSCompositingOperation) {
        fill(using: operation)
    }

    /// Intersects the current clipping path with the rectangle
    /// (NSRectClip).
    public func clip() {
        NSRectClip(self)
    }
}

// MARK: - NSEvent.SpecialKey

extension NSEvent {
    /// A key that types no text: an arrow, a function key, a control
    /// character. The values are the tree's NSEvent.h and NSText.h.
    public struct SpecialKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static var upArrow: SpecialKey { SpecialKey(rawValue: NSUpArrowFunctionKey) }
        public static var downArrow: SpecialKey { SpecialKey(rawValue: NSDownArrowFunctionKey) }
        public static var leftArrow: SpecialKey { SpecialKey(rawValue: NSLeftArrowFunctionKey) }
        public static var rightArrow: SpecialKey { SpecialKey(rawValue: NSRightArrowFunctionKey) }
        public static var f1: SpecialKey { SpecialKey(rawValue: NSF1FunctionKey) }
        public static var f2: SpecialKey { SpecialKey(rawValue: NSF2FunctionKey) }
        public static var f3: SpecialKey { SpecialKey(rawValue: NSF3FunctionKey) }
        public static var f4: SpecialKey { SpecialKey(rawValue: NSF4FunctionKey) }
        public static var f5: SpecialKey { SpecialKey(rawValue: NSF5FunctionKey) }
        public static var f6: SpecialKey { SpecialKey(rawValue: NSF6FunctionKey) }
        public static var f7: SpecialKey { SpecialKey(rawValue: NSF7FunctionKey) }
        public static var f8: SpecialKey { SpecialKey(rawValue: NSF8FunctionKey) }
        public static var f9: SpecialKey { SpecialKey(rawValue: NSF9FunctionKey) }
        public static var f10: SpecialKey { SpecialKey(rawValue: NSF10FunctionKey) }
        public static var f11: SpecialKey { SpecialKey(rawValue: NSF11FunctionKey) }
        public static var f12: SpecialKey { SpecialKey(rawValue: NSF12FunctionKey) }
        public static var insert: SpecialKey { SpecialKey(rawValue: NSInsertFunctionKey) }
        public static var deleteForward: SpecialKey { SpecialKey(rawValue: NSDeleteFunctionKey) }
        public static var home: SpecialKey { SpecialKey(rawValue: NSHomeFunctionKey) }
        public static var end: SpecialKey { SpecialKey(rawValue: NSEndFunctionKey) }
        public static var pageUp: SpecialKey { SpecialKey(rawValue: NSPageUpFunctionKey) }
        public static var pageDown: SpecialKey { SpecialKey(rawValue: NSPageDownFunctionKey) }
        public static var help: SpecialKey { SpecialKey(rawValue: NSHelpFunctionKey) }
        public static var enter: SpecialKey { SpecialKey(rawValue: NSEnterCharacter) }
        public static var backspace: SpecialKey { SpecialKey(rawValue: NSBackspaceCharacter) }
        public static var tab: SpecialKey { SpecialKey(rawValue: NSTabCharacter) }
        public static var newline: SpecialKey { SpecialKey(rawValue: NSNewlineCharacter) }
        public static var formFeed: SpecialKey { SpecialKey(rawValue: NSFormFeedCharacter) }
        public static var carriageReturn: SpecialKey { SpecialKey(rawValue: NSCarriageReturnCharacter) }
        public static var backTab: SpecialKey { SpecialKey(rawValue: NSBackTabCharacter) }
        public static var delete: SpecialKey { SpecialKey(rawValue: NSDeleteCharacter) }
        public static var lineSeparator: SpecialKey { SpecialKey(rawValue: NSLineSeparatorCharacter) }
        public static var paragraphSeparator: SpecialKey { SpecialKey(rawValue: NSParagraphSeparatorCharacter) }
    }

    /// The special key of a key event, if its key is one: a character of
    /// the function keys' range (NSUpArrowFunctionKey and after) or one of
    /// the control characters NSText.h names.
    public var specialKey: SpecialKey? {
        guard type == .keyDown || type == .keyUp,
              let unit = charactersIgnoringModifiers?.utf16.first else { return nil }
        let value = Int(unit)
        switch value {
        case NSUpArrowFunctionKey...0xF8FF,
             NSEnterCharacter, NSBackspaceCharacter, NSTabCharacter, NSNewlineCharacter,
             NSFormFeedCharacter, NSCarriageReturnCharacter, NSBackTabCharacter,
             NSDeleteCharacter, NSLineSeparatorCharacter, NSParagraphSeparatorCharacter:
            return SpecialKey(rawValue: value)
        default:
            return nil
        }
    }
}

// MARK: - NSImage and NSSound

extension NSImage {
    /// The image an image literal names (NSImage(named:)); the name must
    /// be an image's.
    /// Minkar's NSImage.h declares +imageNamed: returning id, which Swift
    /// imports as a class method, not an initializer: this carries the
    /// initializer's symbol with @_silgen_name (an allocating initializer
    /// gets its metatype as a static method does, its argument owned, and
    /// returns its object +1), behind the MinkarABI SPI.
    @_spi(MinkarABI)
    @_silgen_name("$sSo7NSImageC6AppKitE24imageLiteralResourceNameABSS_tcfC")
    public static func _minkarImageLiteral(imageLiteralResourceName name: __owned String) -> NSImage {
        return NSImage.imageNamed(name) as! NSImage
    }
}

extension NSSound {
    /// Plays the system beep (NSBeep).
    public static func beep() {
        NSBeep()
    }
}

// MARK: - NSAnimationEffect

/// Runs a completion handler when NSShowAnimationEffect's animation ends
/// (its delegate and did-end selector).
private final class _AnimationEffectEnd: NSObject {
    let handler: () -> Void

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    @objc func animationEffectDidEnd(_ context: UnsafeMutableRawPointer?) {
        handler()
        if let context = context {
            Unmanaged<_AnimationEffectEnd>.fromOpaque(context).release()
        }
    }
}

extension Int {
    /// NSAnimationEffect.show(centeredAt:size:completionHandler:): shows
    /// the effect (NSShowAnimationEffect) and runs the handler when it ends.
    @_spi(MinkarABI)
    @_silgen_name("$sSo17NSAnimationEffectV6AppKitE4show10centeredAt4size17completionHandlerySo7CGPointV_So6CGSizeVyyctF")
    public func _minkarShowAnimationEffect(centeredAt centerLocation: CGPoint, size: CGSize,
                                           completionHandler: @escaping () -> Void) {
        let end = _AnimationEffectEnd(completionHandler)
        NSShowAnimationEffect(self, centerLocation, size, end,
                              #selector(_AnimationEffectEnd.animationEffectDidEnd(_:)),
                              Unmanaged.passRetained(end).toOpaque())
    }
}
