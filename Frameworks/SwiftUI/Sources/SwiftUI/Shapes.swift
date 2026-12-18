// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import AppKit
import CoreGraphics

/// A color, a gradient or another way to fill a shape.
public protocol ShapeStyle {}

internal extension ShapeStyle {
    func resolvedColor(in environment: EnvironmentValues) -> NSColor {
        if let color = self as? Color { return color.nsColor }
        return environment.foregroundColor?.nsColor ?? .labelColor
    }
}

/// A 2D shape.
public protocol Shape: View {
    func path(in rect: CGRect) -> Path
}

extension Shape {
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    @inlinable public func fill<S: ShapeStyle>(_ content: S, style: FillStyle = FillStyle()) -> _ShapeView<Self, S> {
        _ShapeView(shape: self, style: content, fillStyle: style)
    }
    @inlinable public func stroke(style: StrokeStyle) -> _StrokedShape<Self> {
        _StrokedShape(shape: self, style: style)
    }
    @inlinable public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle) -> some View {
        _StrokedShape(shape: self, style: style).fill(content)
    }
    @inlinable public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1) -> some View {
        stroke(content, style: StrokeStyle(lineWidth: lineWidth))
    }
}

/// The current foreground style.
@frozen public struct ForegroundStyle: ShapeStyle {
    @inlinable public init() {}
}

/// A path.
public struct Path {
    internal var cgPath: CGPath
    public init(_ path: CGPath) { cgPath = path }
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        let r = min(cornerRadius, rect.width / 2, rect.height / 2)
        cgPath = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }
}

/// How a rectangle's corners are rounded.
public enum RoundedCornerStyle: Equatable, Hashable {
    case circular
    case continuous
}

/// A rectangle with rounded corners.
@frozen public struct RoundedRectangle: Shape {
    public var cornerSize: CGSize
    public var style: RoundedCornerStyle
    @inlinable public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        self.cornerSize = cornerSize
        self.style = style
    }
    @inlinable public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {
        self.init(cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style)
    }
    public func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: cornerSize.width, style: style)
    }
}

/// How shapes are filled.
@frozen public struct FillStyle: Equatable {
    public var isEOFilled: Bool
    public var isAntialiased: Bool
    @inlinable public init(eoFill: Bool = false, antialiased: Bool = true) {
        isEOFilled = eoFill
        isAntialiased = antialiased
    }
}

/// How shapes are outlined.
@frozen public struct StrokeStyle: Equatable {
    public var lineWidth: CGFloat
    public var lineCap: CGLineCap
    public var lineJoin: CGLineJoin
    public var miterLimit: CGFloat
    public var dash: [CGFloat]
    public var dashPhase: CGFloat
    public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter,
                miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {
        self.lineWidth = lineWidth
        self.lineCap = lineCap
        self.lineJoin = lineJoin
        self.miterLimit = miterLimit
        self.dash = dash
        self.dashPhase = dashPhase
    }
}

/// A shape filled with a style.
@frozen public struct _ShapeView<Content: Shape, Style: ShapeStyle>: View {
    public var shape: Content
    public var style: Style
    public var fillStyle: FillStyle
    @inlinable public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
        self.fillStyle = fillStyle
    }
    public typealias Body = Never
}

extension _ShapeView: PrimitiveView {
    func makeNode() -> ViewNode {
        let shape = self.shape, style = self.style
        return ViewNode(kind: .shape({ shape.path(in: $0) }, fill: { style.resolvedColor(in: $0) }, stroke: nil))
    }
}

/// A shape's outline.
@frozen public struct _StrokedShape<S: Shape>: Shape {
    public var shape: S
    public var style: StrokeStyle
    @inlinable public init(shape: S, style: StrokeStyle) {
        self.shape = shape
        self.style = style
    }
    public func path(in rect: CGRect) -> Path {
        let p = shape.path(in: rect).cgPath
        return Path(p.copy(strokingWithWidth: style.lineWidth, lineCap: style.lineCap, lineJoin: style.lineJoin,
                           miterLimit: style.miterLimit))
    }
}

/// A shape outlined with a style, over a background.
@frozen public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Background: View>: View {
    public var shape: Content
    public var style: Style
    public var strokeStyle: StrokeStyle
    public var isAntialiased: Bool
    public var background: Background
    public init(shape: Content, style: Style, strokeStyle: StrokeStyle, isAntialiased: Bool, background: Background) {
        self.shape = shape
        self.style = style
        self.strokeStyle = strokeStyle
        self.isAntialiased = isAntialiased
        self.background = background
    }
    public typealias Body = Never
}

extension StrokeShapeView: PrimitiveView {
    func makeNode() -> ViewNode {
        let shape = self.shape, style = self.style, stroke = self.strokeStyle
        return ViewNode(kind: .layered(alignment: .center, mainIndex: 0), children: [
            ViewNode.make(background),
            ViewNode(kind: .shape({ shape.path(in: $0) }, fill: nil, stroke: ({ style.resolvedColor(in: $0) }, stroke)))])
    }
}
