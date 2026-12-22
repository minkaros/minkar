// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Modifiers tied to a view's life in its place: tasks, ids, subscriptions;
// and the flexible frame.

import Combine
import Foundation

// MARK: Tasks

/// Runs an action while its view is shown: started when the view enters its
/// place, cancelled when it leaves it.
@frozen public struct _TaskModifier: ViewModifier {
    @usableFromInline internal var action: @Sendable () async -> Void
    @usableFromInline internal var priority: TaskPriority
    @inlinable public init(priority: TaskPriority, action: @escaping @Sendable () async -> Void) {
        self.priority = priority
        self.action = action
    }
    public typealias Body = Never
}

/// The same, with a name and an executor preference.
public struct _TaskModifier2: ViewModifier {
    internal var action: @isolated(any) () async -> Void
    internal var priority: TaskPriority
    public init(name: String, executorPreference: (any TaskExecutor)?, priority: TaskPriority,
                action: __owned @escaping @isolated(any) () async -> Void) {
        self.action = action
        self.priority = priority
    }
    public typealias Body = Never
}

/// Runs an action while its view is shown, and again when a value changes.
@frozen public struct _TaskValueModifier<Value: Equatable>: ViewModifier {
    @usableFromInline internal var value: Value
    @usableFromInline internal var action: @Sendable () async -> Void
    @usableFromInline internal var priority: TaskPriority
    @inlinable public init(value: Value, priority: TaskPriority, action: @escaping @Sendable () async -> Void) {
        self.value = value
        self.priority = priority
        self.action = action
    }
    public typealias Body = Never
}

/// The same, with a name and an executor preference.
public struct _TaskValueModifier2<Value: Equatable>: ViewModifier {
    internal var value: Value
    internal var action: @isolated(any) () async -> Void
    internal var priority: TaskPriority
    public init(id value: Value, name: String, executorPreference: (any TaskExecutor)?, priority: TaskPriority,
                action: __owned @escaping @isolated(any) () async -> Void) {
        self.value = value
        self.action = action
        self.priority = priority
    }
    public typealias Body = Never
}

extension _TaskModifier: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        let action = self.action
        TaskBox.keep(id: nil as Int?, priority: priority) { await action() }
        return node
    }
}

extension _TaskModifier2: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        let action = self.action
        TaskBox.keep(id: nil as Int?, priority: priority) { await action() }
        return node
    }
}

extension _TaskValueModifier: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        let action = self.action
        TaskBox.keep(id: value, priority: priority) { await action() }
        return node
    }
}

extension _TaskValueModifier2: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        let action = self.action
        TaskBox.keep(id: value, priority: priority) { await action() }
        return node
    }
}

/// A view's task: kept in its place's storage, cancelled when the place
/// forgets it (the view left) or when its id changes.
internal final class TaskBox {
    let id: AnyHashable?
    private var task: Task<Void, Never>?

    private init(id: AnyHashable?, priority: TaskPriority, action: @escaping @Sendable () async -> Void) {
        self.id = id
        // Started on the main actor's next turn, after the render that made it.
        task = Task(priority: priority) { @MainActor in await action() }
    }

    deinit { task?.cancel() }

    static func keep<ID: Equatable>(id: ID?, priority: TaskPriority, action: @escaping @Sendable () async -> Void) {
        guard let context = MakeContext.current else {
            Task(priority: priority) { @MainActor in await action() }
            return
        }
        let slot = context.slot(-1)
        let key = id.map { AnyHashable(EquatableBox($0)) }
        if let kept = context.object(at: slot) as? TaskBox, kept.id == key { return }
        context.setObject(TaskBox(id: key, priority: priority, action: action), at: slot)
    }
}

/// An Equatable value as a hashable one (all hash alike; equality decides).
private struct EquatableBox<Value: Equatable>: Hashable {
    let value: Value
    init(_ value: Value) { self.value = value }
    static func == (a: Self, b: Self) -> Bool { a.value == b.value }
    func hash(into hasher: inout Hasher) {}
}

