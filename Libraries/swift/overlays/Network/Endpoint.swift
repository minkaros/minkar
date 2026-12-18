// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Network's Swift API, Minkar's own overlay: errors, addresses,
// interfaces, endpoints, TXT records, paths and the path monitor. The
// names and signatures are those of the public documentation of the
// Network framework and of the symbols the designated apps import
// (~/network-importados.tsv, 18 Dec 2026); the implementation is on
// Network.framework's C API (its private header, _MinkarNetwork).

@_exported import Network
import Foundation
import Dispatch
import Darwin
@_implementationOnly import _MinkarNetwork

// MARK: - Errors

public enum NWError: Error, CustomDebugStringConvertible, Equatable {
    /// An errno value.
    case posix(POSIXErrorCode)
    /// A DNS-SD error (dns_sd.h's DNSServiceErrorType).
    case dns(Int32)
    /// A TLS error (an OSStatus of Security).
    case tls(Int32)

    public var debugDescription: String {
        switch self {
        case .posix(let code):
            return "POSIXErrorCode(rawValue: \(code.rawValue)): " + String(cString: strerror(code.rawValue))
        case .dns(let code):
            return "DNSServiceErrorType(\(code))"
        case .tls(let code):
            return "OSStatus(\(code))"
        }
    }

    public static func == (lhs: NWError, rhs: NWError) -> Bool {
        switch (lhs, rhs) {
        case let (.posix(a), .posix(b)): return a == b
        case let (.dns(a), .dns(b)): return a == b
        case let (.tls(a), .tls(b)): return a == b
        default: return false
        }
    }

    internal init(_ error: nw_error_t) {
        let code = nw_error_get_error_code(error)
        let domain = nw_error_get_error_domain(error)
        if domain == nw_error_domain_dns {
            self = .dns(Int32(code))
        } else if domain == nw_error_domain_tls {
            self = .tls(Int32(code))
        } else {
            self = .posix(POSIXErrorCode(rawValue: Int32(code)) ?? .EINVAL)
        }
    }

    internal static func from(_ error: nw_error_t?) -> NWError? {
        return error.map { NWError($0) }
    }
}

// MARK: - Interfaces

public struct NWInterface: Hashable, CustomDebugStringConvertible {
    public enum InterfaceType: Hashable {
        case other
        case wifi
        case cellular
        case wiredEthernet
        case loopback

        internal init(_ type: nw_interface_type_t) {
            if type == nw_interface_type_wifi { self = .wifi }
            else if type == nw_interface_type_cellular { self = .cellular }
            else if type == nw_interface_type_wired { self = .wiredEthernet }
            else if type == nw_interface_type_loopback { self = .loopback }
            else { self = .other }
        }

        internal var c: nw_interface_type_t {
            switch self {
            case .other: return nw_interface_type_other
            case .wifi: return nw_interface_type_wifi
            case .cellular: return nw_interface_type_cellular
            case .wiredEthernet: return nw_interface_type_wired
            case .loopback: return nw_interface_type_loopback
            }
        }
    }

    public let type: InterfaceType
    public let name: String
    public let index: Int

    public var debugDescription: String { return name }

    public static func == (lhs: NWInterface, rhs: NWInterface) -> Bool {
        return lhs.index == rhs.index && lhs.name == rhs.name
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(index)
        hasher.combine(name)
    }

    internal init(_ interface: nw_interface_t) {
        type = InterfaceType(nw_interface_get_type(interface))
        name = String(cString: nw_interface_get_name(interface))
        index = Int(nw_interface_get_index(interface))
    }

    internal init?(name: String) {
        guard let c = nw_minkar_interface_create_with_name(name) else { return nil }
        self.init(c)
    }

    internal var c: nw_interface_t? {
        return nw_minkar_interface_create_with_name(name)
    }
}

// MARK: - Addresses

public protocol IPAddress {
    init?(_ rawValue: Data, _ interface: NWInterface?)
    var rawValue: Data { get }
    var interface: NWInterface? { get }
    var isLoopback: Bool { get }
    var isLinkLocal: Bool { get }
    var isMulticast: Bool { get }
}

/// Splits "address%interface".
private func splitScope(_ string: String) -> (String, NWInterface?)? {
    guard let percent = string.firstIndex(of: "%") else { return (string, nil) }
    let name = String(string[string.index(after: percent)...])
    guard let interface = NWInterface(name: name) else { return nil }
    return (String(string[..<percent]), interface)
}

