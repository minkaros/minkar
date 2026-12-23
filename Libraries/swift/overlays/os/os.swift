// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The os overlay (libswiftos): Swift's API on libsystem_trace's os_log
// and os_signpost. Swift 5.4 does not have it in the open; this is
// Minkar's own, written from the public documentation of the os
// framework's Swift API (Logger, OSLog, OSLogType, OSSignpostID,
// os_log(_:dso:log:type:_:), os_signpost(_:dso:log:name:signpostID:)),
// for the symbols the designated apps import (~/importados-swift.tsv of
// the swift-overlays group, 17 Dec 2026). Each function calls what the
// tree's libsystem_trace offers; signposts are recorded nowhere there
// (signpost.c), so these do nothing either.
//
// Some names do not come out of the tree's header as the apps' binaries
// spell them: os_signpost_type_t is a plain uint8_t typedef in
// libsystem_trace's signpost.h, the log is an Objective-C protocol
// (OS_OBJECT_DECL) where the apps name a class, and OSLog's
// init(subsystem:category:) is a factory (os_log_create), which a Swift
// initializer cannot be. Those carry the apps' symbol names with
// @_silgen_name, with the same calling convention (a byte; one object
// pointer; a static method gets its metatype where the allocating
// initializer does, and both take their arguments owned); those that are
// not the API's own names are behind the MinkarABI SPI. Swift's API notes
// for os (the compiler's resource directory) name the types OSLogType and
// OSSignpostType, and leave os_log_create and the signpost functions to a
// class OSLog that this header does not make: the overlay calls them
// through _MinkarOverlaySupport.

@_exported import os
@_implementationOnly import _MinkarOverlaySupport

// MARK: - OSLogType's levels

extension OSLogType {
    /// The default level (OS_LOG_TYPE_DEFAULT).
    public static var `default`: OSLogType { OSLogType(rawValue: 0x00) }
    /// Information that may help troubleshoot (OS_LOG_TYPE_INFO).
    public static var info: OSLogType { OSLogType(rawValue: 0x01) }
    /// Debugging information (OS_LOG_TYPE_DEBUG).
    public static var debug: OSLogType { OSLogType(rawValue: 0x02) }
    /// An error (OS_LOG_TYPE_ERROR).
    public static var error: OSLogType { OSLogType(rawValue: 0x10) }
    /// A fault (OS_LOG_TYPE_FAULT).
    public static var fault: OSLogType { OSLogType(rawValue: 0x11) }
}

// MARK: - OSLog

// Minkar's os/log.h declares the log with OS_OBJECT_DECL, which Swift
// imports as the Objective-C protocol OS_os_log; the apps' binaries spell
// it as a class (So9OS_os_logC). Both are one object pointer, so the API
// that names it carries the apps' symbol with @_silgen_name.

/// The log object at `pointer` (+1 if `retained`).
private func _logObject(_ pointer: UnsafeMutableRawPointer, retained: Bool) -> OS_os_log {
    let object = Unmanaged<AnyObject>.fromOpaque(pointer)
    return unsafeBitCast(retained ? object.takeRetainedValue() : object.takeUnretainedValue(),
                         to: OS_os_log.self)
}

/// `log`'s pointer, +0.
private func _pointer(_ log: OS_os_log) -> UnsafeMutableRawPointer {
    return Unmanaged.passUnretained(log as AnyObject).toOpaque()
}

/// OSLog.default: the default log (OS_LOG_DEFAULT). A static getter of the
/// class gets its metatype, which it does not read.
@usableFromInline
@_silgen_name("$sSo9OS_os_logC0B0E7defaultABvgZ")
internal func _minkarOSLogDefault() -> OS_os_log {
    return _logObject(_minkar_os_log_default(), retained: false)
}

/// OSLog(subsystem:category:): a log object for a subsystem and a
/// category (os_log_create). The allocating initializer gets its metatype,
/// which it does not read, and its arguments owned.
@_spi(MinkarABI)
@_silgen_name("$sSo9OS_os_logC0B0E9subsystem8categoryABSS_SStcfC")
public func _minkarOSLogMake(subsystem: __owned String, category: __owned String) -> OS_os_log {
    return _logObject(_minkar_os_log_create(subsystem, category), retained: true)
}

// MARK: - os_log with a format and arguments

/// Writes `message`, formatted with `args`, to `log` at `type`'s level.
private func _log(_ message: StaticString, _ log: OS_os_log, _ type: OSLogType,
                  _ args: [CVarArg]) {
    let pointer = _pointer(log)
    guard _minkar_os_log_type_enabled(pointer, type.rawValue) else {
        return
    }
    withVaList(args) { va in
        if message.hasPointerRepresentation {
            os_log_with_args(pointer, type.rawValue,
                             UnsafeRawPointer(message.utf8Start).assumingMemoryBound(to: CChar.self),
                             va, nil)
        } else {
            message.description.withCString { os_log_with_args(pointer, type.rawValue, $0, va, nil) }
        }
    }
    withExtendedLifetime(log) {}
}

