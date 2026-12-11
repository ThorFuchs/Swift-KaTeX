// SPDX-License-Identifier: Apache-2.0
import Foundation
import JavaScriptCore

/// Renders TeX to HTML or MathML strings in JavaScriptCore, from any thread.
///
/// The engine runs the same bundled KaTeX and the same option mapping as the
/// artwork renderer, without WebKit and without layout. One long-lived
/// JavaScript context is created on first use; a lock serializes calls, so the
/// engine can be shared freely across tasks and threads. Calls are synchronous
/// and typically take well under a millisecond per formula after the first.
///
/// For HTML pages, combine ``renderHTML(_:displayMode:options:)`` with
/// ``stylesheet(embeddingFonts:)``. For MathML, use
/// ``mathML(_:displayMode:options:)``.
///
/// JavaScriptCore has no execution deadline here; ``KaTeXOptions/maxExpand``
/// and ``KaTeXRenderer/maximumSourceLength`` bound the work per formula.
public final class KaTeXEngine: @unchecked Sendable {
    /// The engine used by ``KaTeXRenderer/shared`` and by default renderers.
    public static let shared = KaTeXEngine()

    private let lock = NSLock()
    /// Guarded by `lock`.
    private var context: JSContext?

    /// Creates an engine with its own JavaScript context, created on first use.
    public init() {}

    /// Renders TeX as an HTML fragment with KaTeX's `renderToString`.
    ///
    /// The fragment is KaTeX's `htmlAndMathml` output: visible HTML that needs
    /// the KaTeX stylesheet and fonts, plus hidden MathML for assistive
    /// technology. It has no color of its own and inherits the surrounding text color.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: Whether to use display layout instead of inline layout.
    ///   - options: The KaTeX options.
    /// - Returns: An HTML fragment whose outer element is a `span`.
    /// - Throws: ``KaTeXError``.
    public func renderHTML(_ tex: String, displayMode: Bool = true, options: KaTeXOptions = .default) throws -> String {
        try toString(tex, displayMode: displayMode, output: "htmlAndMathml", options: options)
    }

    /// Renders TeX as one MathML `math` element.
    ///
    /// The result matches ``KaTeXRenderer/mathML(_:displayMode:options:)``:
    /// presentation MathML with the TeX source as an `application/x-tex`
    /// annotation, and `display="block"` in display mode.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: Whether to use display layout instead of inline layout.
    ///   - options: The KaTeX options.
    /// - Returns: A well-formed `math` element.
    /// - Throws: ``KaTeXError``.
    public func mathML(_ tex: String, displayMode: Bool = true, options: KaTeXOptions = .default) throws -> String {
        try toString(tex, displayMode: displayMode, output: "mathml", options: options)
    }

    private func toString(_ tex: String, displayMode: Bool, output: String, options: KaTeXOptions) throws -> String {
        guard tex.count <= KaTeXRenderer.maximumSourceLength else { throw KaTeXError.tooLong }
        try options.validate()
        lock.lock()
        defer { lock.unlock() }
        let context = try loadedContext()
        let function: JSValue? = context.objectForKeyedSubscript("katexToString")
        guard let function, !function.isUndefined else {
            self.context = nil
            throw KaTeXError.engine("katexToString is missing")
        }
        let result: JSValue? = function.call(withArguments: [tex, displayMode, output, options.javaScriptValue])
        if let exception = context.exception {
            context.exception = nil
            throw KaTeXError.engine(exception.toString() ?? "JavaScript exception")
        }
        guard let value = result?.toDictionary() else { throw KaTeXError.engine("no result") }
        if let message = value["error"] as? String {
            throw KaTeXError.parse(KaTeXDiagnostic(message: message, utf16Offset: (value["position"] as? NSNumber)?.intValue, in: tex))
        }
        guard let markup = value["markup"] as? String else {
            throw KaTeXError.engine((value["failure"] as? String) ?? "no markup in the result")
        }
        return markup
    }

    /// Call with `lock` held.
    private func loadedContext() throws -> JSContext {
        if let context { return context }
        let created: JSContext? = JSContext()
        guard let context = created else { throw KaTeXError.engine("unable to create a JavaScript context") }
        for url in [Self.resource("katex/katex.min.js"), Self.resource("render.js")] {
            guard let url, let script = try? String(contentsOf: url, encoding: .utf8) else {
                throw KaTeXError.engine("a bundled script is missing")
            }
            context.evaluateScript(script, withSourceURL: url)
            if let exception = context.exception {
                throw KaTeXError.engine("loading \(url.lastPathComponent): \(exception.toString() ?? "exception")")
            }
        }
        self.context = context
        return context
    }

