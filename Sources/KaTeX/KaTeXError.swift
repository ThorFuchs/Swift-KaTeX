// SPDX-License-Identifier: Apache-2.0
import Foundation

/// A formula parsing, input-length, argument or rendering failure.
///
/// ``MathView`` displays the source when rendering fails. Cancellation is
/// reported separately as `CancellationError`.
public enum KaTeXError: Error, Sendable, Equatable {
    /// KaTeX rejected the TeX, for example an undefined control sequence.
    ///
    /// The diagnostic contains KaTeX's message and, when KaTeX reports one,
    /// the position of the offending token in the source.
    case parse(KaTeXDiagnostic)
    /// The source exceeds `KaTeXRenderer.maximumSourceLength`.
    case tooLong
    /// An argument is invalid: a color the renderer doesn't accept, a font
    /// size or PNG scale that isn't finite and positive, an image that would
    /// be too large, or ``KaTeXOptions`` values KaTeX can't use.
    ///
    /// The associated string describes the problem. Invalid arguments aren't cached.
    case invalidOptions(String)
    /// The engine failed, timed out, or returned no measurable result.
    ///
    /// Engine failures are transient and aren't cached. The associated string
    /// is diagnostic text rather than a stable error code.
    case engine(String)
}

/// KaTeX's explanation of a parse error, with its position when known.
///
/// ``line`` and ``column`` are 1-based; ``column`` and ``utf16Offset`` count
/// UTF-16 code units, like `NSRange` and text views.
/// `String.Index(utf16Offset:in:)` converts the offset. ``message`` is KaTeX's
/// own text and can change between KaTeX versions.
///
/// A diagnostic can be written as a string literal, which sets only its message.
public struct KaTeXDiagnostic: Hashable, Sendable, Codable, CustomStringConvertible, ExpressibleByStringLiteral {
    /// KaTeX's error message.
    public var message: String
    /// The 1-based line of the offending token in the source, if known.
    public var line: Int?
    /// The 1-based column of the offending token in its line, in UTF-16 code units, if known.
    public var column: Int?
    /// The zero-based offset of the offending token in the source, in UTF-16 code units, if known.
    public var utf16Offset: Int?

    /// Creates a diagnostic.
    /// - Parameters:
    ///   - message: KaTeX's error message.
    ///   - line: The 1-based line, if known.
    ///   - column: The 1-based column in UTF-16 code units, if known.
    ///   - utf16Offset: The zero-based offset in UTF-16 code units, if known.
    public init(message: String, line: Int? = nil, column: Int? = nil, utf16Offset: Int? = nil) {
        self.message = message
        self.line = line
        self.column = column
        self.utf16Offset = utf16Offset
    }

    /// Creates a diagnostic for a KaTeX error at a UTF-16 offset in `source`.
    ///
    /// The line and column are derived from the offset; CRLF and CR count as one line end.
    /// - Parameters:
    ///   - message: KaTeX's error message.
    ///   - utf16Offset: KaTeX's position, or `nil` when it reported none.
    ///   - source: The TeX source the offset refers to.
    public init(message: String, utf16Offset: Int?, in source: String) {
        self.init(message: message)
        let units = Array(source.utf16)
        guard let offset = utf16Offset, offset >= 0, offset <= units.count else { return }
        var line = 1
        var lineStart = 0
        var index = 0
        while index < offset {
            let unit = units[index]
            if unit == 0x0A || (unit == 0x0D && (index + 1 >= units.count || units[index + 1] != 0x0A)) {
                line += 1
                lineStart = index + 1
            }
            index += 1
        }
        self.line = line
        self.column = offset - lineStart + 1
        self.utf16Offset = offset
    }

    /// Creates a diagnostic that has only a message.
    /// - Parameter value: KaTeX's error message.
    public init(stringLiteral value: String) {
        self.init(message: value)
    }

    /// The message, preceded by the position when it's known.
    public var description: String {
        switch (line, column) {
        case let (line?, column?): "Line \(line), column \(column): \(message)"
        case let (line?, nil): "Line \(line): \(message)"
        default: message
        }
    }
}
