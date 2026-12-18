// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The engine's log in place of swift-log, with the calls SwiftCrossUI
// makes: warnings and errors go to NSLog ("MinkarViewEngine: ..."), the
// rest only when the MINKAR_VIEWENGINE_DEBUG environment variable is set.
import Foundation

package struct Logger: Sendable {
    package typealias Message = String
    package typealias Metadata = [String: String]
    let label: String
    static let verbose = ProcessInfo.processInfo.environment["MINKAR_VIEWENGINE_DEBUG"] != nil
    package init(label: String) { self.label = label }
    func emit(_ level: String, _ m: String) { NSLog("%@", "\(label): \(level): \(m)") }
    package func trace(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) {}
    package func debug(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) { if Self.verbose { emit("debug", m()) } }
    package func info(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) { if Self.verbose { emit("info", m()) } }
    package func notice(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) { if Self.verbose { emit("notice", m()) } }
    package func warning(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) { emit("warning", m()) }
    package func error(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) { emit("error", m()) }
    package func critical(_ m: @autoclosure () -> Message, metadata: @autoclosure () -> Metadata? = nil, file: String = #fileID, function: String = #function, line: UInt = #line) { emit("critical", m()) }
}

/// The engine's logger (SwiftCrossUI's App.swift declares it; that file is not built).
package let logger = Logger(label: "MinkarViewEngine")
