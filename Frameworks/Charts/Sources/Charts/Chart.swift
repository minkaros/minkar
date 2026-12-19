// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Charts: the chart, its content and the values it plots. Names and
// signatures come from the symbols the designated apps import and from the
// public documentation (Docs/SwiftUI.md). For now every entry point is a
// noisy stub (Docs/SwiftUI.md, decision 4): the chart draws nothing.

import Foundation
import CoreGraphics
import SwiftUI

/// Says once that something is not done yet (Minkar's noisy stubs).
enum Stub {
    nonisolated(unsafe) private static var warned: Set<String> = []
    private static let lock = NSLock()

    static func warnOnce(_ what: String) {
        lock.lock()
        let first = warned.insert(what).inserted
        lock.unlock()
        if first {
            NSLog("Charts: %@ (not implemented yet, noisy stub)", what)
        }
    }
}

/// What a chart is made of: marks and their modifiers.
public protocol ChartContent {}

/// A value a chart can plot.
public protocol Plottable {
    associatedtype PrimitivePlottable
    var primitivePlottable: PrimitivePlottable { get }
    init?(primitivePlottable: PrimitivePlottable)
}

extension Double: Plottable {
    public var primitivePlottable: Double { self }
    public init?(primitivePlottable: Double) { self = primitivePlottable }
}

extension Int: Plottable {
    public var primitivePlottable: Int { self }
    public init?(primitivePlottable: Int) { self = primitivePlottable }
}

/// A value plotted on a chart, with the label of what it measures.
public struct PlottableValue<Value: Plottable> {
    internal var label: String
    internal var value: Value

    public static func value<S: StringProtocol>(_ label: S, _ value: Value) -> PlottableValue<Value> {
        PlottableValue(label: String(label), value: value)
    }
}

/// Two pieces of content one after the other, as the content builders make
/// them.
@frozen public struct BuilderPair<First, Second> {
    @usableFromInline internal var first: First
    @usableFromInline internal var second: Second
    @inlinable internal init(first: First, second: Second) {
        self.first = first
        self.second = second
    }
}

extension BuilderPair: ChartContent where First: ChartContent, Second: ChartContent {}

extension ForEach: ChartContent where Content: ChartContent {}

extension ChartContent {
    /// Identifies the protocol to the content builders.
    public static var conformanceToChartContent: UnsafeRawPointer {
        Conformance.chartContent
    }

    /// Fills the content's marks with a style.
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some ChartContent {
        Stub.warnOnce("ChartContent.foregroundStyle(_:)")
        return self
    }

    /// Strokes the content's lines with a style.
    public func lineStyle(_ style: StrokeStyle) -> some ChartContent {
        Stub.warnOnce("ChartContent.lineStyle(_:)")
        return self
    }
}

enum Conformance {
    nonisolated(unsafe) static let chartContent = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))
    nonisolated(unsafe) static let axisMark = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))
}

/// Builds a chart's content from the marks listed in a closure.
@resultBuilder public enum ChartContentBuilder {
    @inlinable public static func buildBlock<C: ChartContent>(_ content: C) -> C { content }
    @inlinable public static func buildBlock<C0: ChartContent, C1: ChartContent>(_ c0: C0, _ c1: C1) -> BuilderPair<C0, C1> {
        BuilderPair(first: c0, second: c1)
    }
    @inlinable public static func buildBlock<C0: ChartContent, C1: ChartContent, C2: ChartContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> BuilderPair<BuilderPair<C0, C1>, C2> {
        BuilderPair(first: BuilderPair(first: c0, second: c1), second: c2)
    }
}

/// A view that draws a chart.
public struct Chart<Content: ChartContent>: View {
    internal var content: Content

    public init(@ChartContentBuilder content: () -> Content) {
        Stub.warnOnce("Chart")
        self.content = content()
    }

    public var body: some View {
        EmptyView()
    }
}

/// Where a chart's values lie in the view that shows it.
public struct ChartProxy {
    internal init() {}

    /// The horizontal position of a value, in the chart's plot area.
    public func position<P: Plottable>(forX value: P) -> CGFloat? {
        Stub.warnOnce("ChartProxy.position(forX:)")
        return nil
    }
}

extension View {
    /// Puts a view over the chart, given where its values lie.
    public func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        Stub.warnOnce("View.chartOverlay(alignment:content:)")
        return self
    }

    /// The chart's horizontal axis.
    public func chartXAxis<C: AxisContent>(@AxisContentBuilder content: () -> C) -> some View {
        Stub.warnOnce("View.chartXAxis(content:)")
        return self
    }

    /// The value selected on the horizontal axis.
    public func chartXSelection<P: Plottable>(value: Binding<P?>) -> some View {
        Stub.warnOnce("View.chartXSelection(value:)")
        return self
    }
}
