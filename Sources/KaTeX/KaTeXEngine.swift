// SPDX-License-Identifier: Apache-2.0
import Foundation
#if canImport(JavaScriptCore)
import JavaScriptCore
#else
import CJavaScriptCore
#endif

/// Values shared by the engine, the renderer and ``ArtworkKey`` on every platform.
enum KaTeXConstants {
    /// The bundled upstream version. `Scripts/update-upstream.sh` reminds you to change it.
    static let katexVersion = "0.19.1"
    /// The maximum accepted source length, measured in Swift characters.
    static let maximumSourceLength = 20_000
    /// The point size at which artwork is drawn before scaling.
    static let referenceFontSize: Double = 64
}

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
/// The engine is available on Apple platforms and on Linux, where it uses the
/// system's JavaScriptCore library (`libjavascriptcoregtk-4.1`). Both run the
/// same bundled scripts, so they produce the same strings.
///
/// JavaScriptCore has no execution deadline here; ``KaTeXOptions/maxExpand``
/// and ``maximumSourceLength`` bound the work per formula.
public final class KaTeXEngine: @unchecked Sendable {
    /// The shared engine, used by the renderer's default configuration.
    public static let shared = KaTeXEngine()
    /// Exact upstream KaTeX version bundled in this package.
    public static let katexVersion = KaTeXConstants.katexVersion
    /// The maximum accepted source length, measured in Swift characters.
    public static let maximumSourceLength = KaTeXConstants.maximumSourceLength

    private let lock = NSLock()
    /// Guarded by `lock`.
    private var context: JSGlobalContextRef?

    /// Creates an engine with its own JavaScript context, created on first use.
    public init() {}

    deinit {
        if let context { JSGlobalContextRelease(context) }
    }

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
    /// The result is presentation MathML with the TeX source as an
    /// `application/x-tex` annotation, and `display="block"` in display mode.
    /// On Apple platforms, the renderer's `mathML(_:displayMode:options:)`
    /// returns the same markup with caching.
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

    /// The object `render.js`'s `katexToString` returns.
    private struct Reply: Decodable {
        var markup: String?
        var error: String?
        var position: Int?
        var failure: String?
    }

    private func toString(_ tex: String, displayMode: Bool, output: String, options: KaTeXOptions) throws -> String {
        guard tex.count <= KaTeXConstants.maximumSourceLength else { throw KaTeXError.tooLong }
        try options.validate()
        let optionsJSON = String(decoding: try JSONEncoder().encode(options), as: UTF8.self)
        let json: String = try lock.withLock {
            let context = try loadedContext()
            let global: JSObjectRef? = JSContextGetGlobalObject(context)
            let function: JSValueRef? = Self.withJSString("katexToString") { JSObjectGetProperty(context, global, $0, nil) }
            guard let function, JSValueIsObject(context, function), let callee: JSObjectRef = JSValueToObject(context, function, nil) else {
                throw KaTeXError.engine("katexToString is missing")
            }
            let arguments: [JSValueRef?] = [
                Self.withJSString(tex) { JSValueMakeString(context, $0) },
                JSValueMakeBoolean(context, displayMode),
                Self.withJSString(output) { JSValueMakeString(context, $0) },
                Self.withJSString(optionsJSON) { JSValueMakeFromJSONString(context, $0) },
            ]
            var exception: JSValueRef?
            let result: JSValueRef? = arguments.withUnsafeBufferPointer {
                JSObjectCallAsFunction(context, callee, nil, $0.count, $0.baseAddress, &exception)
            }
            if let exception { throw KaTeXError.engine(Self.string(context, exception) ?? "JavaScript exception") }
            guard let result, let json: JSStringRef = JSValueCreateJSONString(context, result, 0, nil) else {
                throw KaTeXError.engine("no result")
            }
            defer { JSStringRelease(json) }
            return Self.string(json)
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(json.utf8)) else {
            throw KaTeXError.engine("unreadable result")
        }
        if let message = reply.error {
            throw KaTeXError.parse(KaTeXDiagnostic(message: message, utf16Offset: reply.position, in: tex))
        }
        guard let markup = reply.markup else { throw KaTeXError.engine(reply.failure ?? "no markup in the result") }
        return markup
    }

    /// Call with `lock` held.
    private func loadedContext() throws -> JSGlobalContextRef {
        if let context { return context }
        guard let context: JSGlobalContextRef = JSGlobalContextCreate(nil) else {
            throw KaTeXError.engine("unable to create a JavaScript context")
        }
        for url in [Self.resource("katex/katex.min.js"), Self.resource("render.js")] {
            guard let url, let script = try? String(contentsOf: url, encoding: .utf8) else {
                JSGlobalContextRelease(context)
                throw KaTeXError.engine("a bundled script is missing")
            }
            var exception: JSValueRef?
            Self.withJSString(script) { source in
                Self.withJSString(url.lastPathComponent) { name in
                    _ = JSEvaluateScript(context, source, nil, name, 1, &exception)
                }
            }
            if let exception {
                let message = Self.string(context, exception) ?? "exception"
                JSGlobalContextRelease(context)
                throw KaTeXError.engine("loading \(url.lastPathComponent): \(message)")
            }
        }
        self.context = context
        return context
    }

    /// Calls `body` with a JavaScript string holding `text`'s UTF-16 code units, then releases it.
    private static func withJSString<T>(_ text: String, _ body: (JSStringRef?) -> T) -> T {
        let units = Array(text.utf16)
        let string: JSStringRef? = units.withUnsafeBufferPointer { JSStringCreateWithCharacters($0.baseAddress, $0.count) }
        defer { if let string { JSStringRelease(string) } }
        return body(string)
    }

    /// A Swift copy of a JavaScript string.
    private static func string(_ string: JSStringRef) -> String {
        let count = JSStringGetLength(string)
        guard count > 0, let characters = JSStringGetCharactersPtr(string) else { return "" }
        return String(utf16CodeUnits: characters, count: count)
    }

    /// A value converted to a string the way JavaScript's `String(value)` does.
    private static func string(_ context: JSContextRef, _ value: JSValueRef) -> String? {
        guard let copy: JSStringRef = JSValueToStringCopy(context, value, nil) else { return nil }
        defer { JSStringRelease(copy) }
        return string(copy)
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