public struct IPv4Address: IPAddress, Hashable, CustomDebugStringConvertible {
    private let bytes: Data
    public let interface: NWInterface?

    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) {
        guard rawValue.count == 4 else { return nil }
        bytes = rawValue
        self.interface = interface
    }

    public init?(_ string: String) {
        guard let (address, interface) = splitScope(string) else { return nil }
        var a = in_addr()
        guard inet_pton(AF_INET, address, &a) == 1 else { return nil }
        bytes = withUnsafeBytes(of: &a) { Data($0) }
        self.interface = interface
    }

    public var rawValue: Data { return bytes }

    public static var any: IPv4Address { return IPv4Address(Data([0, 0, 0, 0]))! }
    public static var broadcast: IPv4Address { return IPv4Address(Data([255, 255, 255, 255]))! }
    public static var loopback: IPv4Address { return IPv4Address(Data([127, 0, 0, 1]))! }
    public static var allHostsGroup: IPv4Address { return IPv4Address(Data([224, 0, 0, 1]))! }
    public static var allRoutersGroup: IPv4Address { return IPv4Address(Data([224, 0, 0, 2]))! }

    public var isLoopback: Bool { return bytes[bytes.startIndex] == 127 }
    public var isLinkLocal: Bool { return bytes[bytes.startIndex] == 169 && bytes[bytes.startIndex + 1] == 254 }
    public var isMulticast: Bool { return bytes[bytes.startIndex] & 0xF0 == 0xE0 }

    public var debugDescription: String {
        var a = in_addr()
        _ = withUnsafeMutableBytes(of: &a) { bytes.copyBytes(to: $0) }
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        inet_ntop(AF_INET, &a, &buffer, socklen_t(buffer.count))
        let s = String(cString: buffer)
        return interface.map { s + "%" + $0.name } ?? s
    }

    internal var sockaddr: sockaddr_in {
        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        _ = withUnsafeMutableBytes(of: &sin.sin_addr) { bytes.copyBytes(to: $0) }
        return sin
    }
}

public struct IPv6Address: IPAddress, Hashable, CustomDebugStringConvertible {
    public enum Scope: UInt8 {
        case nodeLocal = 1
        case linkLocal = 2
        case siteLocal = 5
        case organizationLocal = 8
        case global = 14
    }

    private let bytes: Data
    public let interface: NWInterface?

    public init?(_ rawValue: Data, _ interface: NWInterface? = nil) {
        guard rawValue.count == 16 else { return nil }
        bytes = rawValue
        self.interface = interface
    }

    public init?(_ string: String) {
        guard let (address, interface) = splitScope(string) else { return nil }
        var a = in6_addr()
        guard inet_pton(AF_INET6, address, &a) == 1 else { return nil }
        bytes = withUnsafeBytes(of: &a) { Data($0) }
        self.interface = interface
    }

    public var rawValue: Data { return bytes }

    public static var any: IPv6Address { return IPv6Address(Data(count: 16))! }
    public static var loopback: IPv6Address {
        var d = Data(count: 16)
        d[15] = 1
        return IPv6Address(d)!
    }

    public static func == (lhs: IPv6Address, rhs: IPv6Address) -> Bool {
        return lhs.bytes == rhs.bytes && lhs.interface == rhs.interface
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(bytes)
        hasher.combine(interface)
    }

    private func byte(_ i: Int) -> UInt8 { return bytes[bytes.startIndex + i] }

    public var isAny: Bool { return bytes.allSatisfy { $0 == 0 } }
    public var isLoopback: Bool { return bytes.dropLast().allSatisfy { $0 == 0 } && byte(15) == 1 }
    public var isLinkLocal: Bool { return byte(0) == 0xFE && byte(1) & 0xC0 == 0x80 }
    public var isMulticast: Bool { return byte(0) == 0xFF }
    public var isIPv4Mapped: Bool {
        return bytes.prefix(10).allSatisfy { $0 == 0 } && byte(10) == 0xFF && byte(11) == 0xFF
    }
    public var asIPv4: IPv4Address? {
        return isIPv4Mapped ? IPv4Address(Data(bytes.suffix(4)), interface) : nil
    }
    public var multicastScope: Scope? {
        return isMulticast ? Scope(rawValue: byte(1) & 0x0F) : nil
    }

