// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Charts' marks (noisy stubs for now: see Chart.swift).

import CoreGraphics
import SwiftUI

/// A line across the chart at a value.
public struct RuleMark: ChartContent {
    internal var x: Any
    internal var yStart: CGFloat?
    internal var yEnd: CGFloat?

    public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil) {
        Stub.warnOnce("RuleMark")
        self.x = x
        self.yStart = yStart
        self.yEnd = yEnd
    }
}

/// A rectangle between two values on each axis.
public struct RectangleMark: ChartContent {
    internal var x: (Any, Any)
    internal var y: (Any, Any)

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>,
                                            yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        Stub.warnOnce("RectangleMark")
        self.x = (xStart, xEnd)
        self.y = (yStart, yEnd)
    }
}
