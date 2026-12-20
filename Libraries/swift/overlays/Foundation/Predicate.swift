// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 23 (14.0): Predicate and the expressions the #Predicate macro
// builds (PredicateExpressions). Minkar's own, written from the public
// documentation of Foundation's Swift API and the names (demangled) of the
// symbols UTM imports (group cr/cyberduck-skim-swift, 19 Dec 2026): each
// expression is a value that evaluates against the predicate's bindings,
// the values given to evaluate(_:) for its variables.
//
// Not here yet: archiving predicates (StandardPredicateExpression is not
// Codable in Minkar), and the expressions no designated app builds.

@_exported import Foundation

/// An expression of a predicate: evaluated against the bindings of the
/// predicate's variables.
@available(macOS 14.0, *)
public protocol PredicateExpression<Output> {
    associatedtype Output
    func evaluate(_ bindings: PredicateBindings) throws -> Output
}

/// An expression of the kinds Foundation defines (the ones a predicate is
/// made of).
@available(macOS 14.0, *)
public protocol StandardPredicateExpression<Output>: PredicateExpression {}

/// The error a predicate's evaluation throws.
@available(macOS 14.0, *)
public struct PredicateError: Error, Hashable, CustomDebugStringConvertible {
    internal enum _Error: Hashable {
        case undefinedVariable
        case forceUnwrapFailure(String?)
        case forceCastFailure(String?)
        case invalidInput(String?)
    }

    internal let _error: _Error

    internal init(_ error: _Error) {
        _error = error
    }

    public var debugDescription: String {
        switch _error {
        case .undefinedVariable: return "Encountered an undefined variable"
        case .forceUnwrapFailure(let s): return s ?? "Attempted to force unwrap a nil value"
        case .forceCastFailure(let s): return s ?? "Attempted to force cast a value to an incompatible type"
        case .invalidInput(let s): return s ?? "The input was invalid"
        }
    }

    public static let undefinedVariable = PredicateError(.undefinedVariable)
    public static let forceUnwrapFailure = PredicateError(.forceUnwrapFailure(nil))
    public static let forceCastFailure = PredicateError(.forceCastFailure(nil))
    public static let invalidInput = PredicateError(.invalidInput(nil))
}

/// The values a predicate's variables have while it is evaluated.
@available(macOS 14.0, *)
public struct PredicateBindings {
    internal var storage: [(id: PredicateExpressions.VariableID, value: Any)]

    public init<each T>(_ value: repeat (PredicateExpressions.Variable<each T>, each T)) {
        storage = []
        repeat storage.append(((each value).0.key, (each value).1))
    }

    public subscript<T>(_ variable: PredicateExpressions.Variable<T>) -> T? {
        get {
            for (id, value) in storage where id == variable.key {
                return value as? T
            }
            return nil
        }
        set {
            storage.removeAll { $0.id == variable.key }
            if let newValue {
                storage.append((variable.key, newValue))
            }
        }
    }

    public func binding<T>(_ variable: PredicateExpressions.Variable<T>, to value: T) -> PredicateBindings {
        var result = self
        result[variable] = value
        return result
    }
}

/// A logical condition on values of the input types: true or false for
/// each set of inputs.
@available(macOS 14.0, *)
public struct Predicate<each Input> {
    public let expression: any StandardPredicateExpression<Bool>
    public let variable: (repeat PredicateExpressions.Variable<each Input>)

    /// The predicate the closure builds from a variable for each input.
    public init(_ builder: (repeat PredicateExpressions.Variable<each Input>) -> any StandardPredicateExpression<Bool>) {
        self.variable = (repeat PredicateExpressions.Variable<each Input>())
        self.expression = builder(repeat each variable)
    }

    /// Whether the inputs satisfy the predicate.
    public func evaluate(_ input: repeat each Input) throws -> Bool {
        try expression.evaluate(PredicateBindings(repeat (each variable, each input)))
    }
}

/// The expressions a predicate is made of, and the functions the
/// #Predicate macro builds them with (build_...).
@available(macOS 14.0, *)
public enum PredicateExpressions {}

// MARK: - Variables and values

@available(macOS 14.0, *)
extension PredicateExpressions {
    /// What tells one variable from another.
    public struct VariableID: Hashable, Codable, Sendable {
        internal let id: UInt

        private static let counter = _VariableCounter()

