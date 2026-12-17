// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 21 (12.0): sort comparators. Minkar's own, written from the public
// documentation of Foundation's Swift API (SortOrder, SortComparator,
// KeyPathComparator, String.StandardComparator, sort(using:)), for the
// symbols the designated apps' binaries import (~/importados-swift.tsv of
// the swift-overlays group, 17 Dec 2026).

@_exported import Foundation

/// The order of a sort.
@available(macOS 12.0, *)
public enum SortOrder: Codable, Hashable {
    /// Ascending: the smaller value first.
    case forward
    /// Descending: the larger value first.
    case reverse
}

/// A comparison of two values in an order, for sorting.
@available(macOS 12.0, *)
public protocol SortComparator: Hashable {
    associatedtype Compared

    /// How `lhs` and `rhs` compare in this comparator's order.
    func compare(_ lhs: Compared, _ rhs: Compared) -> ComparisonResult

    /// The order the comparator sorts in.
    var order: SortOrder { get set }
}

extension ComparisonResult {
    internal func minkarOrdered(_ order: SortOrder) -> ComparisonResult {
        guard order == .reverse else { return self }
        switch self {
        case .orderedAscending: return .orderedDescending
        case .orderedDescending: return .orderedAscending
        case .orderedSame: return .orderedSame
        @unknown default: return self
        }
    }
}

/// Compares values by the value at a key path.
@available(macOS 12.0, *)
public struct KeyPathComparator<Compared>: SortComparator {
    /// The key path to the value compared.
    public let keyPath: PartialKeyPath<Compared>
    public var order: SortOrder
    private let compareValues: (Compared, Compared) -> ComparisonResult

    /// Compares by the value at `keyPath`, in `order`.
    public init<Value: Comparable>(_ keyPath: KeyPath<Compared, Value>, order: SortOrder = .forward) {
        self.keyPath = keyPath
        self.order = order
        self.compareValues = { lhs, rhs in
            let a = lhs[keyPath: keyPath], b = rhs[keyPath: keyPath]
            return a < b ? .orderedAscending : (b < a ? .orderedDescending : .orderedSame)
        }
    }

    public func compare(_ lhs: Compared, _ rhs: Compared) -> ComparisonResult {
        return compareValues(lhs, rhs).minkarOrdered(order)
    }

    public static func == (lhs: KeyPathComparator, rhs: KeyPathComparator) -> Bool {
        return lhs.keyPath == rhs.keyPath && lhs.order == rhs.order
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(keyPath)
        hasher.combine(order)
    }
}

@available(macOS 12.0, *)
extension String {
    /// Compares strings as the user expects to see them sorted.
    public struct StandardComparator: SortComparator, Codable {
        internal enum Kind: UInt8, Codable { case lexical, localizedStandard, localized }
        internal let kind: Kind
        public var order: SortOrder

        internal init(kind: Kind, order: SortOrder = .forward) {
            self.kind = kind
            self.order = order
        }

        /// Compares by code points.
        public static var lexical: StandardComparator { return StandardComparator(kind: .lexical) }

        /// Compares as lists of file names sort them, numbers by value
        /// (localizedStandardCompare(_:)).
        public static var localizedStandard: StandardComparator {
            return StandardComparator(kind: .localizedStandard)
        }

        /// Compares in the current locale (localizedCompare(_:)).
        public static var localized: StandardComparator { return StandardComparator(kind: .localized) }

        public func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
            let result: ComparisonResult
            switch kind {
            case .lexical: result = lhs < rhs ? .orderedAscending : (rhs < lhs ? .orderedDescending : .orderedSame)
            case .localizedStandard: result = lhs.localizedStandardCompare(rhs)
            case .localized: result = lhs.localizedCompare(rhs)
            }
            return result.minkarOrdered(order)
        }
    }
}

@available(macOS 12.0, *)
extension MutableCollection where Self: RandomAccessCollection {
    /// Sorts the collection in place by `comparator`.
    public mutating func sort<Comparator: SortComparator>(using comparator: Comparator)
        where Comparator.Compared == Element {
        sort { comparator.compare($0, $1) == .orderedAscending }
    }

    /// Sorts the collection in place by the first of `comparators` that
    /// tells two elements apart.
    public mutating func sort<S: Sequence, Comparator: SortComparator>(using comparators: S)
        where S.Element == Comparator, Element == Comparator.Compared {
        let all = Array(comparators)
        sort { lhs, rhs in
            for comparator in all {
                switch comparator.compare(lhs, rhs) {
                case .orderedAscending: return true
                case .orderedDescending: return false
                default: continue
                }
            }
            return false
        }
    }
}