    public var debugDescription: String {
        var a = in6_addr()
        _ = withUnsafeMutableBytes(of: &a) { bytes.copyBytes(to: $0) }
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        inet_ntop(AF_INET6, &a, &buffer, socklen_t(buffer.count))
        let s = String(cString: buffer)
        return interface.map { s + "%" + $0.name } ?? s
    }

    internal var sockaddr: sockaddr_in6 {
        var sin6 = sockaddr_in6()
        sin6.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        sin6.sin6_family = sa_family_t(AF_INET6)
        _ = withUnsafeMutableBytes(of: &sin6.sin6_addr) { bytes.copyBytes(to: $0) }
        sin6.sin6_scope_id = UInt32(interface?.index ?? 0)
        return sin6
    }
}

// MARK: - Endpoints

public enum NWEndpoint: Hashable, CustomDebugStringConvertible {
    case hostPort(host: NWEndpoint.Host, port: NWEndpoint.Port)
    case service(name: String, type: String, domain: String, interface: NWInterface?)
    case unix(path: String)
    case url(URL)

    public enum Host: Hashable, CustomDebugStringConvertible, ExpressibleByStringLiteral {
        case name(String, NWInterface?)
        case ipv4(IPv4Address)
        case ipv6(IPv6Address)

        public init(_ string: String) {
            if let a = IPv4Address(string) {
                self = .ipv4(a)
            } else if let a = IPv6Address(string) {
                self = .ipv6(a)
            } else if let percent = string.firstIndex(of: "%"),
                      let interface = NWInterface(name: String(string[string.index(after: percent)...])) {
                self = .name(String(string[..<percent]), interface)
            } else {
                self = .name(string, nil)
            }
        }

        public init(stringLiteral value: String) {
            self.init(value)
        }

        public var interface: NWInterface? {
            switch self {
            case .name(_, let interface): return interface
            case .ipv4(let a): return a.interface
            case .ipv6(let a): return a.interface
            }
        }

        public var debugDescription: String {
            switch self {
            case .name(let name, let interface): return interface.map { name + "%" + $0.name } ?? name
            case .ipv4(let a): return a.debugDescription
            case .ipv6(let a): return a.debugDescription
            }
        }
    }

    public struct Port: Hashable, CustomDebugStringConvertible, ExpressibleByIntegerLiteral, RawRepresentable {
        public let rawValue: UInt16

        /// 0: any port. The others are IANA's service port numbers (/etc/services).
        public static var any: NWEndpoint.Port { return Port(integerLiteral: 0) }
        public static var ssh: NWEndpoint.Port { return Port(integerLiteral: 22) }
        public static var smtp: NWEndpoint.Port { return Port(integerLiteral: 25) }
        public static var http: NWEndpoint.Port { return Port(integerLiteral: 80) }
        public static var pop: NWEndpoint.Port { return Port(integerLiteral: 110) }
        public static var imap: NWEndpoint.Port { return Port(integerLiteral: 143) }
        public static var https: NWEndpoint.Port { return Port(integerLiteral: 443) }
        public static var imaps: NWEndpoint.Port { return Port(integerLiteral: 993) }
        public static var socks: NWEndpoint.Port { return Port(integerLiteral: 1080) }

        public init(integerLiteral value: UInt16) {
            rawValue = value
        }

        public init?(rawValue: UInt16) {
            self.rawValue = rawValue
        }

        public init?(_ string: String) {
            if let v = UInt16(string) {
                rawValue = v
                return
            }
            guard let s = getservbyname(string, nil) else { return nil }
            rawValue = UInt16(bigEndian: UInt16(truncatingIfNeeded: s.pointee.s_port))
        }

        public var debugDescription: String { return String(rawValue) }
    }

    public var interface: NWInterface? {
        switch self {
        case .hostPort(let host, _): return host.interface
        case .service(_, _, _, let interface): return interface
        default: return nil
        }
    }

    public var debugDescription: String {
        switch self {
        case .hostPort(let host, let port):
            if case .ipv6 = host { return "[\(host.debugDescription)]:\(port.rawValue)" }
            return "\(host.debugDescription):\(port.rawValue)"
        case .service(let name, let type, let domain, _):
            return "\(name).\(type)\(domain)"
        case .unix(let path):
            return path
        case .url(let url):
            return url.absoluteString
        }
    }

