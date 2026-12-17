// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// FileHandle's throwing API (API 19) where Swift's names cannot come
// from the header: the offset methods return it, and write(contentsOf:)
// takes any DataProtocol.

@_exported import Foundation

extension FileHandle {
    @available(macOS 10.15, *)
    public func offset() throws -> UInt64 {
        var offset: UInt64 = 0
        try __getOffset(&offset)
        return offset
    }

    @available(macOS 10.15, *)
    @discardableResult
    public func seekToEnd() throws -> UInt64 {
        var offset: UInt64 = 0
        try __seek(toEndReturningOffset: &offset)
        return offset
    }

    @available(macOS 10.15, *)
    public func write<T: DataProtocol>(contentsOf data: T) throws {
        for region in data.regions {
            try region.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress, bytes.count > 0 {
                    try __write(contentsOf: Data(bytesNoCopy: UnsafeMutableRawPointer(mutating: base),
                                                 count: bytes.count, deallocator: .none))
                }
            }
        }
    }
}

// read(upToCount:) and readToEnd() (API 19) under the names the designated
// apps' binaries import (~/importados-swift.tsv of the swift-overlays
// group, 17 Dec 2026): methods of Foundation's overlay. Minkar's
// NSFileHandle.h names the Objective-C methods so (NS_SWIFT_NAME), which
// takes the names from an overlay method of the same signature; these
// carry the overlay's symbols with @_silgen_name and call them, behind the
// MinkarABI SPI.
extension FileHandle {
    @_spi(MinkarABI)
    @_silgen_name("$sSo12NSFileHandleC10FoundationE9readToEndAC4DataVSgyKF")
    public func _minkarReadToEnd() throws -> Data? {
        return try readToEnd()
    }

    @_spi(MinkarABI)
    @_silgen_name("$sSo12NSFileHandleC10FoundationE4read9upToCountAC4DataVSgSi_tKF")
    public func _minkarRead(upToCount count: Int) throws -> Data? {
        return try read(upToCount: count)
    }
}
