// SPDX-License-Identifier: BSD-2-Clause
//
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Publishers.MergeMany, which OpenCombine does not have: the elements of
// several upstream publishers of the same type, interleaved as they come,
// never more than the downstream asked for. It finishes when every upstream
// has finished and fails with the first failure, cancelling the others
// (the behavior the public documentation describes).
//
// Each upstream has at most one value requested at a time (unless the
// downstream asked for an unlimited number); a value that arrives while the
// downstream's demand is zero waits in a queue. Values and the completion
// reach the downstream one at a time, from whichever thread is delivering,
// and never with the lock held.

extension Publishers {

    /// A publisher created by applying the merge function to an arbitrary
    /// number of upstream publishers.
    public struct MergeMany<Upstream: Publisher>: Publisher {

        public typealias Output = Upstream.Output

        public typealias Failure = Upstream.Failure

        /// The publishers that this publisher merges.
        public let publishers: [Upstream]

        /// Creates a publisher created by applying the merge function to an
        /// arbitrary number of upstream publishers.
        public init(_ upstream: Upstream...) {
            publishers = upstream
        }

        /// Creates a publisher created by applying the merge function to a
        /// sequence of upstream publishers.
        public init<S: Swift.Sequence>(_ upstream: S) where Upstream == S.Element {
            publishers = Array(upstream)
        }

        public func receive<Downstream: Subscriber>(subscriber: Downstream)
            where Upstream.Failure == Downstream.Failure,
                  Upstream.Output == Downstream.Input
        {
            let inner = MergeManyInner<Upstream, Downstream>(downstream: subscriber,
                                                             count: publishers.count)
            subscriber.receive(subscription: inner)
            if publishers.isEmpty {
                inner.allFinishedWithoutUpstreams()
                return
            }
            for (index, publisher) in publishers.enumerated() {
                publisher.subscribe(MergeManySide(index: index, inner: inner))
            }
        }

        /// Returns a publisher that merges this one's publishers and another.
        public func merge(with other: Upstream) -> Publishers.MergeMany<Upstream> {
            return Publishers.MergeMany(publishers + [other])
        }
    }
}

extension Publishers.MergeMany: Equatable where Upstream: Equatable {}

private final class MergeManySide<Upstream: Publisher, Downstream: Subscriber>: Subscriber
    where Upstream.Output == Downstream.Input, Upstream.Failure == Downstream.Failure
{
    typealias Input = Upstream.Output
    typealias Failure = Upstream.Failure

    private let index: Int
    private let inner: MergeManyInner<Upstream, Downstream>

    init(index: Int, inner: MergeManyInner<Upstream, Downstream>) {
        self.index = index
        self.inner = inner
    }

    func receive(subscription: Subscription) {
        inner.upstream(index, subscribed: subscription)
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        inner.upstream(index, sent: input)
        return .none
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        inner.upstream(index, completed: completion)
    }
}

private final class MergeManyInner<Upstream: Publisher, Downstream: Subscriber>: Subscription,
    CustomStringConvertible
    where Upstream.Output == Downstream.Input, Upstream.Failure == Downstream.Failure
{
    private let lock = UnfairLock.allocate()
    private var downstream: Downstream?
    private var subscriptions: [Subscription?]
    private var unlimited: [Bool]
    private var finished: [Bool]
    private var finishedCount = 0
    private var idle = Set<Int>()
    private var queue: [(index: Int, value: Upstream.Output)] = []
    private var demand = Subscribers.Demand.none
    private var completion: Subscribers.Completion<Upstream.Failure>?
    private var delivering = false
    private var cancelled = false

    init(downstream: Downstream, count: Int) {
        self.downstream = downstream
        subscriptions = Array(repeating: nil, count: count)
        unlimited = Array(repeating: false, count: count)
        finished = Array(repeating: false, count: count)
    }

    deinit {
        lock.deallocate()
    }

    var description: String { return "MergeMany" }

    func allFinishedWithoutUpstreams() {
        lock.lock()
        completion = .finished
        lock.unlock()
        drain()
    }

    func upstream(_ index: Int, subscribed subscription: Subscription) {
        lock.lock()
        if cancelled || completion != nil || subscriptions[index] != nil {
            lock.unlock()
            subscription.cancel()
            return
        }
        subscriptions[index] = subscription
        idle.insert(index)
        lock.unlock()
        drain()
    }

    func upstream(_ index: Int, sent value: Upstream.Output) {
        lock.lock()
        if cancelled || completion != nil {
            lock.unlock()
            return
        }
        queue.append((index, value))
        lock.unlock()
        drain()
    }

    func upstream(_ index: Int, completed result: Subscribers.Completion<Upstream.Failure>) {
        lock.lock()
        if cancelled || completion != nil || finished[index] {
            lock.unlock()
            return
        }
        var others: [Subscription] = []
        switch result {
        case .failure:
            // The first failure ends everything: what is queued is dropped.
            completion = result
            queue.removeAll()
            for (other, subscription) in subscriptions.enumerated()
                where other != index {
                if let subscription = subscription { others.append(subscription) }
            }
            subscriptions = Array(repeating: nil, count: subscriptions.count)
        case .finished:
            finished[index] = true
            subscriptions[index] = nil
            idle.remove(index)
            finishedCount += 1
            if finishedCount == subscriptions.count {
                completion = .finished
            }
        }
        lock.unlock()
        for subscription in others { subscription.cancel() }
        drain()
    }

    func request(_ more: Subscribers.Demand) {
        precondition(more > .none, "demand must not be zero")
        lock.lock()
        if cancelled {
            lock.unlock()
            return
        }
        demand += more
        lock.unlock()
        drain()
    }

    func cancel() {
        lock.lock()
        if cancelled {
            lock.unlock()
            return
        }
        cancelled = true
        let all = subscriptions.compactMap { $0 }
        subscriptions = Array(repeating: nil, count: subscriptions.count)
        queue.removeAll()
        downstream = nil
        lock.unlock()
        for subscription in all { subscription.cancel() }
    }

    /// Delivers what can be delivered and asks idle upstreams for more. One
    /// thread at a time; the others leave their work to it.
    private func drain() {
        lock.lock()
        if delivering {
            lock.unlock()
            return
        }
        delivering = true
        while !cancelled, let target = downstream {
            if case .failure? = completion {
                downstream = nil
                let result = completion!
                lock.unlock()
                target.receive(completion: result)
                lock.lock()
                break
            }
            if !queue.isEmpty && demand > .none {
                let next = queue.removeFirst()
                demand -= 1
                lock.unlock()
                let more = target.receive(next.value)
                lock.lock()
                demand += more
                // That upstream's single request is used: it may get another.
                if !unlimited[next.index] && !finished[next.index]
                    && subscriptions[next.index] != nil {
                    idle.insert(next.index)
                }
                continue
            }
            if queue.isEmpty, case .finished? = completion {
                downstream = nil
                lock.unlock()
                target.receive(completion: .finished)
                lock.lock()
                break
            }
            if demand > .none && !idle.isEmpty {
                var requests: [(Subscription, Subscribers.Demand)] = []
                for index in idle {
                    guard let subscription = subscriptions[index] else { continue }
                    if demand == .unlimited {
                        unlimited[index] = true
                        requests.append((subscription, .unlimited))
                    } else {
                        requests.append((subscription, .max(1)))
                    }
                }
                idle.removeAll()
                lock.unlock()
                for (subscription, amount) in requests { subscription.request(amount) }
                lock.lock()
                continue
            }
            break
        }
        delivering = false
        lock.unlock()
    }
}
