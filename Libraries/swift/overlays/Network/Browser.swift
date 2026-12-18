// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Bonjour browsing, on Network.framework's C API.

import Foundation
import Dispatch
@_implementationOnly import _MinkarNetwork

public final class NWBrowser: CustomDebugStringConvertible {
    public enum Descriptor: Hashable {
        case bonjour(type: String, domain: String?)
        case bonjourWithTXTRecord(type: String, domain: String?)

        internal var c: nw_browse_descriptor_t {
            switch self {
            case .bonjour(let type, let domain):
                return nw_browse_descriptor_create_bonjour_service(type, domain)
            case .bonjourWithTXTRecord(let type, let domain):
                let d = nw_browse_descriptor_create_bonjour_service(type, domain)
                nw_browse_descriptor_set_include_txt_record(d, true)
                return d
            }
        }
    }

    public enum State: Equatable {
        case setup
        case ready
        case failed(NWError)
        case cancelled
        case waiting(NWError)

        public static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.setup, .setup), (.ready, .ready), (.cancelled, .cancelled):
                return true
            case let (.waiting(a), .waiting(b)), let (.failed(a), .failed(b)):
                return a == b
            default:
                return false
            }
        }
    }

    public struct Result: Hashable {
        public enum Metadata: Hashable {
            case bonjour(NWTXTRecord)
            case none
        }

        public enum Change: Hashable {
            /// The bits are Minkar's: the documentation gives the flags' names,
            /// not their raw values, and no designated app imports them
            /// (MINKAR-INTERFACE-UNSOURCED-WAITING, Docs/Licensing.md).
            public struct Flags: OptionSet, Hashable {
                public let rawValue: UInt64
                public init(rawValue: UInt64) { self.rawValue = rawValue }
                public static let identical = Flags(rawValue: 1 << 0)
                public static let interfaceAdded = Flags(rawValue: 1 << 1)
                public static let interfaceRemoved = Flags(rawValue: 1 << 2)
                public static let metadataChanged = Flags(rawValue: 1 << 3)
            }

            case identical
            case added(NWBrowser.Result)
            case removed(NWBrowser.Result)
            case changed(old: NWBrowser.Result, new: NWBrowser.Result, flags: NWBrowser.Result.Change.Flags)
        }

        public let endpoint: NWEndpoint
        public let metadata: Metadata
        public let interfaces: [NWInterface]

        internal init(_ c: nw_browse_result_t) {
            endpoint = NWEndpoint(nw_browse_result_copy_endpoint(c)) ?? .unix(path: "")
            if let txt = nw_browse_result_copy_txt_record_object(c) {
                metadata = .bonjour(NWTXTRecord(txt))
            } else {
                metadata = .none
            }
            var interfaces: [NWInterface] = []
            nw_browse_result_enumerate_interfaces(c) { interface in
                interfaces.append(NWInterface(interface))
                return true
            }
            self.interfaces = interfaces
        }

        /// Two results stand for the same service when their endpoints are equal.
        public static func == (lhs: Result, rhs: Result) -> Bool {
            return lhs.endpoint == rhs.endpoint
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(endpoint)
        }
    }

    public let descriptor: Descriptor
    public let parameters: NWParameters
    public private(set) var queue: DispatchQueue?
    private let c: nw_browser_t
    private let lock = NSLock()
    private var _state: State = .setup
    private var _results = Set<Result>()
    private var _pending = Set<Result.Change>()
    private var _stateUpdateHandler: ((State) -> Void)?
    private var _resultsHandler: ((Set<Result>, Set<Result.Change>) -> Void)?

    public init(for descriptor: NWBrowser.Descriptor, using parameters: NWParameters) {
        self.descriptor = descriptor
        self.parameters = parameters
        c = nw_browser_create(descriptor.c, parameters.c)
        nw_browser_set_state_changed_handler(c) { [weak self] state, error in
            guard let self = self else { return }
            let e = NWError.from(error) ?? .posix(.ECANCELED)
            let s: State
            if state == nw_browser_state_ready { s = .ready }
            else if state == nw_browser_state_failed { s = .failed(e) }
            else if state == nw_browser_state_cancelled { s = .cancelled }
            else if state == nw_browser_state_waiting { s = .waiting(e) }
            else { s = .setup }
            self.lock.lock()
            self._state = s
            let handler = self._stateUpdateHandler
            self.lock.unlock()
            handler?(s)
        }
        nw_browser_set_browse_results_changed_handler(c) { [weak self] old, new, batchComplete in
            self?.resultChanged(old: old, new: new, batchComplete: batchComplete)
        }
    }

    private func resultChanged(old: nw_browse_result_t?, new: nw_browse_result_t?, batchComplete: Bool) {
        let changes = nw_browse_result_get_changes(old, new)
        let oldResult = old.map { Result($0) }
        let newResult = new.map { Result($0) }
        lock.lock()
        if let o = oldResult, newResult == nil {
            _results.remove(o)
            _pending.insert(.removed(o))
        } else if let n = newResult, oldResult == nil {
            _results.insert(n)
            _pending.insert(.added(n))
        } else if let o = oldResult, let n = newResult {
            _results.remove(o)
            _results.insert(n)
            var flags: Result.Change.Flags = []
            if changes & UInt64(nw_browse_result_change_identical) != 0 { flags.insert(.identical) }
            if changes & UInt64(nw_browse_result_change_interface_added) != 0 { flags.insert(.interfaceAdded) }
            if changes & UInt64(nw_browse_result_change_interface_removed) != 0 { flags.insert(.interfaceRemoved) }
            if changes & UInt64(nw_browse_result_change_txt_record_changed) != 0 { flags.insert(.metadataChanged) }
            _pending.insert(flags == .identical ? .identical : .changed(old: o, new: n, flags: flags))
        }
        guard batchComplete else {
            lock.unlock()
            return
        }
        let results = _results
        let pending = _pending
        _pending.removeAll()
        let handler = _resultsHandler
        lock.unlock()
        handler?(results, pending)
    }

    public var state: State {
        lock.lock()
        defer { lock.unlock() }
        return _state
    }

    public var browseResults: Set<NWBrowser.Result> {
        lock.lock()
        defer { lock.unlock() }
        return _results
    }

    public var stateUpdateHandler: ((NWBrowser.State) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _stateUpdateHandler
        }
        set {
            lock.lock()
            _stateUpdateHandler = newValue
            lock.unlock()
        }
    }

    public var browseResultsChangedHandler: ((Set<NWBrowser.Result>, Set<NWBrowser.Result.Change>) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _resultsHandler
        }
        set {
            lock.lock()
            _resultsHandler = newValue
            lock.unlock()
        }
    }

    public func start(queue: DispatchQueue) {
        self.queue = queue
        nw_browser_set_queue(c, queue)
        nw_browser_start(c)
    }

    public func cancel() {
        nw_browser_cancel(c)
    }

    public var debugDescription: String {
        return "NWBrowser"
    }
}
