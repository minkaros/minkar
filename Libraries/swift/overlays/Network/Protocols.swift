// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Protocols: their definitions, options and metadata (TCP, UDP, TLS,
// WebSocket), on Network.framework's C API. The WebSocket close codes are
// RFC 6455's (section 7.4.1).

import Foundation
import Security
@_implementationOnly import _MinkarNetwork

public class NWProtocolDefinition: Equatable, CustomDebugStringConvertible {
    internal let c: nw_protocol_definition_t
    public let name: String

    internal init(_ c: nw_protocol_definition_t, name: String) {
        self.c = c
        self.name = name
    }

    public static func == (lhs: NWProtocolDefinition, rhs: NWProtocolDefinition) -> Bool {
        return nw_protocol_definition_is_equal(lhs.c, rhs.c)
    }

    public var debugDescription: String { return name }
}

public class NWProtocolOptions {
    internal let c: nw_protocol_options_t

    internal init(_ c: nw_protocol_options_t) {
        self.c = c
    }

    /// The Swift object for C options of an application protocol.
    internal static func wrap(_ c: nw_protocol_options_t) -> NWProtocolOptions {
        let definition = nw_protocol_options_copy_definition(c)
        if nw_protocol_definition_is_equal(definition, nw_protocol_copy_tls_definition()) {
            return NWProtocolTLS.Options(c)
        }
        if nw_protocol_definition_is_equal(definition, nw_protocol_copy_ws_definition()) {
            return NWProtocolWebSocket.Options(c)
        }
        if nw_protocol_definition_is_equal(definition, nw_protocol_copy_tcp_definition()) {
            return NWProtocolTCP.Options(c)
        }
        if nw_protocol_definition_is_equal(definition, nw_protocol_copy_udp_definition()) {
            return NWProtocolUDP.Options(c)
        }
        return NWProtocolOptions(c)
    }
}

public class NWProtocolMetadata {
    internal let c: nw_protocol_metadata_t

    internal init(_ c: nw_protocol_metadata_t) {
        self.c = c
    }

    public var definition: NWProtocolDefinition {
        return NWProtocolDefinition(nw_protocol_metadata_copy_definition(c), name: "")
    }

    /// The Swift object for C metadata.
    internal static func wrap(_ c: nw_protocol_metadata_t) -> NWProtocolMetadata {
        if nw_protocol_metadata_is_ws(c) {
            return NWProtocolWebSocket.Metadata(c)
        }
        if nw_protocol_metadata_is_tls(c) {
            return NWProtocolTLS.Metadata(c)
        }
        if nw_protocol_metadata_is_framer_message(c) {
            return NWProtocolFramer.Message(c)
        }
        return NWProtocolMetadata(c)
    }
}

public class NWProtocol {
    internal init() {}
}

// MARK: - TCP

public class NWProtocolTCP: NWProtocol {
    public static var definition: NWProtocolDefinition {
        return NWProtocolDefinition(nw_protocol_copy_tcp_definition(), name: "tcp")
    }

    public class Options: NWProtocolOptions {
        public init() {
            super.init(nw_tcp_create_options())
        }

        internal override init(_ c: nw_protocol_options_t) {
            super.init(c)
        }

        private var _noDelay = false
        private var _enableKeepalive = false
        private var _connectionTimeout = 0

        public var noDelay: Bool {
            get { return _noDelay }
            set { _noDelay = newValue; nw_tcp_options_set_no_delay(c, newValue) }
        }

        public var enableKeepalive: Bool {
            get { return _enableKeepalive }
            set { _enableKeepalive = newValue; nw_tcp_options_set_enable_keepalive(c, newValue) }
        }

        public var connectionTimeout: Int {
            get { return _connectionTimeout }
            set { _connectionTimeout = newValue; nw_tcp_options_set_connection_timeout(c, UInt32(max(0, newValue))) }
        }
    }

    public class Metadata: NWProtocolMetadata {
        internal override init(_ c: nw_protocol_metadata_t) {
            super.init(c)
        }
    }
}

// MARK: - UDP

public class NWProtocolUDP: NWProtocol {
    public static var definition: NWProtocolDefinition {
        return NWProtocolDefinition(nw_protocol_copy_udp_definition(), name: "udp")
    }

    public class Options: NWProtocolOptions {
        public init() {
            super.init(nw_udp_create_options())
        }

        internal override init(_ c: nw_protocol_options_t) {
            super.init(c)
        }
    }

    public class Metadata: NWProtocolMetadata {
        internal override init(_ c: nw_protocol_metadata_t) {
            super.init(c)
        }
    }
}

// MARK: - TLS

public class NWProtocolTLS: NWProtocol {
    public static var definition: NWProtocolDefinition {
        return NWProtocolDefinition(nw_protocol_copy_tls_definition(), name: "tls")
    }

    public class Options: NWProtocolOptions {
        public init() {
            super.init(nw_tls_create_options())
        }

        internal override init(_ c: nw_protocol_options_t) {
            super.init(c)
        }

