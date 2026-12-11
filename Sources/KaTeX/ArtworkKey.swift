// SPDX-License-Identifier: Apache-2.0
import Foundation

/// A content-addressed key for reference artwork, stable across launches and devices.
///
/// The key identifies what the artwork depends on: the TeX, its layout mode,
/// the options, the KaTeX version, the color and the reference size. It doesn't
/// include a point size: the renderer draws each formula once at
/// ``KaTeXRenderer/referenceFontSize`` and scales that artwork to every size
/// requested. Use ``digest`` as a file name in a disk cache.
public struct ArtworkKey: Hashable, Codable, Sendable {
    /// An sRGB color with 8-bit components.
    public struct RGBA: Hashable, Codable, Sendable {
        /// The red component.
        public var red: UInt8
        /// The green component.
        public var green: UInt8
        /// The blue component.
        public var blue: UInt8
        /// The alpha component; 255 is opaque.
        public var alpha: UInt8

        /// Creates a color from 8-bit sRGB components.
        ///
        /// - Parameters:
        ///   - red: The red component.
        ///   - green: The green component.
        ///   - blue: The blue component.
        ///   - alpha: The alpha component; 255 is opaque.
        public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }

        /// Parses a CSS color in a form the renderer accepts.
        ///
        /// Accepted forms are `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`,
        /// `rgb(r, g, b)` and `rgba(r, g, b, a)` with numbers or percentages,
        /// and the keywords `black`, `white` and `transparent`. Other CSS
        /// colors, such as most named colors, return `nil`.
        ///
        /// - Parameter css: The CSS color text.
        public init?(css: String) {
            let text = css.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch text {
            case "black": self.init(red: 0, green: 0, blue: 0)
            case "white": self.init(red: 255, green: 255, blue: 255)
            case "transparent": self.init(red: 0, green: 0, blue: 0, alpha: 0)
            default:
                if text.hasPrefix("#") {
                    guard let value = Self.hex(text.dropFirst()) else { return nil }
                    self = value
                } else if let value = Self.functional(text) {
                    self = value
                } else {
                    return nil
                }
            }
        }

        /// The color as CSS `rgba()` text, as the renderer passes it to KaTeX.
        public var css: String {
            let a = Double(alpha) / 255
            return "rgba(\(red), \(green), \(blue), \(String(format: "%.4f", a)))"
        }

        private static func hex(_ digits: Substring) -> RGBA? {
            guard digits.allSatisfy(\.isHexDigit) else { return nil }
            let chars = Array(digits)
            func byte(_ s: String) -> UInt8? { UInt8(s, radix: 16) }
            switch chars.count {
            case 3, 4:
                let v = chars.map { byte(String([$0, $0])) }
                guard v.allSatisfy({ $0 != nil }) else { return nil }
                return RGBA(red: v[0]!, green: v[1]!, blue: v[2]!, alpha: chars.count == 4 ? v[3]! : 255)
            case 6, 8:
                var v: [UInt8] = []
                for i in stride(from: 0, to: chars.count, by: 2) {
                    guard let b = byte(String(chars[i...i + 1])) else { return nil }
                    v.append(b)
                }
                return RGBA(red: v[0], green: v[1], blue: v[2], alpha: chars.count == 8 ? v[3] : 255)
            default:
                return nil
            }
        }

