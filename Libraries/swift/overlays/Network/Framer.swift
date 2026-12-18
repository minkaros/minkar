// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Framers: an application protocol a program implements
// (NWProtocolFramerImplementation), on Network.framework's C framers.

import Foundation
import Dispatch
@_implementationOnly import _MinkarNetwork

public protocol NWProtocolFramerImplementation: AnyObject {
    static var label: String { get }
    init(framer: NWProtocolFramer.Instance)
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult
    func handleInput(framer: NWProtocolFramer.Instance) -> Int
    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int,
                      isComplete: Bool)
    func wakeup(framer: NWProtocolFramer.Instance)
    func stop(framer: NWProtocolFramer.Instance) -> Bool
    func cleanup(framer: NWProtocolFramer.Instance)
}

/// The values a program keeps in a framer message.
private final class FramerMessageValues {
    var values: [String: Any] = [:]
}

private let framerValuesKey = "org.minkar.network.swift-values"

public class NWProtocolFramer: NWProtocol {
    public enum StartResult {
        case ready
        case willMarkReady
    }

    public class Definition: NWProtocolDefinition {
        public init(implementation: NWProtocolFramerImplementation.Type) {
            let label = implementation.label
            let definition = nw_framer_create_definition(label, 0) { framer in
                let instance = Instance(framer)
                let impl = implementation.init(framer: instance)
                // The handlers keep the implementation and the instance until
                // the framer's cleanup, which releases them.
                nw_framer_set_input_handler(framer) { _ in
                    return max(0, impl.handleInput(framer: instance))
                }
                nw_framer_set_output_handler(framer) { _, message, length, isComplete in
                    impl.handleOutput(framer: instance, message: Message(message), messageLength: length,
                                      isComplete: isComplete)
                }
                nw_framer_set_wakeup_handler(framer) { _ in
                    impl.wakeup(framer: instance)
                }
                nw_framer_set_stop_handler(framer) { _ in
                    return impl.stop(framer: instance)
                }
                nw_framer_set_cleanup_handler(framer) { _ in
                    impl.cleanup(framer: instance)
                }
                switch impl.start(framer: instance) {
                case .ready: return nw_framer_start_result_ready
                case .willMarkReady: return nw_framer_start_result_will_mark_ready
                }
            }
            super.init(definition, name: label)
        }
    }

    public class Options: NWProtocolOptions {
        public init(definition: NWProtocolFramer.Definition) {
            super.init(nw_framer_create_options(definition.c))
        }

        internal override init(_ c: nw_protocol_options_t) {
            super.init(c)
        }
    }

    public class Message: NWProtocolMetadata {
        public init(definition: NWProtocolFramer.Definition) {
            super.init(nw_framer_protocol_create_message(definition.c))
        }

        public init(instance: NWProtocolFramer.Instance) {
            super.init(nw_framer_message_create(instance.c))
        }

        internal override init(_ c: nw_protocol_metadata_t) {
            super.init(c)
        }

        private var store: FramerMessageValues {
            if let p = nw_minkar_framer_message_get_object(c, framerValuesKey) {
                return Unmanaged<FramerMessageValues>.fromOpaque(p).takeUnretainedValue()
            }
            let s = FramerMessageValues()
            // The message retains it.
            nw_minkar_framer_message_set_object(c, framerValuesKey, Unmanaged.passUnretained(s).toOpaque())
            return s
        }

        public subscript(key: String) -> Any? {
            get { return store.values[key] }
            set { store.values[key] = newValue }
        }
    }

    public final class Instance: CustomDebugStringConvertible {
        internal let c: nw_framer_t

        internal init(_ c: nw_framer_t) {
            self.c = c
        }

        public var remote: NWEndpoint? {
            return NWEndpoint(nw_framer_copy_remote_endpoint(c))
        }

        public var local: NWEndpoint? {
            return nw_framer_copy_local_endpoint(c).flatMap { NWEndpoint($0) }
        }

        public var options: NWProtocolFramer.Options {
            return Options(nw_framer_copy_options(c))
        }

        public var isServer: Bool {
            return nw_minkar_framer_is_server(c)
        }

        public func markReady() {
            nw_framer_mark_ready(c)
        }

        public func markFailed(error: NWError?) {
            var code: Int32 = EPROTO
            if case .posix(let p)? = error { code = p.rawValue }
            nw_framer_mark_failed_with_error(c, code)
        }

        public func prependApplicationProtocol(options: NWProtocolOptions) throws {
            if !nw_framer_prepend_application_protocol(c, options.c) {
                throw NWError.posix(.ENOTSUP)
            }
        }

        public func passThroughInput() {
            _minkarStub("Network: NWProtocolFramer.Instance.passThroughInput")
        }

        public func passThroughOutput() {
            _minkarStub("Network: NWProtocolFramer.Instance.passThroughOutput")
        }

        public func parseInput(minimumIncompleteLength: Int, maximumLength: Int,
                               parse: (UnsafeMutableRawBufferPointer?, Bool) -> Int) -> Bool {
            return withoutActuallyEscaping(parse) { parse in
                nw_framer_parse_input(c, max(0, minimumIncompleteLength), max(0, maximumLength), nil) {
                    buffer, length, isComplete in
                    let b = buffer.map { UnsafeMutableRawBufferPointer(start: $0, count: length) }
                    return max(0, parse(b, isComplete))
                }
            }
        }

        public func parseOutput(minimumIncompleteLength: Int, maximumLength: Int,
                                parse: (UnsafeMutableRawBufferPointer?, Bool) -> Int) -> Bool {
            return withoutActuallyEscaping(parse) { parse in
                nw_framer_parse_output(c, max(0, minimumIncompleteLength), max(0, maximumLength), nil) {
                    buffer, length, isComplete in
                    let b = buffer.map { UnsafeMutableRawBufferPointer(start: $0, count: length) }
                    return max(0, parse(b, isComplete))
                }
            }
        }

        public func deliverInput(data: Data, message: NWProtocolFramer.Message, isComplete: Bool) {
            data.withUnsafeBytes { p in
                var empty: UInt8 = 0
                let base = p.bindMemory(to: UInt8.self).baseAddress
                withUnsafePointer(to: &empty) { e in
                    nw_framer_deliver_input(c, base ?? e, data.count, message.c, isComplete)
                }
            }
        }

        public func deliverInputNoCopy(length: Int, message: NWProtocolFramer.Message, isComplete: Bool) -> Bool {
            return nw_framer_deliver_input_no_copy(c, max(0, length), message.c, isComplete)
        }

        public func writeOutput(data: Data) {
            nw_framer_write_output_data(c, data.dispatchData)
        }

        public func writeOutputNoCopy(length: Int) throws {
            if !nw_framer_write_output_no_copy(c, max(0, length)) {
                throw NWError.posix(.EINVAL)
            }
        }

        public func scheduleWakeUp(wakeUpTime: UInt64) {
            nw_framer_schedule_wakeup(c, wakeUpTime)
        }

        public func async(execute block: @escaping () -> Void) {
            nw_framer_async(c, block)
        }

        public var debugDescription: String {
            return "NWProtocolFramer.Instance"
        }
    }
}
