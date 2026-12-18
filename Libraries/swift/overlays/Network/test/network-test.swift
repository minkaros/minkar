// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// network-test: the Network overlay as an app uses it.
//   network-test               NWPathMonitor gives .satisfied; an
//                              NWConnection over TCP to a local NWListener
//                              sends and receives; the same over WebSocket.
//   network-test tls HOST PORT an NWConnection over TLS to a test server
//                              (openssl s_server -rev) whose certificate
//                              the system trusts: what it sends comes back
//                              reversed.
// Prints "ok: ..." or "FAIL: ..." per check and a summary; exits 1 on a
// failure or after 30 seconds.

import Foundation
import Network

let queue = DispatchQueue(label: "network-test")
var passed = 0
var failed = 0
var steps: [() -> Void] = []

func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "ok" : "FAIL"): \(what)")
    if ok { passed += 1 } else { failed += 1 }
}

func finish() -> Never {
    print("network-test: \(passed) passed, \(failed) failed")
    exit(failed == 0 ? 0 : 1)
}

func next() {
    if steps.isEmpty { finish() }
    steps.removeFirst()()
}

// NWPathMonitor reports a satisfied path.
func pathMonitor() {
    let monitor = NWPathMonitor()
    var done = false
    monitor.pathUpdateHandler = { path in
        guard !done else { return }
        done = true
        check(path.status == .satisfied, "NWPathMonitor gives .satisfied (\(path.debugDescription))")
        check(!path.availableInterfaces.isEmpty, "the path has interfaces")
        monitor.cancel()
        next()
    }
    monitor.start(queue: queue)
}

// Receives what came: a whole message, or (TCP, a stream) the bytes there are.
func receive(_ connection: NWConnection, messages: Bool,
             completion: @escaping (Data?, NWError?) -> Void) {
    if messages {
        connection.receiveMessage { data, _, _, error in completion(data, error) }
    } else {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, error in
            completion(data, error)
        }
    }
}

// A local listener echoes what it receives; a connection to it sends a
// message and gets it back.
func echo(name: String, parameters: @escaping () -> NWParameters, messages: Bool, message: Data) {
    let listener: NWListener
    do {
        listener = try NWListener(using: parameters())
    } catch {
        check(false, "\(name): NWListener: \(error)")
        next()
        return
    }
    listener.newConnectionHandler = { server in
        server.start(queue: queue)
        receive(server, messages: messages) { data, error in
            if let data = data {
                server.send(content: data, completion: .contentProcessed { _ in })
            } else {
                check(false, "\(name): the listener's connection received nothing (\(String(describing: error)))")
            }
        }
    }
    listener.stateUpdateHandler = { state in
        switch state {
        case .ready:
            guard let port = listener.port else {
                check(false, "\(name): the listener has no port")
                next()
                return
            }
            check(true, "\(name): NWListener is ready on port \(port.rawValue)")
            let client = NWConnection(host: "127.0.0.1", port: port, using: parameters())
            client.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    check(true, "\(name): NWConnection is ready")
                    client.send(content: message, completion: .contentProcessed { error in
                        check(error == nil, "\(name): sent \(message.count) bytes")
                    })
                    receive(client, messages: messages) { data, error in
                        check(data == message, "\(name): received what was sent back")
                        client.cancel()
                        listener.cancel()
                        next()
                    }
                case .failed(let error), .waiting(let error):
                    check(false, "\(name): NWConnection: \(error)")
                    client.cancel()
                    listener.cancel()
                    next()
                default:
                    break
                }
            }
            client.start(queue: queue)
        case .failed(let error):
            check(false, "\(name): NWListener failed: \(error)")
            next()
        default:
            break
        }
    }
    listener.start(queue: queue)
}

func tcpParameters() -> NWParameters {
    return .tcp
}

func webSocketParameters() -> NWParameters {
    let parameters = NWParameters.tcp
    let options = NWProtocolWebSocket.Options()
    options.autoReplyPing = true
    parameters.defaultProtocolStack.applicationProtocols.insert(options, at: 0)
    return parameters
}

// TLS to a test server that reverses each line it gets.
func tls(host: String, port: UInt16) {
    let connection = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!,
                                  using: .tls)
    connection.stateUpdateHandler = { state in
        switch state {
        case .ready:
            check(true, "TLS: the handshake with \(host):\(port) succeeded")
            if let metadata = connection.metadata(definition: NWProtocolTLS.definition) {
                check(metadata is NWProtocolTLS.Metadata, "TLS: the connection has TLS metadata")
            }
            connection.send(content: Data("minkar\n".utf8), completion: .contentProcessed { error in
                check(error == nil, "TLS: sent a line")
            })
            var received = Data()
            func receive() {
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, isComplete, error in
                    if let data = data { received.append(data) }
                    if received.contains(UInt8(ascii: "\n")) || isComplete || error != nil {
                        check(String(decoding: received, as: UTF8.self).hasPrefix("raknim"),
                              "TLS: received the line reversed (\(String(decoding: received, as: UTF8.self).debugDescription))")
                        connection.cancel()
                        next()
                    } else {
                        receive()
                    }
                }
            }
            receive()
        case .failed(let error), .waiting(let error):
            check(false, "TLS: \(error)")
            connection.cancel()
            next()
        default:
            break
        }
    }
    connection.start(queue: queue)
}

let args = CommandLine.arguments
if args.count == 4 && args[1] == "tls", let port = UInt16(args[3]) {
    steps = [{ tls(host: args[2], port: port) }]
} else {
    steps = [
        pathMonitor,
        { echo(name: "TCP", parameters: tcpParameters, messages: false, message: Data("Minkar over TCP".utf8)) },
        { echo(name: "WebSocket", parameters: webSocketParameters, messages: true, message: Data("Minkar over WebSocket".utf8)) },
    ]
}
queue.async { next() }
queue.asyncAfter(deadline: .now() + 30) {
    check(false, "the tests finished within 30 seconds")
    finish()
}
dispatchMain()