    /// The C endpoint; nil for a UNIX path, which the C API does not take.
    internal var c: nw_endpoint_t? {
        switch self {
        case .hostPort(let host, let port):
            switch host {
            case .name(let name, let interface):
                let e = nw_endpoint_create_host(name, String(port.rawValue))
                if let interface = interface { nw_minkar_endpoint_set_interface_name(e, interface.name) }
                return e
            case .ipv4(let a):
                var sin = a.sockaddr
                sin.sin_port = port.rawValue.bigEndian
                return withUnsafePointer(to: &sin) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { nw_endpoint_create_address($0) }
                }
            case .ipv6(let a):
                var sin6 = a.sockaddr
                sin6.sin6_port = port.rawValue.bigEndian
                return withUnsafePointer(to: &sin6) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { nw_endpoint_create_address($0) }
                }
            }
        case .service(let name, let type, let domain, let interface):
            let e = nw_endpoint_create_bonjour_service(name, type, domain.isEmpty ? nil : domain)
            if let interface = interface { nw_minkar_endpoint_set_interface_name(e, interface.name) }
            return e
        case .unix:
            return nil
        case .url(let url):
            return nw_endpoint_create_url(url.absoluteString)
        }
    }

    internal init?(_ e: nw_endpoint_t) {
        let type = nw_endpoint_get_type(e)
        let interface = nw_minkar_endpoint_get_interface_name(e).flatMap { NWInterface(name: String(cString: $0)) }
        if type == nw_endpoint_type_address, let sa = nw_endpoint_get_address(e) {
            let port = NWEndpoint.Port(integerLiteral: nw_endpoint_get_port(e))
            if Int32(sa.pointee.sa_family) == AF_INET {
                let sin = UnsafeRawPointer(sa).load(as: sockaddr_in.self)
                let bytes = withUnsafeBytes(of: sin.sin_addr) { Data($0) }
                self = .hostPort(host: .ipv4(IPv4Address(bytes, interface)!), port: port)
            } else if Int32(sa.pointee.sa_family) == AF_INET6 {
                let sin6 = UnsafeRawPointer(sa).load(as: sockaddr_in6.self)
                let bytes = withUnsafeBytes(of: sin6.sin6_addr) { Data($0) }
                var scope = interface
                if scope == nil, sin6.sin6_scope_id != 0 {
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(sin6.sin6_scope_id, &name) != nil {
                        scope = NWInterface(name: String(cString: name))
                    }
                }
                self = .hostPort(host: .ipv6(IPv6Address(bytes, scope)!), port: port)
            } else {
                return nil
            }
        } else if type == nw_endpoint_type_host, let host = nw_endpoint_get_hostname(e) {
            self = .hostPort(host: .name(String(cString: host), interface),
                             port: NWEndpoint.Port(integerLiteral: nw_endpoint_get_port(e)))
        } else if type == nw_endpoint_type_bonjour_service {
            self = .service(name: nw_endpoint_get_bonjour_service_name(e).map { String(cString: $0) } ?? "",
                            type: nw_endpoint_get_bonjour_service_type(e).map { String(cString: $0) } ?? "",
                            domain: nw_endpoint_get_bonjour_service_domain(e).map { String(cString: $0) } ?? "",
                            interface: interface)
        } else if type == nw_endpoint_type_url, let s = nw_endpoint_get_url(e), let url = URL(string: String(cString: s)) {
            self = .url(url)
        } else {
            return nil
        }
    }
}

// MARK: - TXT records

public struct NWTXTRecord: Hashable, CustomDebugStringConvertible {
    public enum Entry: Hashable, CustomDebugStringConvertible {
        case none
        case empty
        case string(String)
        case data(Data)

        public var debugDescription: String {
            switch self {
            case .none: return "none"
            case .empty: return "empty"
            case .string(let s): return s
            case .data(let d): return d.debugDescription
            }
        }
    }

    /// The keys in order, with their values (nil: a key without a value).
    private var entries: [(key: String, value: Data?)]

    public init(_ dictionary: [String: String] = [:]) {
        entries = dictionary.sorted { $0.key < $1.key }.map { (key: $0.key, value: Data($0.value.utf8)) }
    }

