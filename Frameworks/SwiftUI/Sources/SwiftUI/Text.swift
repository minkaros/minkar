// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.

import Foundation

/// A value a localized string's interpolation can format with a specifier.
public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: _Arg { get }
    var _specifier: String { get }
}

// Foundation's _FormatSpecifiable already gives Int its _arg (Int64) and
// _specifier ("%lld"): the same ones serve here, and Int._Arg is Int64 for both.
extension Int: _FormatSpecifiable {}

extension Double: _FormatSpecifiable {
    public var _arg: Double { self }
    public var _specifier: String { "%lf" }
}

extension Float: _FormatSpecifiable {
    public var _arg: Float { self }
    public var _specifier: String { "%f" }
}

/// The key of a localized string, and its arguments.
@frozen public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation {
    internal var key: String
    internal var arguments: [CVarArgBox]
    public init(_ value: String) {
        key = value
        arguments = []
    }
    public init(stringLiteral value: String) { self.init(value) }
    public init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.key
        arguments = stringInterpolation.arguments
    }
    public static func == (a: LocalizedStringKey, b: LocalizedStringKey) -> Bool { a.key == b.key }

    /// A localized string's literal parts and arguments.
    public struct StringInterpolation: StringInterpolationProtocol {
        internal var key = ""
        internal var arguments: [CVarArgBox] = []
        public init(literalCapacity: Int, interpolationCount: Int) {
            key.reserveCapacity(literalCapacity + 2 * interpolationCount)
        }
        public mutating func appendLiteral(_ literal: String) {
            key += literal.replacingOccurrences(of: "%", with: "%%")
        }
        public mutating func appendInterpolation(_ string: String) {
            key += "%@"
            arguments.append(CVarArgBox(string as NSString))
        }
        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) {
            key += value._specifier
            arguments.append(CVarArgBox(value._arg))
        }
        public mutating func appendInterpolation<Subject: NSObject>(_ subject: Subject, formatter: Formatter? = nil) {
            key += "%@"
            arguments.append(CVarArgBox((formatter?.string(for: subject) ?? subject.description) as NSString))
        }
        public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) {
            key += specifier
            arguments.append(CVarArgBox(value._arg))
        }
    }

    internal func resolved(table: String?, bundle: Bundle?) -> String {
        let format = (bundle ?? .main).localizedString(forKey: key, value: key, table: table)
        return arguments.isEmpty ? format.replacingOccurrences(of: "%%", with: "%")
            : String(format: format, arguments: arguments.map(\.value))
    }
}

@usableFromInline internal struct CVarArgBox {
    let value: CVarArg
    init(_ value: CVarArg) { self.value = value }
}

/// Text that shows one or more lines.
@frozen public struct Text: Equatable, View {
    @usableFromInline internal var string: String
    public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) {
        string = key.resolved(table: tableName, bundle: bundle)
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ content: S) { string = String(content) }
    public init(verbatim content: String) { string = content }
    public typealias Body = Never
}

extension Text: PrimitiveView {
    func makeNode() -> ViewNode {
        let (string, style) = TextStyleSet.split(self.string)
        guard style != TextStyleSet() else { return ViewNode(kind: .text(string)) }
        return ViewNode(kind: .environment({ style.apply(to: &$0) }), children: [ViewNode(kind: .text(string))])
    }
}
