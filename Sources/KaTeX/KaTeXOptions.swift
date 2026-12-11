// SPDX-License-Identifier: Apache-2.0
import CryptoKit
import Foundation

/// The KaTeX settings used for every output: artwork, HTML and MathML.
///
/// Pass the same value to ``KaTeXRenderer/render(_:displayMode:fontSize:color:options:)``,
/// ``KaTeXRenderer/mathML(_:displayMode:options:)`` and
/// ``KaTeXEngine/renderHTML(_:displayMode:options:)`` so that a formula parses
/// the same way in each. The defaults match the settings used before options
/// existed: `strict: .ignore`, `maxExpand: 1000`, `maxSize: 50` and
/// `trust: false`, with no macros.
///
/// The value is part of ``ArtworkKey`` through ``digest``.
public struct KaTeXOptions: Hashable, Sendable, Codable {
    /// How KaTeX treats input that is valid KaTeX but not valid LaTeX.
    public enum Strictness: String, Hashable, Sendable, Codable, CaseIterable {
        /// Accept the input silently.
        case ignore
        /// Accept the input. KaTeX logs a warning where a console exists.
        case warn
        /// Reject the input with ``KaTeXError/parse(_:)``.
        case error
    }

    /// How KaTeX treats LaTeX-incompatible input. The default is ``KaTeXOptions/Strictness/ignore``.
    public var strict: Strictness
    /// The maximum number of macro expansions, which bounds recursive macros. The default is 1000.
    public var maxExpand: Int
    /// The largest size, in ems, that a user can request with commands such as `\rule`.
    /// The default is 50.
    public var maxSize: Double
    /// Whether commands such as `\href`, `\url`, `\includegraphics` and `\htmlClass`
    /// produce links, images and attributes. The default is `false`, which renders
    /// them as text.
    ///
    /// Artwork never loads from the network, whatever this value. HTML from
    /// ``KaTeXEngine/renderHTML(_:displayMode:options:)`` with `trust` enabled
    /// can contain links and image URLs from the source.
    public var trust: Bool
    /// Macros available to every formula, such as `["\\RR": "\\mathbb{R}"]`.
    ///
    /// Each name includes its backslash. Definitions made inside a formula with
    /// `\gdef` don't change this table and don't reach later formulas.
    public var macros: [String: String]

    /// Creates options. The defaults match earlier releases.
    ///
    /// - Parameters:
    ///   - strict: How to treat LaTeX-incompatible input.
    ///   - maxExpand: The maximum number of macro expansions; at least 0.
    ///   - maxSize: The largest user-requested size in ems; finite and at least 0.
    ///   - trust: Whether link, image and attribute commands take effect.
    ///   - macros: Macros available to every formula.
    public init(strict: Strictness = .ignore, maxExpand: Int = 1000, maxSize: Double = 50,
                trust: Bool = false, macros: [String: String] = [:]) {
        self.strict = strict
        self.maxExpand = maxExpand
        self.maxSize = maxSize
        self.trust = trust
        self.macros = macros
    }

    /// The options of earlier releases.
    public static let `default` = KaTeXOptions()

    /// A stable SHA-256 digest of the options, as lowercase hexadecimal.
    ///
    /// Equal options have equal digests across launches, devices and releases,
    /// so the digest can be part of a persistent cache key. Macro order doesn't matter.
    public var digest: String {
        var canonical = "strict=\(strict.rawValue)\nmaxExpand=\(maxExpand)\nmaxSize=\(maxSize)\ntrust=\(trust)\n"
        for name in macros.keys.sorted() {
            // Length-prefixed, so no name or body can imitate a field boundary.
            let body = macros[name]!
            canonical += "macro=\(name.utf8.count):\(name)\(body.utf8.count):\(body)\n"
        }
        return sha256Hex(Data(canonical.utf8))
    }

    /// Throws if KaTeX can't use the values.
    func validate() throws {
        guard maxExpand >= 0 else { throw KaTeXError.invalidOptions("maxExpand must not be negative") }
        guard maxSize.isFinite, maxSize >= 0 else { throw KaTeXError.invalidOptions("maxSize must be finite and not negative") }
    }

    /// The JSON-safe value passed to `render.js`, which maps it to KaTeX settings.
    var javaScriptValue: [String: Any] {
        ["strict": strict.rawValue, "maxExpand": maxExpand, "maxSize": maxSize, "trust": trust, "macros": macros]
    }
}

/// Lowercase hexadecimal SHA-256.
func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