        public init() {
            id = Self.counter.next()
        }
    }

    /// A variable of the predicate: its value is the input bound to it.
    public struct Variable<Output>: StandardPredicateExpression {
        public let key: VariableID

        public init() {
            key = VariableID()
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Output {
            guard let value = bindings[self] else {
                throw PredicateError.undefinedVariable
            }
            return value
        }
    }

    /// A constant value.
    public struct Value<Output>: PredicateExpression {
        public let value: Output

        public init(_ value: Output) {
            self.value = value
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Output {
            value
        }
    }

    /// The value at a key path of the root's value.
    public struct KeyPath<Root: PredicateExpression, Output>: PredicateExpression {
        public let root: Root
        public let keyPath: Swift.KeyPath<Root.Output, Output>

        public init(root: Root, keyPath: Swift.KeyPath<Root.Output, Output>) {
            self.root = root
            self.keyPath = keyPath
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Output {
            try root.evaluate(bindings)[keyPath: keyPath]
        }
    }

    public static func build_Arg<T>(_ arg: T) -> Value<T> {
        Value(arg)
    }

    public static func build_Arg<T: PredicateExpression>(_ arg: T) -> T {
        arg
    }

    public static func build_KeyPath<Root, Output>(root: Root, keyPath: Swift.KeyPath<Root.Output, Output>) -> KeyPath<Root, Output> {
        KeyPath(root: root, keyPath: keyPath)
    }
}

/// Variable identifiers, unique in the process.
internal final class _VariableCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var last: UInt = 0

    func next() -> UInt {
        lock.lock()
        defer { lock.unlock() }
        last += 1
        return last
    }
}

@available(macOS 14.0, *)
extension PredicateExpressions.Value: StandardPredicateExpression where Output: Codable {}

@available(macOS 14.0, *)
extension PredicateExpressions.KeyPath: StandardPredicateExpression where Root: StandardPredicateExpression {}

// MARK: - Equality and comparison

@available(macOS 14.0, *)
extension PredicateExpressions {
    /// Whether the two sides are equal.
    public struct Equal<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression
    where LHS.Output == RHS.Output, LHS.Output: Equatable {
        public typealias Output = Bool
        public let lhs: LHS
        public let rhs: RHS

        public init(lhs: LHS, rhs: RHS) {
            self.lhs = lhs
            self.rhs = rhs
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            try lhs.evaluate(bindings) == rhs.evaluate(bindings)
        }
    }

    /// Whether the two sides differ.
    public struct NotEqual<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression
    where LHS.Output == RHS.Output, LHS.Output: Equatable {
        public typealias Output = Bool
        public let lhs: LHS
        public let rhs: RHS

        public init(lhs: LHS, rhs: RHS) {
            self.lhs = lhs
            self.rhs = rhs
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            try lhs.evaluate(bindings) != rhs.evaluate(bindings)
        }
    }

    /// How a comparison compares.
    public enum ComparisonOperator: Codable, Sendable {
        case lessThan, lessThanOrEqual, greaterThan, greaterThanOrEqual
    }

    /// The two sides compared by the operator.
    public struct Comparison<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression
    where LHS.Output == RHS.Output, LHS.Output: Comparable {
        public typealias Output = Bool
        public let op: ComparisonOperator
        public let lhs: LHS
        public let rhs: RHS

        public init(lhs: LHS, rhs: RHS, op: ComparisonOperator) {
            self.lhs = lhs
            self.rhs = rhs
            self.op = op
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            let a = try lhs.evaluate(bindings)
            let b = try rhs.evaluate(bindings)
            switch op {
            case .lessThan: return a < b
            case .lessThanOrEqual: return a <= b
            case .greaterThan: return a > b
            case .greaterThanOrEqual: return a >= b
            }
        }
    }

    public static func build_Equal<LHS, RHS>(lhs: LHS, rhs: RHS) -> Equal<LHS, RHS> {
        Equal(lhs: lhs, rhs: rhs)
    }

    public static func build_NotEqual<LHS, RHS>(lhs: LHS, rhs: RHS) -> NotEqual<LHS, RHS> {
        NotEqual(lhs: lhs, rhs: rhs)
    }

