// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 21 (12.0): format styles and parse strategies, and Date's format
// style. Minkar's own, written from the public documentation of
// Foundation's Swift API (FormatStyle, ParseStrategy, ParseableFormatStyle,
// Date.FormatStyle, Date.formatted), for the symbols the designated apps'
// binaries import (~/importados-swift.tsv of the swift-overlays group,
// 17 Dec 2026). The protocols are resilient: a conforming app reaches
// their requirements by descriptor, never by position. Date.FormatStyle
// formats through DateFormatter: a date and time style, or the fields
// asked for as a template (dateFormat(fromTemplate:options:locale:)).

@_exported import Foundation

// MARK: - The protocols

/// A type that converts a value into a representation, such as a string.
@available(macOS 12.0, *)
public protocol FormatStyle: Decodable, Encodable, Hashable {
    associatedtype FormatInput
    associatedtype FormatOutput

    /// The value formatted.
    func format(_ value: FormatInput) -> FormatOutput

    /// This style, formatting for `locale`.
    func locale(_ locale: Locale) -> Self
}

@available(macOS 12.0, *)
extension FormatStyle {
    /// A style that does not depend on the locale is itself in any locale.
    public func locale(_ locale: Locale) -> Self {
        return self
    }
}

/// A type that parses a value from a representation.
@available(macOS 12.0, *)
public protocol ParseStrategy: Decodable, Encodable, Hashable {
    associatedtype ParseInput
    associatedtype ParseOutput

    /// The value `value` represents.
    func parse(_ value: ParseInput) throws -> ParseOutput
}

/// A format style that can also parse what it formats.
@available(macOS 12.0, *)
public protocol ParseableFormatStyle: FormatStyle {
    associatedtype Strategy: ParseStrategy
        where Strategy.ParseInput == FormatOutput, Strategy.ParseOutput == FormatInput

    /// The strategy that parses this style's output.
    var parseStrategy: Strategy { get }
}

// MARK: - Date.FormatStyle

@available(macOS 12.0, *)
extension Date {
    /// Formats a date as a string, by a date and time style or by fields.
    public struct FormatStyle: Foundation.FormatStyle, Codable, Hashable {
        public typealias FormatInput = Date
        public typealias FormatOutput = String

        /// The style of the date part.
        public struct DateStyle: Codable, Hashable {
            internal let rawValue: UInt8
            internal init(rawValue: UInt8) { self.rawValue = rawValue }

            /// No date.
            public static var omitted: DateStyle { return DateStyle(rawValue: 0) }
            /// Numeric month, day and year.
            public static var numeric: DateStyle { return DateStyle(rawValue: 1) }
            /// Abbreviated month name, day and year.
            public static var abbreviated: DateStyle { return DateStyle(rawValue: 2) }
            /// Full month name, day and year.
            public static var long: DateStyle { return DateStyle(rawValue: 3) }
            /// Weekday, full month name, day and year.
            public static var complete: DateStyle { return DateStyle(rawValue: 4) }

            public static func == (lhs: DateStyle, rhs: DateStyle) -> Bool {
                return lhs.rawValue == rhs.rawValue
            }

            internal var formatterStyle: DateFormatter.Style {
                switch rawValue {
                case 1: return .short
                case 2: return .medium
                case 3: return .long
                case 4: return .full
                default: return .none
                }
            }
        }

        /// The style of the time part.
        public struct TimeStyle: Codable, Hashable {
            internal let rawValue: UInt8
            internal init(rawValue: UInt8) { self.rawValue = rawValue }

            /// No time.
            public static var omitted: TimeStyle { return TimeStyle(rawValue: 0) }
            /// Hour and minute.
            public static var shortened: TimeStyle { return TimeStyle(rawValue: 1) }
            /// Hour, minute and second.
            public static var standard: TimeStyle { return TimeStyle(rawValue: 2) }
            /// Hour, minute, second and time zone.
            public static var complete: TimeStyle { return TimeStyle(rawValue: 3) }

            internal var formatterStyle: DateFormatter.Style {
                switch rawValue {
                case 1: return .short
                case 2: return .medium
                case 3: return .full
                default: return .none
                }
            }
        }

        /// The fields a style can ask for, each with its forms.
        public struct Symbol: Codable, Hashable {
            /// The day of the month.
            public struct Day: Codable, Hashable {
                internal let pattern: String
                /// The day's number, with as few digits as it needs.
                public static var defaultDigits: Day { return Day(pattern: "d") }
                /// The day's number, in two digits.
                public static var twoDigits: Day { return Day(pattern: "dd") }
            }

            /// The hour.
            public struct Hour: Codable, Hashable {
                internal let pattern: String