    static func resource(_ path: String) -> URL? {
        let url = Bundle.module.resourceURL?.appending(path: path)
        return url.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }
}

/// A font face of the bundled KaTeX stylesheet.
public struct KaTeXFont: Hashable, Sendable {
    /// The CSS font family, such as `KaTeX_Main`.
    public let family: String
    /// The CSS font weight: 400 or 700.
    public let weight: Int
    /// Whether the face is italic.
    public let italic: Bool
    /// The WOFF2 file, such as `KaTeX_Main-Regular.woff2`.
    public let fileName: String
    /// The bundled WOFF2 file.
    public let url: URL

    /// The WOFF2 bytes.
    ///
    /// - Returns: The contents of ``url``.
    /// - Throws: An error if the file can't be read.
    public func data() throws -> Data { try Data(contentsOf: url) }
}

extension KaTeXEngine {
    /// The bundled `katex.min.css`. Its font URLs are relative: `fonts/<file>`.
    public static var stylesheetURL: URL { resource("katex/katex.min.css")! }

    /// The directory of the bundled WOFF2 fonts.
    public static var fontsDirectoryURL: URL { resource("katex/fonts")! }

    /// The font faces the stylesheet declares, in stylesheet order.
    ///
    /// Each face is under the SIL Open Font License 1.1 with a Reserved Font
    /// Name equal to its family; see the package's `NOTICE`.
    public static let fonts: [KaTeXFont] = {
        guard let css = try? String(contentsOf: stylesheetURL, encoding: .utf8) else { return [] }
        return fontFaces(in: css).compactMap(\.font)
    }()

    /// The KaTeX stylesheet for HTML from ``renderHTML(_:displayMode:options:)``.
    ///
    /// Every `@font-face` names only the bundled WOFF2 file. Without embedding,
    /// the URLs are relative (`fonts/KaTeX_Main-Regular.woff2`), so serve the
    /// files from ``fontsDirectoryURL`` beside the stylesheet. With embedding,
    /// each URL is a `data:font/woff2;base64,…` URI and the stylesheet stands
    /// alone, at about 400 KB.
    ///
    /// - Parameter embeddingFonts: Whether to inline the fonts as data URIs.
    /// - Returns: CSS text.
    /// - Throws: An error if a bundled file can't be read.
    public static func stylesheet(embeddingFonts: Bool = false) throws -> String {
        let css = try String(contentsOf: stylesheetURL, encoding: .utf8)
        var result = ""
        var cursor = css.startIndex
        for face in fontFaces(in: css) {
            result += css[cursor..<face.src.lowerBound]
            if let font = face.font {
                let url: String
                if embeddingFonts {
                    url = "data:font/woff2;base64," + (try font.data()).base64EncodedString()
                } else {
                    url = "fonts/" + font.fileName
                }
                result += "src:url(\(url)) format(\"woff2\")"
            } else {
                result += css[face.src]
            }
            cursor = face.src.upperBound
        }
        result += css[cursor...]
        return result
    }

    /// Each `@font-face` rule's `src` declaration and the face it declares.
    private static func fontFaces(in css: String) -> [(src: Range<String.Index>, font: KaTeXFont?)] {
        var faces: [(Range<String.Index>, KaTeXFont?)] = []
        var searchStart = css.startIndex
        while let rule = css.range(of: "@font-face{", range: searchStart..<css.endIndex),
              let close = css.range(of: "}", range: rule.upperBound..<css.endIndex) {
            let body = rule.upperBound..<close.lowerBound
            searchStart = close.upperBound
            guard let srcStart = css.range(of: "src:", range: body) else { continue }
            let srcEnd = css.range(of: ";", range: srcStart.upperBound..<body.upperBound)?.lowerBound ?? body.upperBound
            let src = srcStart.lowerBound..<srcEnd
            let declarations = Dictionary(css[body].split(separator: ";").compactMap { item -> (String, String)? in
                guard let colon = item.firstIndex(of: ":") else { return nil }
                return (String(item[..<colon]), String(item[item.index(after: colon)...]))
            }, uniquingKeysWith: { first, _ in first })
            var font: KaTeXFont?
            if let family = declarations["font-family"],
               let file = css[src].range(of: #"fonts/[A-Za-z0-9_\-]+\.woff2"#, options: .regularExpression),
               let directory = resource("katex/fonts") {
                let name = String(css[src][file].dropFirst("fonts/".count))
                font = KaTeXFont(family: family.trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")),
                                 weight: Int(declarations["font-weight"] ?? "400") ?? 400,
                                 italic: declarations["font-style"] == "italic",
                                 fileName: name, url: directory.appending(path: name))
            }
            faces.append((src, font))
        }
        return faces
    }
}
