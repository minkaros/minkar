// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 23 (14.0): URL's path API with percent-encoding chosen by the caller
// and directory hints. Minkar's own, written from the public documentation
// of Foundation's Swift API and the names (demangled) of the symbols IINA
// imports (group cr/cyberduck-skim-swift, 19 Dec 2026), on URLComponents.

@_exported import Foundation

@available(macOS 13.0, *)
extension URL {
    /// Whether a path names a directory: it does, it does not, the file
    /// system is asked, or a trailing slash says so.
    public enum DirectoryHint: Sendable {
        case isDirectory
        case notDirectory
        case checkFileSystem
        case inferFromPath
    }

    /// The host, percent-encoded or decoded.
    public func host(percentEncoded: Bool = true) -> String? {
        guard let components = URLComponents(url: self, resolvingAgainstBaseURL: true) else {
            return nil
        }
        return percentEncoded ? components.percentEncodedHost : components.host
    }

    /// The path, percent-encoded or decoded (a trailing slash kept).
    public func path(percentEncoded: Bool = true) -> String {
        guard let components = URLComponents(url: self, resolvingAgainstBaseURL: true) else {
            return (self as NSURL).path ?? ""
        }
        return percentEncoded ? components.percentEncodedPath : components.path
    }

    /// Appends one path component (a slash in it is part of the name,
    /// percent-encoded), with a trailing slash when it names a directory.
    public mutating func append<S: StringProtocol>(component: S, directoryHint: DirectoryHint = .inferFromPath) {
        let name = String(component)
        // The path's characters, and a slash encoded too (the set is not
        // mutated: CharacterSet.remove does not work on Minkar yet).
        let encoded = (name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name)
            .replacingOccurrences(of: "/", with: "%2F")
        guard var components = URLComponents(url: self, resolvingAgainstBaseURL: true) else {
            return
        }
        var path = components.percentEncodedPath
        if !path.hasSuffix("/") {
            path += "/"
        }
        path += encoded
        let directory: Bool
        switch directoryHint {
        case .isDirectory:
            directory = true
        case .notDirectory:
            directory = false
        case .inferFromPath:
            directory = name.hasSuffix("/")
        case .checkFileSystem:
            var isDirectory: ObjCBool = false
            let decoded = path.removingPercentEncoding ?? path
            directory = isFileURL && FileManager.default.fileExists(atPath: decoded, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }
        if directory && !path.hasSuffix("/") {
            path += "/"
        }
        components.percentEncodedPath = path
        if let url = components.url {
            self = url
        }
    }
}
