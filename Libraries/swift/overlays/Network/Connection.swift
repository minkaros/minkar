// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Parameters, content contexts and connections, on Network.framework's
// C API.

import Foundation
import Dispatch
@_implementationOnly import _MinkarNetwork

internal extension Data {
    /// The bytes as libdispatch's data object, for the C API.
    var dispatchData: __DispatchData {
        return withUnsafeBytes { DispatchData(bytes: $0) }._bridgeToObjectiveC()
    }

    init(_ data: __DispatchData) {
        self.init(DispatchData._unconditionallyBridgeFromObjectiveC(data))
    }
}

// MARK: - Parameters

public final class NWParameters: CustomDebugStringConvertible {
    internal let c: nw_parameters_t
    private var _stack: ProtocolStack?

    public class ProtocolStack {
        internal let c: nw_protocol_stack_t
        private var _application: [NWProtocolOptions]
        private var _transport: NWProtocolOptions?

        internal init(_ c: nw_protocol_stack_t) {
            self.c = c
            var application: [NWProtocolOptions] = []
            for i in 0..<nw_minkar_protocol_stack_application_count(c) {
                application.append(NWProtocolOptions.wrap(nw_minkar_protocol_stack_copy_application(c, i)))
            }
            _application = application
            _transport = nw_protocol_stack_copy_transport_protocol(c).map { NWProtocolOptions.wrap($0) }
        }

        /// The application protocols, the one closest to the application first.
        public var applicationProtocols: [NWProtocolOptions] {
            get { return _application }
            set {
                _application = newValue
                let options = newValue.map { $0.c }
                options.withUnsafeBufferPointer { p in
                    nw_minkar_protocol_stack_set_applications(c, p.baseAddress, p.count)
                }
            }
        }

        public var transportProtocol: NWProtocolOptions? {
            get { return _transport }
            set {
                _transport = newValue
                if let t = newValue { nw_protocol_stack_set_transport_protocol(c, t.c) }
            }
        }

        public var internetProtocol: NWProtocolOptions? {
            return nil
        }
    }

    internal init(_ c: nw_parameters_t) {
        self.c = c
    }

    public init() {
        c = nw_minkar_parameters_create()
    }

    public convenience init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options = NWProtocolTCP.Options()) {
        self.init(nw_minkar_parameters_create_tcp(tls?.c, tcp.c))
    }

    public convenience init(dtls: NWProtocolTLS.Options?, udp: NWProtocolUDP.Options = NWProtocolUDP.Options()) {
        self.init(nw_minkar_parameters_create_udp(dtls?.c, udp.c))
    }

    public static var tcp: NWParameters { return NWParameters(tls: nil) }
    public static var tls: NWParameters { return NWParameters(tls: NWProtocolTLS.Options()) }
    public static var udp: NWParameters { return NWParameters(dtls: nil) }
    public static var dtls: NWParameters { return NWParameters(dtls: NWProtocolTLS.Options()) }

    public func copy() -> NWParameters {
        return NWParameters(nw_parameters_copy(c))
    }

    public var defaultProtocolStack: ProtocolStack {
        if let s = _stack { return s }
        let s = ProtocolStack(nw_parameters_copy_default_protocol_stack(c))
        _stack = s
        return s
    }

    public var includePeerToPeer: Bool {
        get { return nw_parameters_get_include_peer_to_peer(c) }
        set { nw_parameters_set_include_peer_to_peer(c, newValue) }
    }

    public var allowLocalEndpointReuse: Bool {
        get { return nw_parameters_get_reuse_local_address(c) }
        set { nw_parameters_set_reuse_local_address(c, newValue) }
    }

    public var requiredLocalEndpoint: NWEndpoint? {
        get { return nw_parameters_copy_local_endpoint(c).flatMap { NWEndpoint($0) } }
        set { nw_parameters_set_local_endpoint(c, newValue?.c) }
    }

    public var requiredInterfaceType: NWInterface.InterfaceType {
        get { return NWInterface.InterfaceType(nw_parameters_get_required_interface_type(c)) }
        set { nw_parameters_set_required_interface_type(c, newValue.c) }
    }

    private var _requiredInterface: NWInterface?
    public var requiredInterface: NWInterface? {
        get { return _requiredInterface }
        set {
            _requiredInterface = newValue
            nw_parameters_require_interface(c, newValue?.c)
        }
    }

    public var debugDescription: String {
        return "NWParameters"
    }
}