    public init?(_ txtRecord: Data) {
        guard let c = txtRecord.withUnsafeBytes({ (p: UnsafeRawBufferPointer) -> nw_txt_record_t? in
            guard let base = p.bindMemory(to: UInt8.self).baseAddress else { return nw_txt_record_create_dictionary() }
            return nw_txt_record_create_with_bytes(base, p.count)
        }) else { return nil }
        self.init(c)
    }

    internal init(_ c: nw_txt_record_t) {
        var entries: [(key: String, value: Data?)] = []
        _ = nw_txt_record_apply(c) { key, value, length in
            entries.append((key: String(cString: key), value: value.map { Data(bytes: $0, count: length) }))
            return true
        }
        self.entries = entries
    }

    internal var c: nw_txt_record_t {
        let txt = nw_txt_record_create_dictionary()
        for entry in entries {
            if let value = entry.value {
                _ = value.withUnsafeBytes { p in
                    nw_txt_record_set_key(txt, entry.key, p.bindMemory(to: UInt8.self).baseAddress ?? UnsafePointer(bitPattern: 1), value.count)
                }
            } else {
                _ = nw_txt_record_set_key(txt, entry.key, nil, 0)
            }
        }
        return txt
    }

    public var data: Data {
        var out = Data()
        _ = nw_txt_record_access_bytes(c) { bytes, length in
            out = Data(bytes: bytes, count: length)
            return true
        }
        return out
    }

