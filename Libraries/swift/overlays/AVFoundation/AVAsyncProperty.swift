// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The AVFoundation overlay (libswiftAVFoundation): the asynchronous
// loading of an asset's properties (API 21), as far as the designated
// apps import it (~/importados-swift.tsv of the swift-overlays group,
// 17 Dec 2026). Swift 5.4 does not have it in the open; Minkar's own,
// written from the public documentation of AVFoundation's Swift API
// (AVAnyAsyncProperty, AVPartialAsyncProperty, AVAsyncProperty and its
// Status, AVAsynchronousKeyValueLoading's load(_:) and status(of:),
// AVAsset's duration property), on the tree's key-value loading
// (AVAsynchronousKeyValueLoading.h: statusOfValueForKey:error: and
// loadValuesAsynchronouslyForKeys:completionHandler:). A property is its
// key (the Objective-C property's name, as the tree's headers give it)
// and the getter that reads it once loaded.
//
// Two of the apps' symbols are not in the documentation:
// AVPartialAsyncProperty's backDeployedKey and the protocol's value(of:).
// Here backDeployedKey is the property's key, and value(of:) gives the
// loaded value, or throws the error that failed it.

@_exported import AVFoundation
@_exported import CoreMedia
@_exported import Foundation

// MARK: - The properties

/// Any property that loads asynchronously.
public class AVAnyAsyncProperty: CustomStringConvertible, @unchecked Sendable {
    internal let _key: String

    internal init(key: String) {
        _key = key
    }

    public var description: String {
        return "AVAsyncProperty(\(_key))"
    }
}

/// A property of objects of type `Root` that loads asynchronously.
public class AVPartialAsyncProperty<Root>: AVAnyAsyncProperty, @unchecked Sendable {
}

extension AVPartialAsyncProperty {
    /// The key-value loading key the property is loaded by.
    public var backDeployedKey: String {
        return _key
    }
}

/// A property of objects of type `Root`, with values of type `Value`,
/// that loads asynchronously.
public final class AVAsyncProperty<Root, Value>: AVPartialAsyncProperty<Root>, @unchecked Sendable {
    internal let _get: (Root) -> Value

    internal init(key: String, get: @escaping (Root) -> Value) {
        _get = get
        super.init(key: key)
    }

    /// Where the loading of a property's value is.
    public enum Status {
        case notYetLoaded
        case loading
        case loaded(Value)
        case failed(Error)
    }
}

extension AVAsyncProperty.Status: CustomStringConvertible {
    public var description: String {
        switch self {
        case .notYetLoaded: return "notYetLoaded"
        case .loading: return "loading"
        case .loaded(let value): return "loaded(\(value))"
        case .failed(let error): return "failed(\(error))"
        }
    }
}

// MARK: - AVAsset's properties

extension AVPartialAsyncProperty where Root: AVAsset {
    /// The asset's duration (AVAsset's duration).
    public static var duration: AVAsyncProperty<Root, CMTime> {
        return AVAsyncProperty(key: "duration", get: { $0.duration })
    }
}

// MARK: - Loading

extension AVAsynchronousKeyValueLoading {
    /// The error a property that did not load gives when the object gives
    /// none (AVErrorUnknown, the tree's AVError.h).
    private func _unknownError() -> Error {
        return NSError(domain: AVFoundationErrorDomain, code: AVError.Code.unknown.rawValue)
    }

    /// Where the loading of `property` is.
    public func status<T>(of property: AVAsyncProperty<Self, T>) -> AVAsyncProperty<Self, T>.Status {
        var error: NSError?
        switch statusOfValue(forKey: property._key, error: &error) {
        case .loaded:
            return .loaded(property._get(self))
        case .loading:
            return .loading
        case .failed:
            return .failed(error ?? _unknownError())
        case .cancelled:
            return .failed(CancellationError())
        default:
            return .notYetLoaded
        }
    }

    /// The loaded value of `property`, or the error that failed it.
    public func value<T>(of property: AVAsyncProperty<Self, T>) throws -> T {
        switch status(of: property) {
        case .failed(let error):
            throw error
        case .loaded(let value):
            return value
        default:
            return property._get(self)
        }
    }

    /// Loads `property` (loadValuesAsynchronouslyForKeys:completionHandler:)
    /// and gives its value, or throws the error that failed it.
    public func load<T>(_ property: AVAsyncProperty<Self, T>,
                        isolation: isolated (any Actor)? = #isolation) async throws -> T {
        var error: NSError?
        if statusOfValue(forKey: property._key, error: &error) != .loaded {
            let object = self
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                object.loadValuesAsynchronously(forKeys: [property._key]) {
                    continuation.resume()
                }
            }
        }
        return try value(of: property)
    }
}
