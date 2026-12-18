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

@_exported import Foundation

@available(macOS 12.0, *)
extension String {
    /// A localizable string's key and the values interpolated in it.
    public struct LocalizationValue: Equatable, Hashable, ExpressibleByStringInterpolation {
        internal var key: String
        internal var arguments: [String]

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
            internal var arguments: [String]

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
                arguments.append(string)
            }
        }
    }
}
