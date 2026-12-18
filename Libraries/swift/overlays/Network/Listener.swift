// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Listeners, on Network.framework's C API.

import Foundation
import Dispatch
@_implementationOnly import _MinkarNetwork

public final class NWListener: CustomDebugStringConvertible {
    public enum State: Equatable {
        case setup
        case waiting(NWError)
        case ready
        case failed(NWError)
        case cancelled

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

    /// A Bonjour service the listener advertises.
    public struct Service: Equatable {
        public let name: String?
        public let type: String
        public let domain: String?
        public let txtRecordObject: NWTXTRecord?

        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: NWTXTRecord) {
            self.name = name
            self.type = type
            self.domain = domain
            txtRecordObject = txtRecord
        }

        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: Data? = nil) {
            self.name = name
            self.type = type
            self.domain = domain
            txtRecordObject = txtRecord.flatMap { NWTXTRecord($0) }
        }

        public var txtRecord: Data? {
            return txtRecordObject?.data
        }

        internal var c: nw_advertise_descriptor_t {
            let d = nw_advertise_descriptor_create_bonjour_service(name, type, domain)
            if let txt = txtRecordObject {
                nw_advertise_descriptor_set_txt_record_object(d, txt.c)
            }
            return d
        }
    }

    internal let c: nw_listener_t
    public let parameters: NWParameters
    public private(set) var queue: DispatchQueue?
    private let lock = NSLock()
    private var _state: State = .setup
    private var _stateUpdateHandler: ((State) -> Void)?
    private var _newConnectionHandler: ((NWConnection) -> Void)?
    private var _service: Service?

    public init(using parameters: NWParameters, on port: NWEndpoint.Port = .any) throws {
        guard let c = nw_listener_create_with_port(String(port.rawValue), parameters.c) else {
            throw NWError.posix(.EINVAL)
        }
        self.c = c
        self.parameters = parameters
        nw_listener_set_state_changed_handler(c) { [weak self] state, error in
            guard let self = self else { return }
            let e = NWError.from(error) ?? .posix(.ECANCELED)
            let s: State
            if state == nw_listener_state_waiting { s = .waiting(e) }
            else if state == nw_listener_state_ready { s = .ready }
            else if state == nw_listener_state_failed { s = .failed(e) }
            else if state == nw_listener_state_cancelled { s = .cancelled }
            else { s = .setup }
            self.lock.lock()
            self._state = s
            let handler = self._stateUpdateHandler
            self.lock.unlock()
            handler?(s)
        }
        nw_listener_set_new_connection_handler(c) { [weak self] connection in
            guard let self = self else { return }
            self.lock.lock()
            let handler = self._newConnectionHandler
            self.lock.unlock()
            handler?(NWConnection(connection))
        }
    }

    public var state: State {
        lock.lock()
        defer { lock.unlock() }
        return _state
    }

    public var stateUpdateHandler: ((NWListener.State) -> Void)? {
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

    public var newConnectionHandler: ((NWConnection) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _newConnectionHandler
        }
        set {
            lock.lock()
            _newConnectionHandler = newValue
            lock.unlock()
        }
    }

    public var service: NWListener.Service? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _service
        }
        set {
            lock.lock()
            _service = newValue
            lock.unlock()
            nw_listener_set_advertise_descriptor(c, newValue?.c)
        }
    }

    public var serviceRegistrationUpdateHandler: ((NWListener.ServiceRegistrationChange) -> Void)?

    public enum ServiceRegistrationChange {
        case add(NWEndpoint)
        case remove(NWEndpoint)
    }

    public var newConnectionLimit: Int = Int.max

    /// The port the listener is bound to, once it is ready.
    public var port: NWEndpoint.Port? {
        let p = nw_listener_get_port(c)
        return p == 0 ? nil : NWEndpoint.Port(integerLiteral: p)
    }

    public func start(queue: DispatchQueue) {
        self.queue = queue
        nw_listener_set_queue(c, queue)
        nw_listener_start(c)
    }

    public func cancel() {
        nw_listener_cancel(c)
    }

    public var debugDescription: String {
        return "NWListener on port \(nw_listener_get_port(c))"
    }
}
