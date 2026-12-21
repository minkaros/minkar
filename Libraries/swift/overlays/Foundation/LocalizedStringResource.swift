// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 22 (13.0): LocalizedStringResource, a localizable string to be
// looked up later (in the locale and bundle it names), and
// CustomLocalizedStringResourceConvertible. Minkar's own, written from
// the public documentation of Foundation's Swift API and the names
// (demangled) of the symbols UTM imports (group cr/cyberduck-skim-swift,
// 19 Dec 2026). A resource is resolved with Bundle: the table of the
// localization that best matches its locale.

@_exported import Foundation

/// A localizable string: its key, default value, table, locale and bundle,
/// looked up when it is made into a String.
@available(macOS 13.0, *)
public struct LocalizedStringResource: Equatable, Hashable, ExpressibleByStringInterpolation, CustomLocalizedStringResourceConvertible, CustomStringConvertible {
    public typealias StringInterpolation = String.LocalizationValue.StringInterpolation

    /// Where the resource's table is.
    public struct BundleDescription: Hashable, Sendable {
        internal enum _Kind: Hashable {
            case main
            case path(String)
        }

        internal let _kind: _Kind

        public static var main: BundleDescription { BundleDescription(_kind: .main) }

        public static func forClass(_ anyClass: AnyClass) -> BundleDescription {
            BundleDescription(_kind: .path(Bundle(for: anyClass).bundlePath))
        }

        public static func atURL(_ url: URL) -> BundleDescription {
            BundleDescription(_kind: .path(url.path))
        }

        internal var bundle: Bundle {
            switch _kind {
            case .main: return Bundle.main
            case .path(let path): return Bundle(path: path) ?? Bundle.main
            }
        }
    }

    public var key: String
    public var defaultValue: String.LocalizationValue
    public var table: String?
    public var locale: Locale
    public var bundle: BundleDescription
    public var comment: String?

    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current,
                bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.key = keyAndValue.key
        self.defaultValue = keyAndValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
        self.comment = comment?.description
    }

    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil,
                locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.key = key.description
        self.defaultValue = defaultValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
        self.comment = comment?.description
    }

    public init(stringLiteral value: String) {
        self.init(String.LocalizationValue(value))
    }

    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) {
        self.init(String.LocalizationValue(stringInterpolation: stringInterpolation))
    }

    public var localizedStringResource: LocalizedStringResource { self }

    public var description: String { String(localized: self) }
}

/// A value that can be shown as a localized string.
@available(macOS 13.0, *)
public protocol CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { get }
}

@available(macOS 13.0, *)
extension String {
    /// The resource's string: its key looked up in its table, in the
    /// localization of its bundle that matches its locale (else the
    /// bundle's own), the default value when the table lacks it; with the
    /// interpolated values written in.
    public init(localized resource: LocalizedStringResource) {
        let bundle = resource.bundle.bundle
        let table = resource.table ?? "Localizable"
        let format = _lookUp(resource.key, table, bundle, resource.locale) ?? resource.defaultValue.key
        self = _localizedFormat(format, resource.defaultValue.arguments, resource.locale)
    }
}

/// The localizations to try for a locale, best first: its identifier
/// (en_GB), its language and script (zh-Hans), its language (en).
@available(macOS 13.0, *)
internal func _localizationNames(_ locale: Locale) -> [String] {
    var names: [String] = []
    let identifier = locale.identifier
    names.append(identifier)
    names.append(identifier.replacingOccurrences(of: "_", with: "-"))
    if let language = locale.languageCode {
        if let script = locale.scriptCode {
            names.append(language + "-" + script)
        }
        names.append(language)
    }
    return names
}

/// The key's value in the table of the localization that best matches the
/// locale; nil when no table of a matching localization has it.
@available(macOS 13.0, *)
internal func _lookUp(_ key: String, _ table: String, _ bundle: Bundle, _ locale: Locale) -> String? {
    let available = Set(bundle.localizations)
    for name in _localizationNames(locale) where available.contains(name) {
        if let path = bundle.path(forResource: table, ofType: "strings", inDirectory: nil, forLocalization: name),
           let contents = try? String(contentsOfFile: path),
           let strings = contents.propertyListFromStringsFileFormat() as [String: String]?,
           let value = strings[key] {
            return value
        }
    }
    // The bundle's own choice (its preferred localization).
    let value = bundle.localizedString(forKey: key, value: "\u{1}", table: table)
    return value == "\u{1}" ? nil : value
}
