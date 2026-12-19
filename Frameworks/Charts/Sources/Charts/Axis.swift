// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Charts' axes: their marks and where they go (noisy stubs for now: see
// Chart.swift).

import CoreGraphics
import SwiftUI

/// What an axis is made of.
public protocol AxisContent {}

/// A mark an axis draws at each of its values: a grid line, a tick, a label.
public protocol AxisMark {}

extension AxisMark {
    /// Identifies the protocol to the axis builders.
    public static var conformanceToAxisMark: UnsafeRawPointer {
        Conformance.axisMark
    }
}

extension BuilderPair: AxisMark where First: AxisMark, Second: AxisMark {}

/// Builds an axis from the marks listed in a closure.
@resultBuilder public enum AxisContentBuilder {
    @inlinable public static func buildBlock<C: AxisContent>(_ content: C) -> C { content }
}

/// Builds an axis's marks from those listed in a closure.
@resultBuilder public enum AxisMarkBuilder {
    @inlinable public static func buildBlock<M: AxisMark>(_ mark: M) -> M { mark }
    @inlinable public static func buildBlock<M0: AxisMark, M1: AxisMark>(_ m0: M0, _ m1: M1) -> BuilderPair<M0, M1> {
        BuilderPair(first: m0, second: m1)
    }
    @inlinable public static func buildBlock<M0: AxisMark, M1: AxisMark, M2: AxisMark>(_ m0: M0, _ m1: M1, _ m2: M2) -> BuilderPair<BuilderPair<M0, M1>, M2> {
        BuilderPair(first: BuilderPair(first: m0, second: m1), second: m2)
    }
}

/// Which marks an axis shows.
public struct AxisMarkPreset {
    internal var kind: Int
    public static var automatic: AxisMarkPreset { AxisMarkPreset(kind: 0) }
}

/// Where an axis's marks go.
public struct AxisMarkPosition {
    internal var kind: Int
    public static var automatic: AxisMarkPosition { AxisMarkPosition(kind: 0) }
}

/// The values an axis marks.
public struct AxisMarkValues {
    internal var kind: Int
    public static var automatic: AxisMarkValues { AxisMarkValues(kind: 0) }
}

/// How an axis's labels that overlap are resolved.
public struct AxisValueLabelCollisionResolution {
    internal var kind: Int
    public static var automatic: AxisValueLabelCollisionResolution { AxisValueLabelCollisionResolution(kind: 0) }
}

/// Which way an axis's labels are written.
public struct AxisValueLabelOrientation {
    internal var kind: Int
    public static var automatic: AxisValueLabelOrientation { AxisValueLabelOrientation(kind: 0) }
}

/// A value an axis marks.
public struct AxisValue {
    internal var value: Any

    /// The value as a type, if it is one.
    public func `as`<P: Plottable>(_ type: P.Type) -> P? {
        value as? P
    }
}

/// The marks an axis draws at its values.
public struct AxisMarks<Content: AxisMark>: AxisContent {
    internal var content: (AxisValue) -> Content

    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic,
                values: AxisMarkValues = .automatic,
                @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        Stub.warnOnce("AxisMarks")
        self.content = content
    }
}

/// A grid line across the plot at an axis's value.
public struct AxisGridLine: AxisMark {
    internal var centered: Bool?
    internal var stroke: StrokeStyle?

    public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) {
        Stub.warnOnce("AxisGridLine")
        self.centered = centered
        self.stroke = stroke
    }
}

/// A tick on an axis at its value.
public struct AxisTick: AxisMark {
    /// How long the tick is.
    public struct Length {
        internal var kind: Int
        public static var automatic: Length { Length(kind: 0) }
    }

    internal var centered: Bool?
    internal var length: Length
    internal var stroke: StrokeStyle?

    public init(centered: Bool? = nil, length: Length = .automatic, stroke: StrokeStyle? = nil) {
        Stub.warnOnce("AxisTick")
        self.centered = centered
        self.length = length
        self.stroke = stroke
    }
}

/// The label of an axis's value.
public struct AxisValueLabel<Content: View>: AxisMark {
    internal var content: Content

    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
                collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic,
                horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil,
                @ViewBuilder content: () -> Content) {
        Stub.warnOnce("AxisValueLabel")
        self.content = content()
    }
}