    public var dictionary: [String: String] {
        var d: [String: String] = [:]
        for entry in entries {
            d[entry.key] = entry.value.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        return d
    }

    public var count: Int { return entries.count }
    public var isEmpty: Bool { return entries.isEmpty }

    private func index(_ key: String) -> Int? {
        let lower = key.lowercased()
        return entries.firstIndex { $0.key.lowercased() == lower }
    }

    public subscript(key: String) -> String? {
        get {
            guard let i = index(key) else { return nil }
            return entries[i].value.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        set {
            if let value = newValue {
                setEntry(.string(value), for: key)
            } else {
                _ = removeEntry(key: key)
            }
        }
    }

    public func getEntry(for key: String) -> Entry? {
        guard let i = index(key) else { return nil }
        guard let value = entries[i].value else { return Entry.none }
        if value.isEmpty { return .empty }
        if let s = String(data: value, encoding: .utf8) { return .string(s) }
        return .data(value)
    }

    public mutating func setEntry(_ entry: Entry, for key: String) {
        let value: Data?
        switch entry {
        case .none: value = nil
        case .empty: value = Data()
        case .string(let s): value = Data(s.utf8)
        case .data(let d): value = d
        }
        if let i = index(key) {
            entries[i].value = value
        } else {
            entries.append((key: key, value: value))
        }
    }

    @discardableResult
    public mutating func removeEntry(key: String) -> Bool {
        guard let i = index(key) else { return false }
        entries.remove(at: i)
        return true
    }

    public static func == (lhs: NWTXTRecord, rhs: NWTXTRecord) -> Bool {
        return lhs.entries.count == rhs.entries.count &&
            zip(lhs.entries, rhs.entries).allSatisfy { $0.key == $1.key && $0.value == $1.value }
    }

    public func hash(into hasher: inout Hasher) {
        for entry in entries {
            hasher.combine(entry.key)
            hasher.combine(entry.value)
        }
    }

    public var debugDescription: String {
        return entries.map { $0.key + ($0.value.map { "=" + (String(data: $0, encoding: .utf8) ?? $0.debugDescription) } ?? "") }
            .joined(separator: ", ")
    }
}

// MARK: - Paths

public struct NWPath: Equatable, CustomDebugStringConvertible {
    public enum Status: Equatable {
        case satisfied
        case unsatisfied
        case requiresConnection
    }

    public enum UnsatisfiedReason: Equatable {
        case notAvailable
        case cellularDenied
        case wifiDenied
        case localNetworkDenied
        case vpnInactive
    }

    public let status: Status
    public let unsatisfiedReason: UnsatisfiedReason
    public let availableInterfaces: [NWInterface]
    public let isExpensive: Bool
    public let isConstrained: Bool
    public let supportsIPv4: Bool
    public let supportsIPv6: Bool
    public let supportsDNS: Bool
    public let gateways: [NWEndpoint]
    public let localEndpoint: NWEndpoint?
    public let remoteEndpoint: NWEndpoint?

    internal init(_ path: nw_path_t) {
        let s = nw_path_get_status(path)
        if s == nw_path_status_satisfied { status = .satisfied }
        else if s == nw_path_status_satisfiable { status = .requiresConnection }
        else { status = .unsatisfied }
        let r = nw_path_get_unsatisfied_reason(path)
        if r == nw_path_unsatisfied_reason_cellular_denied { unsatisfiedReason = .cellularDenied }
        else if r == nw_path_unsatisfied_reason_wifi_denied { unsatisfiedReason = .wifiDenied }
        else if r == nw_path_unsatisfied_reason_local_network_denied { unsatisfiedReason = .localNetworkDenied }
        else if r == nw_path_unsatisfied_reason_vpn_inactive { unsatisfiedReason = .vpnInactive }
        else { unsatisfiedReason = .notAvailable }
        var interfaces: [NWInterface] = []
        nw_path_enumerate_interfaces(path) { interface in
            interfaces.append(NWInterface(interface))
            return true
        }
        availableInterfaces = interfaces
        isExpensive = nw_path_is_expensive(path)
        isConstrained = nw_path_is_constrained(path)
        supportsIPv4 = nw_path_has_ipv4(path)
        supportsIPv6 = nw_path_has_ipv6(path)
        supportsDNS = nw_path_has_dns(path)
        gateways = []
        localEndpoint = nw_path_copy_effective_local_endpoint(path).flatMap { NWEndpoint($0) }
        remoteEndpoint = nw_path_copy_effective_remote_endpoint(path).flatMap { NWEndpoint($0) }
    }

    public func usesInterfaceType(_ type: NWInterface.InterfaceType) -> Bool {
        return availableInterfaces.contains { $0.type == type }
    }

    public static func == (lhs: NWPath, rhs: NWPath) -> Bool {
        return lhs.status == rhs.status && lhs.availableInterfaces == rhs.availableInterfaces &&
            lhs.isExpensive == rhs.isExpensive && lhs.isConstrained == rhs.isConstrained &&
            lhs.supportsIPv4 == rhs.supportsIPv4 && lhs.supportsIPv6 == rhs.supportsIPv6 &&
            lhs.supportsDNS == rhs.supportsDNS && lhs.localEndpoint == rhs.localEndpoint &&
            lhs.remoteEndpoint == rhs.remoteEndpoint
    }

    public var debugDescription: String {
        let s: String
        switch status {
        case .satisfied: s = "satisfied"
        case .unsatisfied: s = "unsatisfied"
        case .requiresConnection: s = "satisfiable"
        }
        return s + " (" + availableInterfaces.map { $0.name }.joined(separator: ", ") + ")"
    }
}

public final class NWPathMonitor {
    private let monitor: nw_path_monitor_t
    private let lock = NSLock()
    private var _currentPath: NWPath?
    private var _handler: ((NWPath) -> Void)?
    public private(set) var queue: DispatchQueue?

    public init() {
        monitor = nw_path_monitor_create()
    }

    public init(requiredInterfaceType: NWInterface.InterfaceType) {
        monitor = nw_path_monitor_create_with_type(requiredInterfaceType.c)
    }

    public init(prohibitedInterfaceTypes: [NWInterface.InterfaceType]) {
        monitor = nw_path_monitor_create()
        for type in prohibitedInterfaceTypes {
            nw_path_monitor_prohibit_interface_type(monitor, type.c)
        }
    }

    public var currentPath: NWPath {
        lock.lock()
        defer { lock.unlock() }
        if let path = _currentPath { return path }
        return NWPath(nw_minkar_path_monitor_copy_current_path(monitor))
    }

    public var pathUpdateHandler: ((NWPath) -> Void)? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _handler
        }
        set {
            lock.lock()
            _handler = newValue
            lock.unlock()
        }
    }

    public func start(queue: DispatchQueue) {
        self.queue = queue
        nw_path_monitor_set_queue(monitor, queue)
        nw_path_monitor_set_update_handler(monitor) { [weak self] path in
            guard let self = self else { return }
            let p = NWPath(path)
            self.lock.lock()
            self._currentPath = p
            let handler = self._handler
            self.lock.unlock()
            handler?(p)
        }
        nw_path_monitor_start(monitor)
    }

    public func cancel() {
        nw_path_monitor_cancel(monitor)
    }
}