// MARK: - Connections

private let _defaultMessage = NWConnection.ContentContext(nw_minkar_content_context_default_message())
private let _finalMessage = NWConnection.ContentContext(nw_minkar_content_context_final_message())
private let _defaultStream = NWConnection.ContentContext(nw_minkar_content_context_default_stream())

public final class NWConnection: CustomDebugStringConvertible {
    public enum State: Equatable {
        case setup
        case waiting(NWError)
        case preparing
        case ready
        case failed(NWError)
        case cancelled

        public static func == (lhs: State, rhs: State) -> Bool {
            switch (lhs, rhs) {
            case (.setup, .setup), (.preparing, .preparing), (.ready, .ready), (.cancelled, .cancelled):
                return true
            case let (.waiting(a), .waiting(b)), let (.failed(a), .failed(b)):
                return a == b
            default:
                return false
            }
        }
    }

    public enum SendCompletion {
        case contentProcessed((NWError?) -> Void)
        case idempotent
    }

    public class ContentContext {
        internal let c: nw_content_context_t
        public let identifier: String
        public let expirationMilliseconds: UInt64
        public let relativePriority: Double
        public let antecedent: NWConnection.ContentContext?

        public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false,
                    antecedent: NWConnection.ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) {
            c = nw_content_context_create(identifier)
            self.identifier = identifier
            expirationMilliseconds = expiration
            relativePriority = priority
            self.antecedent = antecedent
            nw_content_context_set_expiration_milliseconds(c, expiration)
            nw_content_context_set_relative_priority(c, priority)
            nw_content_context_set_is_final(c, isFinal)
            nw_content_context_set_antecedent(c, antecedent?.c)
            for m in metadata ?? [] {
                nw_content_context_set_metadata_for_protocol(c, m.c)
            }
        }

        internal init(_ c: nw_content_context_t) {
            self.c = c
            identifier = String(cString: nw_content_context_get_identifier(c))
            expirationMilliseconds = nw_content_context_get_expiration_milliseconds(c)
            relativePriority = nw_content_context_get_relative_priority(c)
            antecedent = nw_content_context_copy_antecedent(c).map { ContentContext($0) }
        }

        public var isFinal: Bool {
            return nw_content_context_get_is_final(c)
        }

        public var protocolMetadata: [NWProtocolMetadata] {
            var all: [NWProtocolMetadata] = []
            nw_content_context_foreach_protocol_metadata(c) { m in
                all.append(NWProtocolMetadata.wrap(m))
            }
            return all
        }