        /// Security's options object for these options. Security does not
        /// implement the sec_protocol_options functions yet: what a program
        /// sets through them is not applied (a noisy stub in Security says so).
        public var securityProtocolOptions: sec_protocol_options_t {
            return nw_tls_copy_sec_protocol_options(c)
        }
    }

    public class Metadata: NWProtocolMetadata {
        internal override init(_ c: nw_protocol_metadata_t) {
            super.init(c)
        }

        public var securityProtocolMetadata: sec_protocol_metadata_t {
            return nw_tls_copy_sec_protocol_metadata(c)
        }
    }
}

// MARK: - WebSocket

public class NWProtocolWebSocket: NWProtocol {
    public static var definition: NWProtocolDefinition {
        return NWProtocolDefinition(nw_protocol_copy_ws_definition(), name: "websocket")
    }

    public enum Opcode: Hashable {
        case cont
        case text
        case binary
        case close
        case ping
        case pong

        internal init(_ c: nw_ws_opcode_t) {
            if c == nw_ws_opcode_text { self = .text }
            else if c == nw_ws_opcode_binary { self = .binary }
            else if c == nw_ws_opcode_close { self = .close }
            else if c == nw_ws_opcode_ping { self = .ping }
            else if c == nw_ws_opcode_pong { self = .pong }
            else { self = .cont }
        }

        internal var c: nw_ws_opcode_t {
            switch self {
            case .cont: return nw_ws_opcode_cont
            case .text: return nw_ws_opcode_text
            case .binary: return nw_ws_opcode_binary
            case .close: return nw_ws_opcode_close
            case .ping: return nw_ws_opcode_ping
            case .pong: return nw_ws_opcode_pong
            }
        }
    }

    public enum Version: Hashable {
        case version13
    }

    /// The status codes of a close frame (RFC 6455, section 7.4).
    public enum CloseCode: Hashable {
        public enum Defined: UInt16, Hashable {
            case normalClosure = 1000
            case goingAway = 1001
            case protocolError = 1002
            case unsupportedData = 1003
            case noStatusReceived = 1005
            case abnormalClosure = 1006
            case invalidFramePayloadData = 1007
            case policyViolation = 1008
            case messageTooBig = 1009
            case mandatoryExtension = 1010
            case internalServerError = 1011
            case tlsHandshake = 1015
        }

        case protocolCode(Defined)
        case applicationCode(UInt16)
        case privateCode(UInt16)

        internal init(_ value: UInt16) {
            if let d = Defined(rawValue: value) { self = .protocolCode(d) }
            else if value >= 3000 && value < 4000 { self = .applicationCode(value) }
            else { self = .privateCode(value) }
        }

        internal var value: UInt16 {
            switch self {
            case .protocolCode(let d): return d.rawValue
            case .applicationCode(let v), .privateCode(let v): return v
            }
        }
    }

    public class Options: NWProtocolOptions {
        private var _autoReplyPing = false
        private var _maximumMessageSize = 0
        private var _skipHandshake = false

        public init(_ version: NWProtocolWebSocket.Version = .version13) {
            super.init(nw_ws_create_options(nw_ws_version_13))
        }

        internal override init(_ c: nw_protocol_options_t) {
            super.init(c)
        }

        public var autoReplyPing: Bool {
            get { return _autoReplyPing }
            set { _autoReplyPing = newValue; nw_ws_options_set_auto_reply_ping(c, newValue) }
        }

        public var maximumMessageSize: Int {
            get { return _maximumMessageSize }
            set { _maximumMessageSize = newValue; nw_ws_options_set_maximum_message_size(c, max(0, newValue)) }
        }

        public var skipHandshake: Bool {
            get { return _skipHandshake }
            set {
                if newValue { _minkarStub("Network: NWProtocolWebSocket.Options.skipHandshake") }
                _skipHandshake = newValue
            }
        }

        public func setSubprotocols(_ subprotocols: [String]) {
            for p in subprotocols {
                nw_ws_options_add_subprotocol(c, p)
            }
        }

        public func setAdditionalHeaders(_ additionalHeaders: [(name: String, value: String)]) {
            if !additionalHeaders.isEmpty {
                _minkarStub("Network: NWProtocolWebSocket.Options.setAdditionalHeaders")
            }
        }
    }

    public class Metadata: NWProtocolMetadata {
        public init(opcode: NWProtocolWebSocket.Opcode) {
            super.init(nw_ws_create_metadata(opcode.c))
        }

        internal override init(_ c: nw_protocol_metadata_t) {
            super.init(c)
        }

        public final var opcode: NWProtocolWebSocket.Opcode {
            return Opcode(nw_ws_metadata_get_opcode(c))
        }

        public var closeCode: NWProtocolWebSocket.CloseCode {
            get {
                let v = nw_ws_metadata_get_close_code(c)
                return CloseCode(v == 0 ? 1000 : v)
            }
            set { nw_ws_metadata_set_close_code(c, newValue.value) }
        }
    }
}
