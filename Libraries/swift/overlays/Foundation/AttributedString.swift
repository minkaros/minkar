// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 21 (12.0): AttributedString, its attribute container and its
// Markdown initializer. Minkar's own, written from the public
// documentation of Foundation's Swift API, for the symbols the designated
// apps' binaries import (~/importados-swift.tsv of the swift-overlays
// group, 17 Dec 2026): a string with an attribute container, and the text
// of a Markdown source. The text is the source without its markup
// (CommonMark's inline and block syntax, as far as this parser goes);
// the attributes Markdown gives (emphasis, links, code, the blocks'
// presentation intents) are not kept, and the first time markup is
// dropped the noisy stub log says so.

@_exported import Foundation

/// A collection of attributes for an attributed string. Minkar's keeps none.
@available(macOS 12.0, *)
public struct AttributeContainer: Hashable {
    /// An empty container.
    public init() {}
}

/// A string with attributes on ranges of its characters. Minkar's keeps
/// the characters; its attributes are not kept.
@available(macOS 12.0, *)
public struct AttributedString: Hashable, CustomStringConvertible {
    internal var string: String

    /// An empty attributed string.
    public init() {
        self.string = ""
    }

    /// `string`, with `attributes` on all of it.
    public init(_ string: String, attributes: AttributeContainer = .init()) {
        self.string = string
    }

    /// The text of the Markdown source `markdown`.
    public init(markdown: String, options: MarkdownParsingOptions = .init(), baseURL: URL? = nil) throws {
        let text: String
        switch options.interpretedSyntax {
        case .full:
            text = _MinkarMarkdown.blocks(markdown)
        case .inlineOnly:
            text = _MinkarMarkdown.inline(Substring(markdown))
                .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
                .joined(separator: " ")
        case .inlineOnlyPreservingWhitespace:
            text = _MinkarMarkdown.inline(Substring(markdown))
        }
        if text != markdown {
            _minkarStub("AttributedString(markdown:options:baseURL:): Markdown's attributes")
        }
        self.string = text
    }

    public var description: String {
        return string
    }

    /// How AttributedString(markdown:) reads its source.
    public struct MarkdownParsingOptions: Hashable {
        /// Which of Markdown's syntax is read.
        public enum InterpretedSyntax: Hashable {
            /// All of it: blocks and inline elements.
            case full
            /// Inline elements only; whitespace runs become one space.
            case inlineOnly
            /// Inline elements only; whitespace is kept as written.
            case inlineOnlyPreservingWhitespace
        }

        /// What a source that cannot be read gives.
        public enum FailurePolicy: Hashable {
            /// An error.
            case throwError
            /// What could be read.
            case returnPartiallyParsedIfPossible
        }

        public var allowsExtendedAttributes: Bool
        public var interpretedSyntax: InterpretedSyntax
        public var failurePolicy: FailurePolicy
        public var languageCode: String?

        public init(allowsExtendedAttributes: Bool = false,
                    interpretedSyntax: InterpretedSyntax = .full,
                    failurePolicy: FailurePolicy = .throwError,
                    languageCode: String? = nil) {
            self.allowsExtendedAttributes = allowsExtendedAttributes
            self.interpretedSyntax = interpretedSyntax
            self.failurePolicy = failurePolicy
            self.languageCode = languageCode
        }
    }
}

/// The text of Markdown: CommonMark's markup taken out.
internal enum _MinkarMarkdown {
    private static let punctuation = Set("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~")