        public func protocolMetadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
            return nw_content_context_copy_protocol_metadata(c, definition.c).map { NWProtocolMetadata.wrap($0) }
        }

        public static var defaultMessage: NWConnection.ContentContext { return _defaultMessage }
        public static var finalMessage: NWConnection.ContentContext { return _finalMessage }
        public static var defaultStream: NWConnection.ContentContext { return _defaultStream }
    }

    internal let c: nw_connection_t
    public let endpoint: NWEndpoint
    public let parameters: NWParameters
    public private(set) var queue: DispatchQueue?
    private let lock = NSLock()
    private var _state: State = .setup
    private var _stateUpdateHandler: ((State) -> Void)?

    internal init(_ c: nw_connection_t) {
        self.c = c
        endpoint = NWEndpoint(nw_connection_copy_endpoint(c)) ?? .hostPort(host: .name("", nil), port: .any)
        parameters = NWParameters(nw_connection_copy_parameters(c))
        installStateHandler()
    }

    public init(to: NWEndpoint, using: NWParameters) {
        endpoint = to
        parameters = using
        if let e = to.c {
            c = nw_connection_create(e, using.c)
        } else {
            // A UNIX path: the C API does not take it.
            _minkarStub("Network: NWConnection to a UNIX domain socket endpoint")
            c = nw_connection_create(nw_endpoint_create_host("localhost", "0"), using.c)
            _state = .failed(.posix(.EAFNOSUPPORT))
        }
        installStateHandler()
    }

    public convenience init(host: NWEndpoint.Host, port: NWEndpoint.Port, using: NWParameters) {
        self.init(to: .hostPort(host: host, port: port), using: using)
    }

    private func installStateHandler() {
        nw_connection_set_state_changed_handler(c) { [weak self] state, error in
            guard let self = self else { return }
            let e = NWError.from(error) ?? .posix(.ECANCELED)
            let s: State
            if state == nw_connection_state_waiting { s = .waiting(e) }
            else if state == nw_connection_state_preparing { s = .preparing }
            else if state == nw_connection_state_ready { s = .ready }
            else if state == nw_connection_state_failed { s = .failed(e) }
            else if state == nw_connection_state_cancelled { s = .cancelled }
            else { s = .setup }
            self.lock.lock()
            self._state = s
            let handler = self._stateUpdateHandler
            self.lock.unlock()
            handler?(s)
        }
    }

    public var state: State {
        lock.lock()
        defer { lock.unlock() }
        return _state
    }

    public var stateUpdateHandler: ((NWConnection.State) -> Void)? {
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

    public var currentPath: NWPath? {
        return nw_connection_copy_current_path(c).map { NWPath($0) }
    }

    public func start(queue: DispatchQueue) {
        self.queue = queue
        if case .failed(let e) = state {
            queue.async { self.stateUpdateHandler?(.failed(e)) }
            return
        }
        nw_connection_set_queue(c, queue)
        nw_connection_start(c)
    }

    public func restart() {
        nw_connection_restart(c)
    }

    public func cancel() {
        nw_connection_cancel(c)
    }

    public func forceCancel() {
        nw_connection_force_cancel(c)
    }

    public func cancelCurrentEndpoint() {
        _minkarStub("Network: NWConnection.cancelCurrentEndpoint")
    }

    public func send(content: Data?, contentContext: NWConnection.ContentContext = .defaultMessage,
                     isComplete: Bool = true, completion: NWConnection.SendCompletion) {
        let data = content?.dispatchData
        switch completion {
        case .idempotent:
            nw_connection_send(c, data, contentContext.c, isComplete, nil)
        case .contentProcessed(let done):
            nw_connection_send(c, data, contentContext.c, isComplete) { error in
                done(NWError.from(error))
            }
        }
    }

    public func batch(_ block: () -> Void) {
        block()
    }

    public func receive(minimumIncompleteLength: Int, maximumLength: Int,
                        completion: @escaping (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void) {
        nw_connection_receive(c, UInt32(clamping: minimumIncompleteLength), UInt32(clamping: maximumLength)) {
            content, context, isComplete, error in
            completion(content.map { Data($0) }, context.map { ContentContext($0) }, isComplete, NWError.from(error))
        }
    }

    public func receiveMessage(completion: @escaping (Data?, NWConnection.ContentContext?, Bool, NWError?) -> Void) {
        nw_connection_receive_message(c) { content, context, isComplete, error in
            completion(content.map { Data($0) }, context.map { ContentContext($0) }, isComplete, NWError.from(error))
        }
    }

    public func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
        return nw_connection_copy_protocol_metadata(c, definition.c).map { NWProtocolMetadata.wrap($0) }
    }

    public var debugDescription: String {
        let s = nw_connection_copy_description(c)
        defer { free(s) }
        return String(cString: s)
    }
}