extension View {
    @inlinable public func task(priority: TaskPriority = .userInitiated, _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(_TaskModifier(priority: priority, action: action))
    }
    @inlinable public func task<T: Equatable>(id value: T, priority: TaskPriority = .userInitiated, _ action: @escaping @Sendable () async -> Void) -> some View {
        modifier(_TaskValueModifier(value: value, priority: priority, action: action))
    }
}

// MARK: Ids

/// A view with an explicit identity: a different id is a different view
/// (its states start again).
@frozen public struct IDView<Content: View, ID: Hashable>: View {
    public var content: Content
    public var id: ID
    @inlinable public init(_ content: Content, id: ID) {
        self.content = content
        self.id = id
    }
    public typealias Body = Never
}

extension IDView: PrimitiveView {
    func makeNode() -> ViewNode {
        ViewNode(kind: .identified(AnyHashable(id)), children: [ViewNode.make(content, id: AnyHashable(id))])
    }
}

extension View {
    @inlinable public func id<ID: Hashable>(_ id: ID) -> some View {
        IDView(self, id: id)
    }
}

// MARK: Subscriptions

/// A view that runs an action for each value a publisher sends while the
/// view is shown.
@frozen public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {
    public var content: Content
    public var publisher: PublisherType
    public var action: (PublisherType.Output) -> Void
    @inlinable public init(content: Content, publisher: PublisherType, action: @escaping (PublisherType.Output) -> Void) {
        self.content = content
        self.publisher = publisher
        self.action = action
    }
    public typealias Body = Never
}

extension SubscriptionView: PrimitiveView {
    func makeNode() -> ViewNode {
        if let context = MakeContext.current {
            let slot = context.slot(0)
            let box = context.object(at: slot) as? SubscriptionBox<PublisherType.Output> ?? {
                let made = SubscriptionBox<PublisherType.Output>()
                context.setObject(made, at: slot)
                made.cancellable = publisher.receive(on: DispatchQueue.main).sink { made.action?($0) }
                return made
            }()
            box.action = action
        }
        return ViewNode.make(content)
    }
}

private final class SubscriptionBox<Output> {
    var cancellable: AnyCancellable?
    var action: ((Output) -> Void)?
}

extension View {
    @inlinable public func onReceive<P: Publisher>(_ publisher: P, perform action: @escaping (P.Output) -> Void) -> some View where P.Failure == Never {
        SubscriptionView(content: self, publisher: publisher, action: action)
    }
}

// MARK: Flexible frames

/// A frame with minimum, ideal and maximum sizes.
@frozen public struct _FlexFrameLayout: ViewModifier {
    @usableFromInline internal var minWidth: CGFloat?
    @usableFromInline internal var idealWidth: CGFloat?
    @usableFromInline internal var maxWidth: CGFloat?
    @usableFromInline internal var minHeight: CGFloat?
    @usableFromInline internal var idealHeight: CGFloat?
    @usableFromInline internal var maxHeight: CGFloat?
    @usableFromInline internal var alignment: Alignment
    public init(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
                alignment: Alignment) {
        self.minWidth = minWidth
        self.idealWidth = idealWidth
        self.maxWidth = maxWidth
        self.minHeight = minHeight
        self.idealHeight = idealHeight
        self.maxHeight = maxHeight
        self.alignment = alignment
    }
    public typealias Body = Never
}

extension _FlexFrameLayout: PrimitiveModifier {
    func apply(to node: ViewNode) -> ViewNode {
        ViewNode(kind: .flexFrame(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth,
                                  minHeight: minHeight, idealHeight: idealHeight, maxHeight: maxHeight,
                                  alignment: alignment), children: [node])
    }
}

extension View {
    @inlinable public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil,
                                 minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
                                 alignment: Alignment = .center) -> some View {
        modifier(_FlexFrameLayout(minWidth: minWidth, idealWidth: idealWidth, maxWidth: maxWidth,
                                  minHeight: minHeight, idealHeight: idealHeight, maxHeight: maxHeight,
                                  alignment: alignment))
    }
}