    public static func build_Comparison<LHS, RHS>(lhs: LHS, rhs: RHS, op: ComparisonOperator) -> Comparison<LHS, RHS> {
        Comparison(lhs: lhs, rhs: rhs, op: op)
    }
}

@available(macOS 14.0, *)
extension PredicateExpressions.Equal: StandardPredicateExpression
where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}

@available(macOS 14.0, *)
extension PredicateExpressions.NotEqual: StandardPredicateExpression
where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}

@available(macOS 14.0, *)
extension PredicateExpressions.Comparison: StandardPredicateExpression
where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}

// MARK: - Strings

@available(macOS 14.0, *)
extension PredicateExpressions {
    /// Whether the root's string contains the other, as a search shown to
    /// the user does (localizedStandardContains: ignoring case and
    /// diacritics, in the current locale).
    public struct StringLocalizedStandardContains<Root: PredicateExpression, Other: PredicateExpression>: PredicateExpression
    where Root.Output: StringProtocol, Other.Output: StringProtocol {
        public typealias Output = Bool
        public let root: Root
        public let other: Other

        public init(root: Root, other: Other) {
            self.root = root
            self.other = other
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            try String(root.evaluate(bindings)).localizedStandardContains(String(other.evaluate(bindings)))
        }
    }

    public static func build_localizedStandardContains<Root, Other>(_ root: Root, _ other: Other) -> StringLocalizedStandardContains<Root, Other> {
        StringLocalizedStandardContains(root: root, other: other)
    }
}

@available(macOS 14.0, *)
extension PredicateExpressions.StringLocalizedStandardContains: StandardPredicateExpression
where Root: StandardPredicateExpression, Other: StandardPredicateExpression {}

// MARK: - Logic

@available(macOS 14.0, *)
extension PredicateExpressions {
    /// Both sides true (the right one evaluated only when the left is).
    public struct Conjunction<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression
    where LHS.Output == Bool, RHS.Output == Bool {
        public typealias Output = Bool
        public let lhs: LHS
        public let rhs: RHS

        public init(lhs: LHS, rhs: RHS) {
            self.lhs = lhs
            self.rhs = rhs
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            try lhs.evaluate(bindings) && rhs.evaluate(bindings)
        }
    }

    /// Either side true (the right one evaluated only when the left is not).
    public struct Disjunction<LHS: PredicateExpression, RHS: PredicateExpression>: PredicateExpression
    where LHS.Output == Bool, RHS.Output == Bool {
        public typealias Output = Bool
        public let lhs: LHS
        public let rhs: RHS

        public init(lhs: LHS, rhs: RHS) {
            self.lhs = lhs
            self.rhs = rhs
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            try lhs.evaluate(bindings) || rhs.evaluate(bindings)
        }
    }

    /// The opposite of the wrapped expression.
    public struct Negation<Wrapped: PredicateExpression>: PredicateExpression where Wrapped.Output == Bool {
        public typealias Output = Bool
        public let wrapped: Wrapped

        public init(_ wrapped: Wrapped) {
            self.wrapped = wrapped
        }

        public func evaluate(_ bindings: PredicateBindings) throws -> Bool {
            try !wrapped.evaluate(bindings)
        }
    }

    public static func build_Conjunction<LHS, RHS>(lhs: LHS, rhs: RHS) -> Conjunction<LHS, RHS> {
        Conjunction(lhs: lhs, rhs: rhs)
    }

    public static func build_Disjunction<LHS, RHS>(lhs: LHS, rhs: RHS) -> Disjunction<LHS, RHS> {
        Disjunction(lhs: lhs, rhs: rhs)
    }

    public static func build_Negation<T>(_ wrapped: T) -> Negation<T> {
        Negation(wrapped)
    }
}

@available(macOS 14.0, *)
extension PredicateExpressions.Conjunction: StandardPredicateExpression
where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}

@available(macOS 14.0, *)
extension PredicateExpressions.Disjunction: StandardPredicateExpression
where LHS: StandardPredicateExpression, RHS: StandardPredicateExpression {}

@available(macOS 14.0, *)
extension PredicateExpressions.Negation: StandardPredicateExpression where Wrapped: StandardPredicateExpression {}

// MARK: - Filtering

@available(macOS 14.0, *)
extension Sequence {
    /// The elements the predicate is true for, in order.
    public func filter(_ predicate: Predicate<Element>) throws -> [Element] {
        try filter { try predicate.evaluate($0) }
    }
}
