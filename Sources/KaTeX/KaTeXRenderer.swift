// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation

/// Renders TeX into vector PDF artwork using an offscreen WebKit view, and into
/// MathML or HTML using JavaScriptCore.
///
/// Use ``shared`` for a renderer shared by the app, or create a renderer with
/// its own host, caches and ``ArtworkStore``. Each renderer serializes WebKit
/// work. A formula is drawn once per color and options at
/// ``referenceFontSize`` and scaled to every requested size, so changing the
/// size never renders again. Parse errors are cached too; transient engine
/// failures aren't. Keep one long-lived renderer, call ``prewarm()`` early, and
/// call ``reset()`` under memory pressure. Renderer operations are main-actor isolated, except
/// ``renderHTML(_:displayMode:options:)``. ``KaTeXEngine`` renders strings from any thread.
@MainActor public final class KaTeXRenderer {
    /// The renderer used by math views without an injected renderer.
    public static let shared = KaTeXRenderer()
    /// Exact upstream version bundled in this package.
    public nonisolated static let katexVersion = KaTeXConstants.katexVersion
    /// An opaque identifier of the rendering engine, stored in ``Artwork/engineVersion``.
    ///
    /// It changes whenever the bundled KaTeX or this package's rendering
    /// changes in a way that can alter output. Discard persisted artwork whose
    /// engine version differs from this value.
    public nonisolated static let engineVersion = "katex-\(katexVersion)+swift-katex.\(ArtworkKey.currentRevision)"
    /// The maximum accepted source length, measured in Swift characters.
    public nonisolated static let maximumSourceLength = KaTeXConstants.maximumSourceLength
    /// The point size at which formulas are drawn before scaling.
    public nonisolated static let referenceFontSize = CGFloat(KaTeXConstants.referenceFontSize)
    /// The most formulas laid out in one WebKit round trip.
    nonisolated static let batchLimit = 32

    /// The engine used for MathML and HTML.
    public nonisolated let engine: KaTeXEngine
    /// Where reference artwork is looked up before drawing and saved after.
    ///
    /// Replace it before rendering starts to share one memory and disk store
    /// across the app. Requests already answered from the renderer's own
    /// request cache don't consult the store.
    public var store: any ArtworkStore

    private let host: WebRenderHost
    private let cache = ResultCache<RequestKey, Artwork>()
    private let parseFailures = ResultCache<ArtworkKey, Artwork>()
    private let mathMLCache = ResultCache<StringKey, String>()

    /// Creates a renderer with its own WebKit host and caches.
    ///
    /// Independent renderers don't share a rendering queue. They share
    /// reference artwork only if they share a store.
    ///
    /// - Parameters:
    ///   - store: Storage for reference artwork; a new in-memory store by default.
    ///   - engine: The JavaScriptCore engine for MathML and HTML.
    public init(store: any ArtworkStore = MemoryArtworkStore(), engine: KaTeXEngine = .shared) {
        self.store = store
        self.engine = engine
        let page = Bundle.module.url(forResource: "render", withExtension: "html")!
        host = WebRenderHost(page: page, readAccess: page.deletingLastPathComponent())
    }

    // MARK: Artwork

    /// One formula to render with ``render(batch:)``.
    public struct Request: Hashable, Sendable {
        /// TeX source without delimiters.
        public var tex: String
        /// Whether to use display layout instead of inline layout.
        public var displayMode: Bool
        /// The point size of the surrounding text.
        public var fontSize: CGFloat
        /// A CSS color in a form ``ArtworkKey/RGBA/init(css:)`` accepts.
        public var color: String
        /// The KaTeX options.
        public var options: KaTeXOptions

        /// Creates a request.
        ///
        /// - Parameters:
        ///   - tex: TeX source without delimiters.
        ///   - displayMode: Whether to use display layout instead of inline layout.
        ///   - fontSize: The point size of the surrounding text.
        ///   - color: A CSS color, normally the resolved primary text color.
        ///   - options: The KaTeX options.
        public init(_ tex: String, displayMode: Bool = true, fontSize: CGFloat = 17, color: String = "#000000",
                    options: KaTeXOptions = .default) {
            self.tex = tex
            self.displayMode = displayMode
            self.fontSize = fontSize
            self.color = color
            self.options = options
        }
    }