        private static func functional(_ text: String) -> RGBA? {
            let name: String
            if text.hasPrefix("rgba(") { name = "rgba(" } else if text.hasPrefix("rgb(") { name = "rgb(" } else { return nil }
            guard text.hasSuffix(")") else { return nil }
            let inner = text.dropFirst(name.count).dropLast()
            // Comma-separated, or the modern space-separated form with an optional "/ alpha".
            let separators = CharacterSet(charactersIn: ", /")
            let parts = inner.components(separatedBy: separators).filter { !$0.isEmpty }
            guard parts.count == 3 || parts.count == 4 else { return nil }
            func channel(_ s: String) -> UInt8? {
                if s.hasSuffix("%") {
                    guard let p = Double(s.dropLast()), p.isFinite else { return nil }
                    return UInt8((min(max(p, 0), 100) / 100 * 255).rounded())
                }
                guard let v = Double(s), v.isFinite else { return nil }
                return UInt8(min(max(v, 0), 255).rounded())
            }
            func alpha(_ s: String) -> UInt8? {
                if s.hasSuffix("%") { return channel(s) }
                guard let v = Double(s), v.isFinite else { return nil }
                return UInt8((min(max(v, 0), 1) * 255).rounded())
            }
            guard let r = channel(parts[0]), let g = channel(parts[1]), let b = channel(parts[2]) else { return nil }
            let a: UInt8
            if parts.count == 4 {
                guard let value = alpha(parts[3]) else { return nil }
                a = value
            } else {
                a = 255
            }
            return RGBA(red: r, green: g, blue: b, alpha: a)
        }
    }

    /// The renderer's layout revision. It changes when artwork for the same
    /// inputs changes, such as padding or measurement, so stale disk entries miss.
    public static let currentRevision = 2

    /// The SHA-256 of the TeX source's UTF-8 bytes, as lowercase hexadecimal.
    public let texSHA256: String
    /// Whether the source uses display layout.
    public let displayMode: Bool
    /// ``KaTeXOptions/digest`` of the options used.
    public let optionsDigest: String
    /// The bundled KaTeX version, ``KaTeXRenderer/katexVersion``.
    public let katexVersion: String
    /// The ink color.
    public let color: RGBA
    /// The point size the artwork was drawn at, ``KaTeXRenderer/referenceFontSize``.
    public let referenceSize: Double
    /// The renderer's layout revision, ``currentRevision``.
    public let revision: Int

    /// Creates the key for a formula rendered by this version of the package.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: Whether the source uses display layout.
    ///   - options: The KaTeX options.
    ///   - color: The ink color.
    public init(tex: String, displayMode: Bool, options: KaTeXOptions = .default, color: RGBA) {
        texSHA256 = sha256Hex(Data(tex.utf8))
        self.displayMode = displayMode
        optionsDigest = options.digest
        katexVersion = KaTeXRenderer.katexVersion
        self.color = color
        referenceSize = Double(KaTeXRenderer.referenceFontSize)
        revision = Self.currentRevision
    }

    /// The engine version that produced the artwork, as in ``Artwork/engineVersion``.
    public var engineVersion: String { "katex-\(katexVersion)+swift-katex.\(revision)" }

    /// A SHA-256 of every field, as lowercase hexadecimal: a file name for a disk cache.
    public var digest: String {
        let canonical = [texSHA256, displayMode ? "display" : "inline", optionsDigest, katexVersion,
                         "\(color.red),\(color.green),\(color.blue),\(color.alpha)", "\(referenceSize)", "\(revision)"]
            .joined(separator: "\n")
        return sha256Hex(Data(canonical.utf8))
    }
}

/// Storage for reference artwork, shared by renderers and by the app.
///
/// A renderer asks its store before it draws a formula and saves each new
/// artwork it draws. The artwork stored is at ``KaTeXRenderer/referenceFontSize``;
/// the renderer scales it to the requested size. Parse errors aren't stored.
///
/// Implementations may evict entries at any time and must be safe to call
/// from any task. A disk store can encode ``Artwork`` with `Codable` and use
/// ``ArtworkKey/digest`` as a file name.
public protocol ArtworkStore: Sendable {
    /// Returns stored artwork, or `nil` if there is none.
    ///
    /// - Parameter key: The artwork's key.
    func artwork(for key: ArtworkKey) async -> Artwork?

    /// Saves artwork, replacing any entry for the key.
    ///
    /// - Parameters:
    ///   - artwork: Reference artwork from the renderer.
    ///   - key: The artwork's key.
    func store(_ artwork: Artwork, for key: ArtworkKey) async
}

/// A bounded in-memory ``ArtworkStore``, the default for new renderers.
public final class MemoryArtworkStore: ArtworkStore, @unchecked Sendable {
    private final class CacheKey: NSObject {
        let value: ArtworkKey
        init(_ value: ArtworkKey) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? CacheKey)?.value == value }
    }
    /// NSCache is thread-safe.
    private let cache = NSCache<CacheKey, Artwork>()

    /// Creates an empty store.
    ///
    /// - Parameter countLimit: The number of entries kept before eviction starts.
    public init(countLimit: Int = 4_000) {
        cache.countLimit = countLimit
    }

    /// Returns stored artwork, or `nil` if there is none.
    ///
    /// - Parameter key: The artwork's key.
    public func artwork(for key: ArtworkKey) async -> Artwork? {
        cache.object(forKey: CacheKey(key))
    }

    /// Saves artwork, replacing any entry for the key.
    ///
    /// - Parameters:
    ///   - artwork: Reference artwork from the renderer.
    ///   - key: The artwork's key.
    public func store(_ artwork: Artwork, for key: ArtworkKey) async {
        cache.setObject(artwork, forKey: CacheKey(key))
    }
}
