// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The Symbols module (API 23, 14.0): the effects a symbol image is shown
// with, as values a view applies (AppKit's NSImageView). Minkar's own,
// written from the public documentation of the module and the names
// (demangled) of the symbols IINA imports (group cr/cyberduck-skim-swift,
// 19 Dec 2026). Symbols.framework re-exports this library
// (Frameworks/Symbols).

/// An effect a symbol image can be shown with.
@available(macOS 14.0, *)
public protocol SymbolEffect: Hashable, Sendable {}

/// An effect that shows a symbol image changing to another.
@available(macOS 14.0, *)
public protocol ContentTransitionSymbolEffect: Hashable, Sendable {}

/// How an effect runs: how many times, how fast.
@available(macOS 14.0, *)
public struct SymbolEffectOptions: Hashable, Sendable {
    /// How many times the effect runs (nil: as long as it is applied).
    internal var repeatCount: Int?
    internal var speedFactor: Double

    internal init(repeatCount: Int?, speedFactor: Double) {
        self.repeatCount = repeatCount
        self.speedFactor = speedFactor
    }

    /// The effect's own: once, at its speed.
    public static var `default`: SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: 1, speedFactor: 1)
    }

    public static var repeating: SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: nil, speedFactor: 1)
    }

    public static var nonRepeating: SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: 1, speedFactor: 1)
    }

    public static func `repeat`(_ count: Int) -> SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: max(count, 1), speedFactor: 1)
    }

    public static func speed(_ speed: Double) -> SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: 1, speedFactor: speed)
    }

    public var repeating: SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: nil, speedFactor: speedFactor)
    }

    public var nonRepeating: SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: 1, speedFactor: speedFactor)
    }

    public func `repeat`(_ count: Int) -> SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: max(count, 1), speedFactor: speedFactor)
    }

    public func speed(_ speed: Double) -> SymbolEffectOptions {
        SymbolEffectOptions(repeatCount: repeatCount, speedFactor: speed)
    }
}

/// The scope of an effect: the symbol's layers one after another, or the
/// whole symbol at once.
@available(macOS 14.0, *)
internal enum _SymbolEffectScope: Hashable, Sendable {
    case unspecified, byLayer, wholeSymbol
}

/// A symbol replaced by another: the old one goes, the new one comes, each
/// in its direction.
@available(macOS 14.0, *)
public struct ReplaceSymbolEffect: SymbolEffect, ContentTransitionSymbolEffect {
    internal enum _Style: Hashable, Sendable {
        case automatic, downUp, upUp, offUp
    }

    internal var style: _Style
    internal var scope: _SymbolEffectScope

    public init() {
        style = .automatic
        scope = .unspecified
    }

    internal init(style: _Style, scope: _SymbolEffectScope) {
        self.style = style
        self.scope = scope
    }

    /// The old symbol scales down, the new one up.
    public var downUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: .downUp, scope: scope) }
    /// Both scale up.
    public var upUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: .upUp, scope: scope) }
    /// The old symbol goes at once, the new one scales up.
    public var offUp: ReplaceSymbolEffect { ReplaceSymbolEffect(style: .offUp, scope: scope) }
    public var byLayer: ReplaceSymbolEffect { ReplaceSymbolEffect(style: style, scope: .byLayer) }
    public var wholeSymbol: ReplaceSymbolEffect { ReplaceSymbolEffect(style: style, scope: .wholeSymbol) }
}

@available(macOS 14.0, *)
extension SymbolEffect where Self == ReplaceSymbolEffect {
    /// A replacement.
    public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}

@available(macOS 14.0, *)
extension ContentTransitionSymbolEffect where Self == ReplaceSymbolEffect {
    /// A replacement.
    public static var replace: ReplaceSymbolEffect { ReplaceSymbolEffect() }
}
