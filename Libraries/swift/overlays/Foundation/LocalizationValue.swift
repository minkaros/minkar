// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 21 (12.0): String.LocalizationValue, a localizable string's key
// written with interpolations. Minkar's own, written from the public
// documentation of Foundation's Swift API, for the symbols the designated
// apps' binaries import (~/importados-swift.tsv of the swift-overlays
// group, 17 Dec 2026): the key is the literal text with %@ where a string
// is interpolated, and the interpolated strings are its arguments.
//
// Added for cr/iterm2-libs (18 Dec 2026, ~/iterm2-libs-importados.tsv): a
// number interpolated with a format specifier (_FormatSpecifiable; Int and
// Int32 conform, with %lld and %d), and String(localized:defaultValue:
// table:bundle:locale:comment:), which looks the key up in the bundle's
// table and formats what it finds with the interpolated values.

@_exported import Foundation

@available(macOS 12.0, *)
extension String {
    /// A localizable string's key and the values interpolated in it.
    public struct LocalizationValue: Equatable, Hashable, ExpressibleByStringInterpolation {
        internal var key: String
        internal var arguments: [_LocalizationArgument]

        /// The key `value`, with no arguments.
        public init(_ value: String) {
            self.key = value
            self.arguments = []
        }

        public init(stringLiteral value: String) {
            self.init(value)
        }

        public init(stringInterpolation: StringInterpolation) {
            self.key = stringInterpolation.key
            self.arguments = stringInterpolation.arguments
        }

        /// A key being written: literal text and interpolated values.
        public struct StringInterpolation: StringInterpolationProtocol {
            internal var key: String
            internal var arguments: [_LocalizationArgument]

            public init(literalCapacity: Int, interpolationCount: Int) {
                self.key = ""
                self.key.reserveCapacity(literalCapacity + 2 * interpolationCount)
                self.arguments = []
                self.arguments.reserveCapacity(interpolationCount)
            }

            public mutating func appendLiteral(_ literal: String) {
                // A literal % is written %% in a format key.
                key += literal.replacingOccurrences(of: "%", with: "%%")
            }

            public mutating func appendInterpolation(_ string: String) {
                key += "%@"
                arguments.append(.string(string))
            }

            /// A value written with `specifier` (a printf format).
            public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) {
                key += specifier
                arguments.append(_LocalizationArgument(value._arg))
            }

            /// A place for a value given later, written with `specifier`
            /// (group cr/cyberduck-skim-swift, 19 Dec 2026): the key
            /// keeps the specifier, and the string made from it is the
            /// localized format, its values still to be given.
            @available(macOS 13.0, *)
            public mutating func appendInterpolation(placeholder: Placeholder, specifier: String) {
                key += specifier
                arguments.append(.placeholder)
            }
        }

        /// The kind of value a placeholder stands for.
        @available(macOS 13.0, *)
        public enum Placeholder: Hashable, Sendable {
            case int, uint, float, double, object
        }
    }

    /// The localized string of `keyAndValue` in `table` of `bundle` (the
    /// main bundle when nil), `defaultValue` when the table lacks it,
    /// formatted with the default value's interpolated values.
    public init(localized keyAndValue: StaticString, defaultValue: String.LocalizationValue,
                table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current,
                comment: StaticString? = nil) {
        let key = keyAndValue.description
        let format = (bundle ?? Bundle.main).localizedString(forKey: key, value: defaultValue.key, table: table)
        self = _localizedFormat(format, defaultValue.arguments, locale)
    }
}

/// A localized format with its interpolated values written in; as it is
/// when it has none, or a placeholder (its values are given later).
internal func _localizedFormat(_ format: String, _ arguments: [_LocalizationArgument], _ locale: Locale) -> String {
    if arguments.isEmpty || arguments.contains(.placeholder) {
        return format
    }
    return String(format: format, locale: locale, arguments: arguments.map { $0.cVarArg })
}

/// A value a format specifier can write (Int, Int32).
public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: _Arg { get }
    var _specifier: String { get }
}

extension Int: _FormatSpecifiable {
    public var _arg: Int64 { return Int64(self) }
    public var _specifier: String { return "%lld" }
}

extension Int32: _FormatSpecifiable {
    public var _arg: Int32 { return self }
    public var _specifier: String { return "%d" }
}

/// An interpolated value, kept so the value stays Hashable.
internal enum _LocalizationArgument: Hashable {
    case string(String)
    case signed(Int64)
    case unsigned(UInt64)
    case double(Double)
    case placeholder

    init(_ value: CVarArg) {
        switch value {
        case let v as Int64: self = .signed(v)
        case let v as Int32: self = .signed(Int64(v))
        case let v as Int: self = .signed(Int64(v))
        case let v as UInt64: self = .unsigned(v)
        case let v as UInt32: self = .unsigned(UInt64(v))
        case let v as UInt: self = .unsigned(UInt64(v))
        case let v as Double: self = .double(v)
        case let v as Float: self = .double(Double(v))
        default: self = .string(String(describing: value))
        }
    }

    var cVarArg: CVarArg {
        switch self {
        case .string(let s): return s as NSString
        case .signed(let v): return v
        case .unsigned(let v): return v
        case .double(let v): return v
        case .placeholder: return "" as NSString
        }
    }
}