/// os_log(_:dso:log:type:_:) (API 19's form, macOS 10.12).
@_silgen_name("$s2os0A4_log_3dso0B04type_ys12StaticStringV_SVSgSo03OS_a1_B0CSo0a1_b1_D2_tas7CVarArg_pdtF")
public func os_log(_ message: StaticString, dso: UnsafeRawPointer? = #dsohandle,
                   log: OS_os_log = _minkarOSLogDefault(), type: OSLogType = .default,
                   _ args: CVarArg...) {
    _log(message, log, type, args)
}

/// os_log(_:dso:log:_:_:) (macOS 10.14): the level first.
@_silgen_name("$s2os0A4_log_3dso0B0__ySo0a1_B7_type_ta_SVSo03OS_a1_B0Cs12StaticStringVs7CVarArg_pdtF")
public func os_log(_ type: OSLogType, dso: UnsafeRawPointer = #dsohandle,
                   log: OS_os_log = _minkarOSLogDefault(), _ message: StaticString,
                   _ args: CVarArg...) {
    _log(message, log, type, args)
}

// MARK: - Logger

/// Logger (macOS 11): a log object to write messages to.
public struct Logger: @unchecked Sendable {
    /// The log object the logger writes to.
    public let logObject: OS_os_log

    /// A logger for a subsystem and a category (os_log_create).
    public init(subsystem: String, category: String) {
        logObject = _logObject(_minkar_os_log_create(subsystem, category), retained: true)
    }

    /// A logger that writes to the default log.
    public init() {
        logObject = _minkarOSLogDefault()
    }

    /// A logger that writes to `logObj`.
    public init(_ logObj: OS_os_log) {
        logObject = logObj
    }

    /// logObject's getter, under the apps' name for it.
    @_spi(MinkarABI)
    @_silgen_name("$s2os6LoggerV9logObjectSo03OS_a1_C0Cvg")
    public func _minkarLogObject() -> OS_os_log {
        return logObject
    }
}

// MARK: - Signposts

/// OSSignpostID (macOS 10.14): the identifier of a signpost.
public struct OSSignpostID: Sendable, Hashable, Comparable {
    /// The identifier's value (os_signpost_id_t).
    public let rawValue: os_signpost_id_t

    /// An identifier with the given value.
    public init(_ value: os_signpost_id_t) {
        rawValue = value
    }

    /// A new identifier, unique within `log` (os_signpost_id_generate).
    public init(log: OS_os_log) {
        rawValue = _minkar_os_signpost_id_generate(_pointer(log))
    }

    /// init(log:), under the apps' name for it (the allocating initializer
    /// of a struct: its arguments owned).
    @_spi(MinkarABI)
    @_silgen_name("$s2os12OSSignpostIDV3logACSo03OS_a1_D0C_tcfC")
    public static func _minkarMake(log: __owned OS_os_log) -> OSSignpostID {
        return OSSignpostID(log: log)
    }

    /// The identifier for `object` within `log`
    /// (os_signpost_id_make_with_pointer).
    public init(log: OS_os_log, object: AnyObject) {
        rawValue = _minkar_os_signpost_id_make_with_pointer(_pointer(log),
                                                             Unmanaged.passUnretained(object).toOpaque())
    }

    /// The identifier that marks an invalid signpost
    /// (OS_SIGNPOST_ID_INVALID, libsystem_trace's signpost.h: ~0).
    public static var invalid: OSSignpostID { OSSignpostID(~0) }

    /// The null identifier (OS_SIGNPOST_ID_NULL: 0).
    public static var null: OSSignpostID { OSSignpostID(0) }

    /// The identifier for signposts that never overlap
    /// (OS_SIGNPOST_ID_EXCLUSIVE, signpost.h).
    public static var exclusive: OSSignpostID { OSSignpostID(0xeeeeb0b5b2b2eeee) }

    public static func < (lhs: OSSignpostID, rhs: OSSignpostID) -> Bool {
        return lhs.rawValue < rhs.rawValue
    }
}

// OSSignpostType's levels, as the apps name them (os_signpost_type_t is a
// UInt8 here: see the top of this file).
extension UInt8 {
    /// OSSignpostType.begin (OS_SIGNPOST_INTERVAL_BEGIN, signpost.h).
    @_spi(MinkarABI)
    @_silgen_name("$sSo18os_signpost_type_ta0A0E5beginABvgZ")
    public static func _minkarSignpostBegin() -> UInt8 { 0x01 }

