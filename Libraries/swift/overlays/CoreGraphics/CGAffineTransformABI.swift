// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The CoreGraphics overlay's API that takes a CGAffineTransform, under the
// names the designated apps' binaries import (~/importados-swift.tsv of the
// swift-overlays group, 17 Dec 2026). Minkar's CGAffineTransform.h
// declares the type as a typedef of an untagged struct, which Swift
// mangles So17CGAffineTransforma; the apps spell it So17CGAffineTransformV,
// a tagged struct. The layout is the same (six CGFloats), so these carry
// the apps' names with @_silgen_name and call Swift 5.4's methods (same
// calling convention: methods of an extension, self in the self register;
// a static method of a struct gets no metatype), behind the MinkarABI SPI.
// Tagging the struct in the header would make Swift 5.4's own methods
// export these names; the header is CoreGraphics's (Frameworks/CoreGraphics).

@_exported import CoreGraphics

extension CGAffineTransform {
    @_spi(MinkarABI)
    @_silgen_name("$sSo17CGAffineTransformV12CoreGraphicsE2eeoiySbAB_ABtFZ")
    public static func _minkarEqual(_ lhs: CGAffineTransform, _ rhs: CGAffineTransform) -> Bool {
        return lhs == rhs
    }
}

extension CGMutablePath {
    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE03addB0_9transformySo06CGPathC0a_So17CGAffineTransformVtF")
    public func _minkarAddPath(_ path: CGPath, transform: CGAffineTransform) {
        addPath(path, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE10addEllipse2in9transformySo6CGRectV_So17CGAffineTransformVtF")
    public func _minkarAddEllipse(in rect: CGRect, transform: CGAffineTransform) {
        addEllipse(in: rect, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE4move2to9transformySo7CGPointV_So17CGAffineTransformVtF")
    public func _minkarMove(to point: CGPoint, transform: CGAffineTransform) {
        move(to: point, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE6addArc11tangent1End08tangent2I06radius9transformySo7CGPointV_AjC7CGFloatVSo17CGAffineTransformVtF")
    public func _minkarAddArc(tangent1End: CGPoint, tangent2End: CGPoint, radius: CGFloat,
                              transform: CGAffineTransform) {
        addArc(tangent1End: tangent1End, tangent2End: tangent2End, radius: radius, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE7addLine2to9transformySo7CGPointV_So17CGAffineTransformVtF")
    public func _minkarAddLine(to point: CGPoint, transform: CGAffineTransform) {
        addLine(to: point, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE7addRect_9transformySo6CGRectV_So17CGAffineTransformVtF")
    public func _minkarAddRect(_ rect: CGRect, transform: CGAffineTransform) {
        addRect(rect, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE8addCurve2to8control18control29transformySo7CGPointV_A2JSo17CGAffineTransformVtF")
    public func _minkarAddCurve(to end: CGPoint, control1: CGPoint, control2: CGPoint,
                                transform: CGAffineTransform) {
        addCurve(to: end, control1: control1, control2: control2, transform: transform)
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo16CGMutablePathRefa12CoreGraphicsE8addLines7between9transformySaySo7CGPointVG_So17CGAffineTransformVtF")
    public func _minkarAddLines(between points: [CGPoint], transform: CGAffineTransform) {
        addLines(between: points, transform: transform)
    }
}