    /// Returns the persistent key for a formula's reference artwork.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: Whether the source uses display layout.
    ///   - color: A CSS color in a form ``ArtworkKey/RGBA/init(css:)`` accepts.
    ///   - options: The KaTeX options.
    /// - Returns: The key the renderer uses with its ``store``.
    /// - Throws: ``KaTeXError/invalidOptions(_:)`` if the color isn't accepted.
    public nonisolated static func artworkKey(_ tex: String, displayMode: Bool = true, color: String = "#000000",
                                              options: KaTeXOptions = .default) throws -> ArtworkKey {
        guard let rgba = ArtworkKey.RGBA(css: color) else {
            throw KaTeXError.invalidOptions("unsupported color \"\(color)\"; use #rrggbb, #rrggbbaa or rgb()")
        }
        return ArtworkKey(tex: tex, displayMode: displayMode, options: options, color: rgba)
    }

    /// Returns a cached result without starting a render.
    ///
    /// Only the renderer's in-memory request cache is consulted, not the ``store``.
    ///
    /// - Parameters:
    ///   - tex: The exact TeX source to look up, without delimiters.
    ///   - displayMode: Whether the source uses display layout.
    ///   - fontSize: The point size used for rendering.
    ///   - color: The CSS color used for rendering.
    ///   - options: The KaTeX options used for rendering.
    /// - Returns: Cached artwork or a parse error, or `nil` if no entry exists.
    public func cached(_ tex: String, displayMode: Bool = true, fontSize: CGFloat = 17, color: String = "#000000",
                       options: KaTeXOptions = .default) -> Result<Artwork, any Error>? {
        guard let key = try? Self.artworkKey(tex, displayMode: displayMode, color: color, options: options) else { return nil }
        return cache.value(RequestKey(artwork: key, fontSize: fontSize))?.mapError { $0 as any Error }
    }

    /// Renders TeX or returns a matching cached result.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: block (`\[…\]`, `$$…$$`) or inline layout.
    ///   - fontSize: point size of the surrounding text.
    ///   - color: a CSS color, normally the resolved primary text color, in a
    ///     form ``ArtworkKey/RGBA/init(css:)`` accepts.
    ///   - options: The KaTeX options.
    /// - Returns: A single-page vector PDF and its layout measurements at `fontSize`.
    /// - Throws: ``KaTeXError`` or `CancellationError`. A WebKit operation
    ///   already in flight may take until its deadline to finish after cancellation.
    public func render(_ tex: String, displayMode: Bool = true, fontSize: CGFloat = 17, color: String = "#000000",
                       options: KaTeXOptions = .default) async throws -> Artwork {
        try Task.checkCancellation()
        let request = Request(tex, displayMode: displayMode, fontSize: fontSize, color: color, options: options)
        let results = try await resolve([try prepare(request)])
        return try results[0].get()
    }

    /// Renders several formulas with one WebKit round trip per group of formulas.
    ///
    /// Cached formulas are answered from the caches and the ``store``. The rest
    /// are laid out together on the page and measured in one JavaScript call;
    /// each then gets its own PDF, so no PDF contains another formula's content.
    /// Results are in request order; one formula's failure doesn't affect the others.
    ///
    /// - Parameter batch: The formulas to render.
    /// - Returns: One result per request.
    /// - Throws: `CancellationError` only.
    public func render(batch: [Request]) async throws -> [Result<Artwork, KaTeXError>] {
        try Task.checkCancellation()
        var results = [Result<Artwork, KaTeXError>?](repeating: nil, count: batch.count)
        var prepared: [(index: Int, job: Prepared)] = []
        for (index, request) in batch.enumerated() {
            do { prepared.append((index, try prepare(request))) } catch let error as KaTeXError { results[index] = .failure(error) }
        }
        let resolved = try await resolve(prepared.map(\.job))
        for (entry, result) in zip(prepared, resolved) { results[entry.index] = result }
        return results.map { $0! }
    }

    private struct Prepared {
        let request: Request
        let key: ArtworkKey
        let css: String
        var requestKey: RequestKey { RequestKey(artwork: key, fontSize: request.fontSize) }
    }

    private func prepare(_ request: Request) throws -> Prepared {
        guard request.tex.count <= Self.maximumSourceLength else { throw KaTeXError.tooLong }
        guard request.fontSize.isFinite, request.fontSize > 0 else { throw KaTeXError.invalidOptions("fontSize must be finite and positive") }
        try request.options.validate()
        let key = try Self.artworkKey(request.tex, displayMode: request.displayMode, color: request.color, options: request.options)
        return Prepared(request: request, key: key, css: key.color.css)
    }