    /// OSSignpostType.end (OS_SIGNPOST_INTERVAL_END, signpost.h).
    @_spi(MinkarABI)
    @_silgen_name("$sSo18os_signpost_type_ta0A0E3endABvgZ")
    public static func _minkarSignpostEnd() -> UInt8 { 0x02 }
}

/// os_signpost(_:dso:log:name:signpostID:): libsystem_trace records
/// signposts nowhere and says so (os_signpost_enabled is false); if it
/// ever is enabled, this says it is a stub.
@_spi(MinkarABI)
@_silgen_name("$s2os0A9_signpost_3dso3log4name0B2IDySo0a1_B7_type_ta_SVSo03OS_a1_D0Cs12StaticStringVAA010OSSignpostF0VtF")
public func _minkarSignpost(_ type: UInt8, dso: UnsafeRawPointer, log: OS_os_log,
                            name: StaticString, signpostID: OSSignpostID) {
    if _minkar_os_signpost_enabled(_pointer(log)) {
        _minkarStub("os_signpost(_:dso:log:name:signpostID:)")
    }
}

/// os_signpost(_:dso:log:name:signpostID:_:_:), with a format.
@_spi(MinkarABI)
@_silgen_name("$s2os0A9_signpost_3dso3log4name0B2ID__ySo0a1_B7_type_ta_SVSo03OS_a1_D0Cs12StaticStringVAA010OSSignpostF0VALs7CVarArg_pdtF")
public func _minkarSignpost(_ type: UInt8, dso: UnsafeRawPointer, log: OS_os_log,
                            name: StaticString, signpostID: OSSignpostID,
                            _ format: StaticString, _ arguments: CVarArg...) {
    if _minkar_os_signpost_enabled(_pointer(log)) {
        _minkarStub("os_signpost(_:dso:log:name:signpostID:_:_:)")
    }
}

// MARK: - OSAllocatedUnfairLock

/// OSAllocatedUnfairLock (macOS 13): an unfair lock, allocated on the
/// heap with the state it protects.
///
/// MINKAR-INTERFACE-UNSOURCED-WAITING: the layout. The apps import only this
/// type's descriptor, so their own code may lay it out; the public
/// documentation says the lock is allocated (with its state) but not how
/// the structure holds it. Here: one reference to a ManagedBuffer whose
/// header is the state and whose one element is the os_unfair_lock.
/// Searched for in group cr/unsourced-11 (21 Dec 2026) without a source;
/// not searched again (Docs/Licensing.md).
@available(macOS 13.0, *)
public struct OSAllocatedUnfairLock<State>: @unchecked Sendable {
    internal let _buffer: ManagedBuffer<State, os_unfair_lock>

    /// A lock protecting `initialState`.
    public init(uncheckedState initialState: State) {
        _buffer = ManagedBuffer<State, os_unfair_lock>.create(minimumCapacity: 1) { _ in
            initialState
        }
        _buffer.withUnsafeMutablePointerToElements { $0.initialize(to: os_unfair_lock()) }
    }

    /// A lock protecting `initialState`.
    public init(initialState: State) {
        self.init(uncheckedState: initialState)
    }

    /// Runs `body` with the state, the lock held.
    public func withLockUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R {
        return try _buffer.withUnsafeMutablePointers { state, lock in
            os_unfair_lock_lock(lock)
            defer { os_unfair_lock_unlock(lock) }
            return try body(&state.pointee)
        }
    }

    /// Runs `body` with the state, the lock held.
    public func withLock<R>(_ body: @Sendable (inout State) throws -> R) rethrows -> R {
        return try withLockUnchecked(body)
    }

    /// Runs `body` with the lock held, if it can be taken now; nil if not.
    public func withLockIfAvailableUnchecked<R>(_ body: (inout State) throws -> R) rethrows -> R? {
        return try _buffer.withUnsafeMutablePointers { state, lock in
            guard os_unfair_lock_trylock(lock) else { return nil }
            defer { os_unfair_lock_unlock(lock) }
            return try body(&state.pointee)
        }
    }

    /// Takes the lock.
    public func lock() {
        _buffer.withUnsafeMutablePointerToElements { os_unfair_lock_lock($0) }
    }

    /// Releases the lock.
    public func unlock() {
        _buffer.withUnsafeMutablePointerToElements { os_unfair_lock_unlock($0) }
    }

    /// Takes the lock if it can be taken now.
    public func lockIfAvailable() -> Bool {
        return _buffer.withUnsafeMutablePointerToElements { os_unfair_lock_trylock($0) }
    }
}

@available(macOS 13.0, *)
extension OSAllocatedUnfairLock where State == () {
    /// A lock that protects no state.
    public init() {
        self.init(uncheckedState: ())
    }
}
