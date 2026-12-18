// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit

/// A color.
@frozen public struct Color: Hashable, ShapeStyle, View {
    internal var provider: ColorBox
    internal init(nsColor: NSColor) { provider = ColorBox(nsColor) }
    public init(_ color: NSColor) { self.init(nsColor: color) }
    internal var nsColor: NSColor { provider.color }

    public static let red = Color(nsColor: .systemRed)
    public static let orange = Color(nsColor: .systemOrange)
    public static let yellow = Color(nsColor: .systemYellow)
    public static let green = Color(nsColor: .systemGreen)
    public static let blue = Color(nsColor: .systemBlue)
    public static let purple = Color(nsColor: .systemPurple)
    public static let pink = Color(nsColor: .systemPink)
    public static let gray = Color(nsColor: .systemGray)
    public static let black = Color(nsColor: .black)
    public static let white = Color(nsColor: .white)
    public static let clear = Color(nsColor: .clear)
    public static let primary = Color(nsColor: .labelColor)
    public static let secondary = Color(nsColor: .secondaryLabelColor)
    public static let accentColor = Color(nsColor: .controlAccentColor)

    public func opacity(_ opacity: Double) -> Color {
        Color(nsColor: nsColor.withAlphaComponent(nsColor.alphaComponent * CGFloat(opacity)))
    }
    public typealias Body = Never
}

extension Color: PrimitiveView {
    func makeNode() -> ViewNode {
        ViewNode(kind: .fill(nsColor))
    }
}

@usableFromInline internal final class ColorBox: Hashable {
    let color: NSColor
    init(_ color: NSColor) { self.color = color }
    @usableFromInline static func == (a: ColorBox, b: ColorBox) -> Bool { a.color.isEqual(b.color) }
    @usableFromInline func hash(into h: inout Hasher) { h.combine(color.hash) }
}

/// A font.
@frozen public struct Font: Hashable {
    internal var provider: FontBox
    internal init(_ make: @escaping () -> NSFont, key: String) { provider = FontBox(make, key: key) }
    internal var nsFont: NSFont { provider.make() }

    public static let largeTitle = Font({ .systemFont(ofSize: 26) }, key: "largeTitle")
    public static let title = Font({ .systemFont(ofSize: 22) }, key: "title")
    public static let headline = Font({ .boldSystemFont(ofSize: NSFont.systemFontSize) }, key: "headline")
    public static let body = Font({ .systemFont(ofSize: NSFont.systemFontSize) }, key: "body")
    public static let callout = Font({ .systemFont(ofSize: 12) }, key: "callout")
    public static let footnote = Font({ .systemFont(ofSize: 10) }, key: "footnote")
    public static let caption = Font({ .systemFont(ofSize: 10) }, key: "caption")
}

@usableFromInline internal final class FontBox: Hashable {
    let make: () -> NSFont
    let key: String
    init(_ make: @escaping () -> NSFont, key: String) { self.make = make; self.key = key }
    @usableFromInline static func == (a: FontBox, b: FontBox) -> Bool { a.key == b.key }
    @usableFromInline func hash(into h: inout Hasher) { h.combine(key) }
}
