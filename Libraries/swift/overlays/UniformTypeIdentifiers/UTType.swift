// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The UniformTypeIdentifiers overlay (libswiftUniformTypeIdentifiers):
// Swift's UTType and UTTagClass structures (API 20), over the tree's
// Objective-C UTType class (Frameworks/UniformTypeIdentifiers), to which
// UTType bridges. Swift 5.4 does not have it; Minkar's own, written from
// the public documentation of UniformTypeIdentifiers' Swift API (UTType,
// UTTagClass, URLResourceValues.contentType), for the symbols the
// designated apps import (~/importados-swift.tsv, 17 Dec 2026). The
// identifiers of the core types are the tree's (UTCoreTypes.m), the tag
// classes CoreServices' (kUTTagClassFilenameExtension, kUTTagClassMIMEType).

@_exported import UniformTypeIdentifiers
@_exported import Foundation
@_implementationOnly import _MinkarUTTypeObjC

// MARK: - UTTagClass

/// A class of tags that name a type: filename extensions, MIME types.
public struct UTTagClass: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Filename extensions (kUTTagClassFilenameExtension).
    public static var filenameExtension: UTTagClass {
        UTTagClass(rawValue: kUTTagClassFilenameExtension as String)
    }

    /// MIME types (kUTTagClassMIMEType).
    public static var mimeType: UTTagClass {
        UTTagClass(rawValue: kUTTagClassMIMEType as String)
    }

    public var description: String { rawValue }
}

// MARK: - UTType

/// A uniform type: a structure over the Objective-C UTType object.
public struct UTType: Hashable, @unchecked Sendable, CustomStringConvertible,
                      CustomDebugStringConvertible {
    internal let _type: _MinkarObjCUTType

    internal init(_ type: _MinkarObjCUTType) {
        _type = type
    }

    /// The type with this identifier, or nil.
    public init?(_ identifier: String) {
        guard let type = _MinkarObjCUTType(identifier: identifier) else { return nil }
        _type = type
    }

    /// The type a filename extension names, conforming to `supertype`.
    public init?(filenameExtension: String, conformingTo supertype: UTType = .data) {
        guard let type = _MinkarObjCUTType(filenameExtension: filenameExtension,
                                           conformingTo: supertype._type) else { return nil }
        _type = type
    }

    /// The type a MIME type names, conforming to `supertype`.
    public init?(mimeType: String, conformingTo supertype: UTType = .data) {
        guard let type = _MinkarObjCUTType(mimeType: mimeType,
                                           conformingTo: supertype._type) else { return nil }
        _type = type
    }

    /// The type a tag of `tagClass` names, conforming to `supertype`.
    public init?(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) {
        guard let type = _MinkarObjCUTType(tag: tag, tagClass: tagClass.rawValue,
                                           conformingTo: supertype?._type) else { return nil }
        _type = type
    }

    /// A type the app exports (declares in its Info.plist) with this
    /// identifier.
    public init(exportedAs identifier: String, conformingTo parentType: UTType? = nil) {
        guard let type = _MinkarObjCUTType(identifier: identifier) else {
            preconditionFailure("UTType(exportedAs:): \"\(identifier)\" is not a type identifier")
        }
        _type = type
    }

    /// Every type a tag of `tagClass` names, conforming to `supertype`.
    public static func types(tag: String, tagClass: UTTagClass,
                             conformingTo supertype: UTType?) -> [UTType] {
        return _MinkarObjCUTType.types(withTag: tag, tagClass: tagClass.rawValue,
                                       conformingTo: supertype?._type).map(UTType.init)
    }

    /// The type's identifier.
    public var identifier: String { _type.identifier }

    /// The filename extension the type prefers, if any.
    public var preferredFilenameExtension: String? { _type.preferredFilenameExtension }

    /// The MIME type the type prefers, if any.
    public var preferredMIMEType: String? { _type.preferredMIMEType }

    /// The type's description for users, if any.
    public var localizedDescription: String? { _type.localizedDescription }

    /// Whether the type conforms to `type`.
    public func conforms(to type: UTType) -> Bool {
        return _type.conforms(to: type._type)
    }

    /// Whether `type` conforms to this type, and is not it.
    public func isSupertype(of type: UTType) -> Bool {
        return _type.isSupertype(of: type._type)
    }

    /// Whether this type conforms to `type`, and is not it.
    public func isSubtype(of type: UTType) -> Bool {
        return _type.isSubtype(of: type._type)
    }

    public static func == (lhs: UTType, rhs: UTType) -> Bool {
        return lhs._type.isEqual(rhs._type)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(_type.hash)
    }

    public var description: String { identifier }
    public var debugDescription: String { identifier }
}

// The core types the apps name (UTCoreTypes.h of the tree).
extension UTType {
    public static var item: UTType { UTType(UTTypeItem) }
    public static var content: UTType { UTType(UTTypeContent) }
    public static var data: UTType { UTType(UTTypeData) }
    public static var directory: UTType { UTType(UTTypeDirectory) }
    public static var folder: UTType { UTType(UTTypeFolder) }
    public static var package: UTType { UTType(UTTypePackage) }
    public static var bundle: UTType { UTType(UTTypeBundle) }
    public static var application: UTType { UTType(UTTypeApplication) }
    public static var applicationBundle: UTType { UTType(UTTypeApplicationBundle) }
    public static var executable: UTType { UTType(UTTypeExecutable) }
    public static var unixExecutable: UTType { UTType(UTTypeUnixExecutable) }
    public static var url: UTType { UTType(UTTypeURL) }
    public static var fileURL: UTType { UTType(UTTypeFileURL) }
    public static var text: UTType { UTType(UTTypeText) }
    public static var plainText: UTType { UTType(UTTypePlainText) }
    public static var utf8PlainText: UTType { UTType(UTTypeUTF8PlainText) }
    public static var rtf: UTType { UTType(UTTypeRTF) }
    public static var html: UTType { UTType(UTTypeHTML) }
    public static var json: UTType { UTType(UTTypeJSON) }
    public static var image: UTType { UTType(UTTypeImage) }
    public static var png: UTType { UTType(UTTypePNG) }
}

// MARK: - Bridging to the Objective-C class

extension UTType: _ObjectiveCBridgeable {
    public func _bridgeToObjectiveC() -> _MinkarObjCUTType {
        return _type
    }

    public static func _forceBridgeFromObjectiveC(_ source: _MinkarObjCUTType,
                                                  result: inout UTType?) {
        result = UTType(source)
    }

    public static func _conditionallyBridgeFromObjectiveC(_ source: _MinkarObjCUTType,
                                                          result: inout UTType?) -> Bool {
        result = UTType(source)
        return true
    }

    public static func _unconditionallyBridgeFromObjectiveC(_ source: _MinkarObjCUTType?) -> UTType {
        return UTType(source!)
    }
}

// MARK: - URLResourceValues

extension URLResourceValues {
    /// The resource's type. The tree's Foundation has no
    /// NSURLContentTypeKey yet: the type comes from the type identifier
    /// (NSURLTypeIdentifierKey), when it was asked for.
    public var contentType: UTType? {
        guard let identifier = allValues[.typeIdentifierKey] as? String else { return nil }
        return UTType(identifier)
    }
}