                /// Whether and how an hour shows its period (AM, PM).
                public struct AMPMStyle: Codable, Hashable {
                    internal let pattern: String
                    /// No period.
                    public static var omitted: AMPMStyle { return AMPMStyle(pattern: "") }
                    /// The period, abbreviated, where the locale shows one.
                    public static var abbreviated: AMPMStyle { return AMPMStyle(pattern: "a") }
                    /// The period, in full, where the locale shows one.
                    public static var wide: AMPMStyle { return AMPMStyle(pattern: "aaaa") }
                }

                /// The hour, with as few digits as it needs, in the
                /// locale's clock, with its period as `amPM` says.
                public static func defaultDigits(amPM: AMPMStyle) -> Hour {
                    return Hour(pattern: "j" + amPM.pattern)
                }

                /// The hour, in two digits.
                public static func twoDigits(amPM: AMPMStyle) -> Hour {
                    return Hour(pattern: "jj" + amPM.pattern)
                }
            }

            /// The month.
            public struct Month: Codable, Hashable {
                internal let pattern: String
                /// The month's number, with as few digits as it needs.
                public static var defaultDigits: Month { return Month(pattern: "M") }
                /// The month's number, in two digits.
                public static var twoDigits: Month { return Month(pattern: "MM") }
                /// The month's name, abbreviated.
                public static var abbreviated: Month { return Month(pattern: "MMM") }
                /// The month's name, in full.
                public static var wide: Month { return Month(pattern: "MMMM") }
            }

            /// The minute.
            public struct Minute: Codable, Hashable {
                internal let pattern: String
                /// The minute, with as few digits as it needs.
                public static var defaultDigits: Minute { return Minute(pattern: "m") }
                /// The minute, in two digits.
                public static var twoDigits: Minute { return Minute(pattern: "mm") }
            }
        }

        // The date and time styles, or the fields asked for (by field
        // name: a later call replaces an earlier one for the same field).
        internal var dateStyle: DateStyle?
        internal var timeStyle: TimeStyle?
        internal var fields: [String: String] = [:]

        /// The locale, calendar and time zone of the formatted string.
        public var locale: Locale
        public var calendar: Calendar
        public var timeZone: TimeZone

        public init(date: DateStyle? = nil, time: TimeStyle? = nil,
                    locale: Locale = .autoupdatingCurrent,
                    calendar: Calendar = .autoupdatingCurrent,
                    timeZone: TimeZone = .autoupdatingCurrent) {
            self.dateStyle = date
            self.timeStyle = time
            self.locale = locale
            self.calendar = calendar
            self.timeZone = timeZone
        }

        private func adding(_ field: String, _ pattern: String) -> FormatStyle {
            var copy = self
            copy.fields[field] = pattern
            return copy
        }

        /// This style, showing the day of the month.
        public func day(_ format: Symbol.Day = .defaultDigits) -> FormatStyle {
            return adding("day", format.pattern)
        }

        /// This style, showing the hour.
        public func hour(_ format: Symbol.Hour = .defaultDigits(amPM: .abbreviated)) -> FormatStyle {
            return adding("hour", format.pattern)
        }

        /// This style, showing the month.
        public func month(_ format: Symbol.Month = .abbreviated) -> FormatStyle {
            return adding("month", format.pattern)
        }

        /// This style, showing the minute.
        public func minute(_ format: Symbol.Minute = .defaultDigits) -> FormatStyle {
            return adding("minute", format.pattern)
        }

        public func locale(_ locale: Locale) -> FormatStyle {
            var copy = self
            copy.locale = locale
            return copy
        }

        public func format(_ value: Date) -> String {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = timeZone
            if !fields.isEmpty {
                // In the order a template is written in; the locale's
                // pattern puts them in its own order.
                let template = ["month", "day", "hour", "minute"].compactMap { fields[$0] }.joined()
                formatter.dateFormat = DateFormatter.dateFormat(fromTemplate: template, options: 0,
                                                                locale: locale) ?? template
            } else if dateStyle == nil && timeStyle == nil {
                // No field and no style: numeric date and shortened time.
                formatter.dateStyle = .short
                formatter.timeStyle = .short
            } else {
                formatter.dateStyle = dateStyle?.formatterStyle ?? .none
                formatter.timeStyle = timeStyle?.formatterStyle ?? .none
            }
            return formatter.string(from: value)
        }
    }

    /// The date as a string, in the date and time styles given.
    @available(macOS 12.0, *)
    public func formatted(date: FormatStyle.DateStyle, time: FormatStyle.TimeStyle) -> String {
        return FormatStyle(date: date, time: time).format(self)
    }

    /// The date, formatted by `format`.
    @available(macOS 12.0, *)
    public func formatted<F: Foundation.FormatStyle>(_ format: F) -> F.FormatOutput
        where F.FormatInput == Date {
        return format.format(self)
    }
}

@available(macOS 12.0, *)
extension FormatStyle where Self == Date.FormatStyle {
    /// A date style that shows the fields asked for of it, or with none, a
    /// numeric date and shortened time.
    public static var dateTime: Date.FormatStyle {
        return Date.FormatStyle()
    }
}