    /// Answers each job from the request cache, the parse-failure cache, the store, or by drawing.
    private func resolve(_ jobs: [Prepared]) async throws -> [Result<Artwork, KaTeXError>] {
        var results = [Result<Artwork, KaTeXError>?](repeating: nil, count: jobs.count)
        var references: [ArtworkKey: Result<Artwork, KaTeXError>] = [:]
        var missing: [Prepared] = []
        for (index, job) in jobs.enumerated() {
            if let hit = cache.value(job.requestKey) { results[index] = hit; continue }
            if references[job.key] != nil || missing.contains(where: { $0.key == job.key }) { continue }
            if let failure = parseFailures.value(job.key) { references[job.key] = failure; continue }
            if let stored = await store.artwork(for: job.key) {
                references[job.key] = .success(stored)
            } else {
                missing.append(job)
            }
            try Task.checkCancellation()
        }
        var start = 0
        while start < missing.count {
            let group = Array(missing[start..<min(start + Self.batchLimit, missing.count)])
            start += group.count
            let drawn: [Result<Artwork, KaTeXError>]
            do {
                do {
                    drawn = try await draw(group)
                } catch WebRenderHost.Failure.timeout {
                    // A timeout discards the page. A cold or suspended WebContent process
                    // (seen on the iOS Simulator) recovers on a fresh page, so try once more.
                    try Task.checkCancellation()
                    drawn = try await draw(group)
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                let failure = KaTeXError.engine(String(describing: error)) // transient: not cached
                drawn = group.map { _ in .failure(failure) }
            }
            try Task.checkCancellation()
            for (job, result) in zip(group, drawn) {
                references[job.key] = result
                switch result {
                case .success(let artwork): await store.store(artwork, for: job.key)
                case .failure(.parse): parseFailures.store(job.key, result)
                case .failure: break
                }
            }
        }
        try Task.checkCancellation()
        for (index, job) in jobs.enumerated() where results[index] == nil {
            let reference = references[job.key] ?? .failure(.engine("no result"))
            let result = reference.map { $0.scaled(toFontSize: job.request.fontSize) }
            if case .failure(.engine) = result {} else { cache.store(job.requestKey, result) }
            results[index] = result
        }
        return results.map { $0! }
    }

    /// Lays out the group in one JavaScript call, then makes one PDF per formula.
    private func draw(_ group: [Prepared]) async throws -> [Result<Artwork, KaTeXError>] {
        let fontSize = Self.referenceFontSize
        let items: [[String: Any]] = group.map { job in
            ["tex": job.request.tex, "display": job.request.displayMode, "color": job.css,
             "options": job.request.options.javaScriptValue]
        }
        return try await host.exclusive { view in
            let r = try await host.call(view, "return await window.renderTeXBatch(items, fontPx);",
                                        arguments: ["items": items, "fontPx": Double(fontSize)], timeout: .seconds(30))
            guard let measured = r["results"] as? [[String: Any]], measured.count == group.count else {
                throw KaTeXError.engine("no measurable result")
            }
            let margin = fontSize * Artwork.marginEm
            var results: [Result<Artwork, KaTeXError>] = []
            for (job, item) in zip(group, measured) {
                if let message = item["error"] as? String {
                    let offset = (item["position"] as? NSNumber)?.intValue
                    results.append(.failure(.parse(KaTeXDiagnostic(message: message, utf16Offset: offset, in: job.request.tex))))
                    continue
                }
                guard let x = item["x"] as? Double, let y = item["y"] as? Double,
                      let w = item["width"] as? Double, let h = item["height"] as? Double,
                      w > 0, h > 0, x.isFinite, y.isFinite, w.isFinite, h.isFinite else {
                    results.append(.failure(.engine("no measurable result")))
                    continue
                }
                // Unrounded metrics; the margin keeps overhanging glyphs inside the page.
                let rect = CGRect(x: x - margin, y: y - margin, width: w + 2 * margin, height: h + 2 * margin)
                let inkBaseline = job.request.displayMode ? h : ((item["baseline"] as? Double) ?? h)
                let baseline = job.request.displayMode ? rect.height : inkBaseline + margin
                let pdf = try await host.pdf(view, rect: rect)
                results.append(.success(Artwork(pdf: pdf, size: rect.size, baseline: baseline, fontSize: fontSize)))
            }
            return results
        }
    }

    // MARK: Lifecycle

    /// Starts WebKit, loads the page and KaTeX's fonts, and creates the
    /// JavaScriptCore context, ahead of the first formula.
    ///
    /// Call this once, early, on a renderer you keep. It waits for any render
    /// in progress. Failures are ignored; a later render reports them. Calling
    /// it again on a ready renderer is cheap.
    public func prewarm() async {
        let engine = engine
        let strings = Task.detached(priority: .utility) { _ = try? engine.mathML("x") }
        _ = try? await host.exclusive { view in
            try await self.host.call(view, "return await globalThis.prewarmKaTeX();", arguments: [:], timeout: .seconds(30))
        }
        await strings.value
    }

    /// Empties the in-memory caches and releases the WebKit view to reduce memory use.
    ///
    /// Call it when the system reports memory pressure. A render in progress
    /// completes first; the view is released once the renderer is idle. The
    /// ``store`` isn't emptied. The next render starts WebKit again, so call
    /// ``prewarm()`` afterward if a formula is expected soon.
    public func reset() {
        cache.removeAll()
        parseFailures.removeAll()
        mathMLCache.removeAll()
        host.unload()
    }

    // MARK: Strings

    /// Renders TeX as MathML, or returns a matching cached result.
    ///
    /// KaTeX writes presentation MathML with the TeX source as an
    /// `application/x-tex` annotation, in one `math` element in the MathML
    /// namespace. Display mode adds `display="block"`. The markup is
    /// well-formed XML, so it can be placed in XHTML or EPUB content as it is.
    /// It needs no fonts or layout and has no color: the reader's MathML
    /// renderer draws it in the surrounding text style.
    ///
    /// The work runs in ``engine`` off the main actor, without WebKit. Use
    /// ``KaTeXEngine/mathML(_:displayMode:options:)`` to render from any thread.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: block (`\[…\]`, `$$…$$`) or inline layout.
    ///   - options: The KaTeX options.
    /// - Returns: A `math` element.
    /// - Throws: ``KaTeXError`` or `CancellationError`.
    public func mathML(_ tex: String, displayMode: Bool = true, options: KaTeXOptions = .default) async throws -> String {
        try Task.checkCancellation()
        guard tex.count <= Self.maximumSourceLength else { throw KaTeXError.tooLong }
        let key = StringKey(tex: tex, displayMode: displayMode, options: options)
        if let hit = mathMLCache.value(key) { return try hit.get() }
        let engine = engine
        let result: Result<String, KaTeXError> = await Task.detached(priority: Task.currentPriority) {
            Result { try engine.mathML(tex, displayMode: displayMode, options: options) }
                .mapError { $0 as? KaTeXError ?? .engine(String(describing: $0)) }
        }.value
        try Task.checkCancellation()
        if case .failure(.engine) = result {} else { mathMLCache.store(key, result) }
        return try result.get()
    }

    /// Renders TeX as an HTML fragment, from any thread.
    ///
    /// The same as ``KaTeXEngine/renderHTML(_:displayMode:options:)`` on ``engine``.
    ///
    /// - Parameters:
    ///   - tex: TeX source without delimiters.
    ///   - displayMode: Whether to use display layout instead of inline layout.
    ///   - options: The KaTeX options.
    /// - Returns: An HTML fragment that needs ``KaTeXEngine/stylesheet(embeddingFonts:)``.
    /// - Throws: ``KaTeXError``.
    public nonisolated func renderHTML(_ tex: String, displayMode: Bool = true, options: KaTeXOptions = .default) throws -> String {
        try engine.renderHTML(tex, displayMode: displayMode, options: options)
    }
}

/// One request: reference artwork plus the requested point size.
struct RequestKey: Hashable {
    let artwork: ArtworkKey
    let fontSize: CGFloat
}

/// One string request.
struct StringKey: Hashable {
    let tex: String
    let displayMode: Bool
    let options: KaTeXOptions
}

/// What a view's render task depends on. The color is the CSS text the view passes.
struct RenderRequestID: Hashable {
    let tex: String
    let displayMode: Bool
    let fontSize: CGFloat
    let color: String
    let options: KaTeXOptions
    let renderer: ObjectIdentifier
}

/// A small bounded cache of results.
@MainActor final class ResultCache<Key: Hashable, Value> {
    private final class CacheKey: NSObject {
        let value: Key
        init(_ value: Key) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? CacheKey)?.value == value }
    }
    private final class Box {
        let value: Result<Value, KaTeXError>
        init(_ value: Result<Value, KaTeXError>) { self.value = value }
    }
    private let cache: NSCache<CacheKey, Box> = { let c = NSCache<CacheKey, Box>(); c.countLimit = 4_000; return c }()

    func value(_ key: Key) -> Result<Value, KaTeXError>? { cache.object(forKey: CacheKey(key))?.value }
    func store(_ key: Key, _ value: Result<Value, KaTeXError>) { cache.setObject(Box(value), forKey: CacheKey(key)) }
    func removeAll() { cache.removeAllObjects() }
}
