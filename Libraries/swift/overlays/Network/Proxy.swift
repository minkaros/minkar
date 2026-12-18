// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Proxy configurations (API 24), on Network.framework's C proxy
// configurations. Binaries built against a later SDK look the type up in
// Network.framework, which re-exports this library
// (Frameworks/Network/libswiftNetwork.tbd). Minkar's connections do not
// go through proxies yet: a configuration is kept and handed on (to
// WKWebsiteDataStore.proxyConfigurations), not applied.

import Foundation
@_implementationOnly import _MinkarNetwork

public struct ProxyConfiguration: Hashable {
    private final class Box {
        let c: nw_proxy_config_t
        init(_ c: nw_proxy_config_t) { self.c = c }
    }

    private let box: Box
    public let httpCONNECTEndpoint: NWEndpoint
    public let usesTLS: Bool
    public var allowFailover: Bool = false
    public var excludedDomains: [String] = []
    public var matchDomains: [String] = []

    public init(httpCONNECTProxy: NWEndpoint, tlsOptions: NWProtocolTLS.Options? = nil) {
        httpCONNECTEndpoint = httpCONNECTProxy
        usesTLS = tlsOptions != nil
        let endpoint = httpCONNECTProxy.c ?? nw_endpoint_create_host("localhost", "0")
        box = Box(nw_proxy_config_create_http_connect(endpoint, tlsOptions?.c))
    }

    public static func == (lhs: ProxyConfiguration, rhs: ProxyConfiguration) -> Bool {
        return lhs.httpCONNECTEndpoint == rhs.httpCONNECTEndpoint && lhs.usesTLS == rhs.usesTLS &&
            lhs.allowFailover == rhs.allowFailover && lhs.excludedDomains == rhs.excludedDomains &&
            lhs.matchDomains == rhs.matchDomains
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(httpCONNECTEndpoint)
        hasher.combine(usesTLS)
    }
}