    /// The text of a document: its blocks' text, one after the other (the
    /// blocks' separation is a presentation intent, not text).
    static func blocks(_ source: String) -> String {
        var out = ""
        var paragraph: [Substring] = []
        var fence: Substring? = nil

        func flush() {
            guard !paragraph.isEmpty else { return }
            var text = ""
            for (i, line) in paragraph.enumerated() {
                var l = line
                var hard = false
                if l.hasSuffix("  ") || l.hasSuffix("\\") {
                    hard = true
                    l = l.hasSuffix("\\") ? l.dropLast() : l
                }
                text += l.trimmingCharacters(in: .whitespaces)
                if i < paragraph.count - 1 { text += hard ? "\n" : " " }
            }
            out += inline(Substring(text))
            paragraph.removeAll()
        }

        for rawLine in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = rawLine.drop(while: { $0 == " " })
            if let open = fence {
                if trimmed.hasPrefix(open) {
                    fence = nil
                } else {
                    out += rawLine + "\n"
                }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flush()
                fence = trimmed.prefix(3)
                continue
            }
            if trimmed.isEmpty {
                flush()
                continue
            }
            var line = Substring(trimmed)
            // Block quotes, headings and list markers: their content only.
            while line.hasPrefix(">") {
                line = line.dropFirst().drop(while: { $0 == " " })
            }
            let hashes = line.prefix(while: { $0 == "#" })
            if (1...6).contains(hashes.count),
               line.count == hashes.count || line.dropFirst(hashes.count).first == " " {
                flush()
                var heading = line.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces)
                while heading.hasSuffix("#") { heading.removeLast() }
                out += inline(Substring(heading.trimmingCharacters(in: .whitespaces)))
                continue
            }
            if let first = line.first, "-*+".contains(first), line.dropFirst().first == " " {
                flush()
                line = line.dropFirst(2)
            } else {
                let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
                let rest = line.dropFirst(digits.count)
                if (1...9).contains(digits.count), let mark = rest.first, mark == "." || mark == ")",
                   rest.dropFirst().first == " " {
                    flush()
                    line = rest.dropFirst(2)
                }
            }
            paragraph.append(line)
        }
        flush()
        return out
    }

    /// The text of inline Markdown: escapes, code spans, links and images,
    /// autolinks, and emphasis and strikethrough delimiters that close.
    static func inline(_ source: Substring) -> String {
        let chars = Array(source)
        var out = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count, punctuation.contains(chars[i + 1]) {
                out.append(chars[i + 1])
                i += 2
                continue
            }
            if c == "`" {
                let run = count(chars, from: i, of: "`")
                if let close = findRun(chars, from: i + run, of: "`", length: run) {
                    var code = String(chars[(i + run)..<close])
                    if code.count >= 2, code.first == " ", code.last == " " {
                        code = String(code.dropFirst().dropLast())
                    }
                    out += code
                    i = close + run
                    continue
                }
                out += String(repeating: "`", count: run)
                i += run
                continue
            }
            if c == "[" || (c == "!" && i + 1 < chars.count && chars[i + 1] == "[") {
                let open = c == "!" ? i + 1 : i
                if let (textEnd, end) = link(chars, open: open) {
                    out += inline(Substring(String(chars[(open + 1)..<textEnd])))
                    i = end
                    continue
                }
            }
            if c == "<", let close = chars[i...].firstIndex(of: ">") {
                let inside = String(chars[(i + 1)..<close])
                if inside.contains(":") && !inside.contains(" ") || inside.contains("@") && !inside.contains(" ") {
                    out += inside
                    i = close + 1
                    continue
                }
            }
            if c == "*" || c == "_" || c == "~" {
                let run = count(chars, from: i, of: c)
                let before: Character? = i > 0 ? chars[i - 1] : nil
                let after: Character? = i + run < chars.count ? chars[i + run] : nil
                let opens = after.map { !$0.isWhitespace } ?? false
                let intraword = (before?.isLetter ?? false) && (after?.isLetter ?? false)
                if opens && !(c == "_" && intraword) && (c != "~" || run == 2),
                   let close = findClosing(chars, from: i + run, of: c, length: run) {
                    out += inline(Substring(String(chars[(i + run)..<close])))
                    i = close + run
                    continue
                }
                out += String(repeating: c, count: run)
                i += run
                continue
            }
            out.append(c)
            i += 1
        }
        return out
    }

    private static func count(_ chars: [Character], from start: Int, of c: Character) -> Int {
        var n = 0
        while start + n < chars.count && chars[start + n] == c { n += 1 }
        return n
    }

    // A run of exactly `length` `c`s at or after `start`.
    private static func findRun(_ chars: [Character], from start: Int, of c: Character, length: Int) -> Int? {
        var j = start
        while j < chars.count {
            if chars[j] == c {
                let run = count(chars, from: j, of: c)
                if run == length { return j }
                j += run
            } else {
                j += 1
            }
        }
        return nil
    }

    // A closing delimiter run: `length` `c`s, not after whitespace.
    private static func findClosing(_ chars: [Character], from start: Int, of c: Character, length: Int) -> Int? {
        var j = start
        while j < chars.count {
            if chars[j] == c {
                let run = count(chars, from: j, of: c)
                if run == length && j > start && !chars[j - 1].isWhitespace { return j }
                j += run
            } else {
                j += 1
            }
        }
        return nil
    }

    // [text](destination): the index of the text's "]" and the index after ")".
    private static func link(_ chars: [Character], open: Int) -> (Int, Int)? {
        var depth = 0
        var j = open
        while j < chars.count {
            if chars[j] == "\\" { j += 2; continue }
            if chars[j] == "[" { depth += 1 }
            if chars[j] == "]" {
                depth -= 1
                if depth == 0 { break }
            }
            j += 1
        }
        guard j + 1 < chars.count, chars[j] == "]", chars[j + 1] == "(",
              let close = chars[(j + 2)...].firstIndex(of: ")") else { return nil }
        return (j, close + 1)
    }
}
