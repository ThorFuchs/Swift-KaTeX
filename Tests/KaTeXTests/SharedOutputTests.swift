#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
@testable import KaTeX
import Testing

/// The key the renderer builds, made without the Apple-only renderer.
func portableKey(_ tex: String, displayMode: Bool = true, color: String = "#000000",
                 options: KaTeXOptions = .default) throws -> ArtworkKey {
    let rgba = try #require(ArtworkKey.RGBA(css: color))
    return ArtworkKey(tex: tex, displayMode: displayMode, options: options, color: rgba)
}

/// Options, keys and string output that need no WebKit.
@Suite struct OptionsAndKeys {
    @Test func defaultOptionsMatchEarlierReleases() {
        let options = KaTeXOptions.default
        #expect(options.strict == .ignore && options.maxExpand == 1000 && options.maxSize == 50)
        #expect(!options.trust && options.macros.isEmpty)
        // Pinned: persistent caches depend on this digest staying the same.
        #expect(options.digest == "0e1bffab96291ed0e47fc5e22822178618fbb0cc54fa7ab6c5c4ddccab3bce1e")
    }

    @Test func digestIgnoresMacroOrderButNotContent() {
        var a = KaTeXOptions(macros: ["\\RR": "\\mathbb{R}", "\\NN": "\\mathbb{N}"])
        let b = KaTeXOptions(macros: ["\\NN": "\\mathbb{N}", "\\RR": "\\mathbb{R}"])
        #expect(a.digest == b.digest)
        a.macros["\\RR"] = "\\mathbf{R}"
        #expect(a.digest != b.digest)
        #expect(KaTeXOptions(trust: true).digest != KaTeXOptions.default.digest)
        #expect(KaTeXOptions(strict: .error).digest != KaTeXOptions.default.digest)
    }

    @Test func colorsParseToOneKey() throws {
        let black = ArtworkKey.RGBA(red: 0, green: 0, blue: 0)
        for css in ["#000", "#000000", "#000f", "#000000ff", "rgb(0, 0, 0)", "rgba(0,0,0,1)", "rgb(0 0 0 / 100%)", "black", " Black "] {
            #expect(ArtworkKey.RGBA(css: css) == black, "\(css)")
        }
        #expect(ArtworkKey.RGBA(css: "#1d1d1f80") == ArtworkKey.RGBA(red: 0x1d, green: 0x1d, blue: 0x1f, alpha: 0x80))
        #expect(ArtworkKey.RGBA(css: "rgb(100%, 50%, 0%)") == ArtworkKey.RGBA(red: 255, green: 128, blue: 0))
        for css in ["", "#12", "#12345", "#gggggg", "rgb(1,2)", "hsl(0, 0%, 0%)", "rebeccapurple", "rgb(1,2,3"] {
            #expect(ArtworkKey.RGBA(css: css) == nil, "\(css)")
        }
        let a = try portableKey("x", color: "#000")
        let b = try portableKey("x", color: "rgb(0,0,0)")
        #expect(a == b && a.digest == b.digest)
        #if canImport(WebKit)
        #expect(try KaTeXRenderer.artworkKey("x", color: "#000") == a)
        #expect(throws: KaTeXError.self) { try KaTeXRenderer.artworkKey("x", color: "rebeccapurple") }
        #endif
    }

    @Test func keyCoversEveryInput() throws {
        let base = try portableKey("x^2")
        #expect(base.texSHA256.count == 64 && base.digest.count == 64)
        #expect(base.katexVersion == KaTeXEngine.katexVersion)
        #expect(base.referenceSize == KaTeXConstants.referenceFontSize)
        // Pinned: persistent caches depend on these staying the same on every platform.
        #expect(base.texSHA256 == "5b029881cc5d477a4a820b1c0e64e624919e22ac8d02cfec5da7281c503d08f6")
        let variants = [
            try portableKey("x^3"),
            try portableKey("x^2", displayMode: false),
            try portableKey("x^2", color: "#ff0000"),
            try portableKey("x^2", options: KaTeXOptions(maxExpand: 10)),
        ]
        for key in variants {
            #expect(key != base && key.digest != base.digest)
        }
        let decoded = try JSONDecoder().decode(ArtworkKey.self, from: JSONEncoder().encode(base))
        #expect(decoded == base)
    }

    #if canImport(WebKit)
    @Test func artworkIsCodableAndScales() throws {
        let page = try #require(onePagePDF(width: 128, height: 64))
        let art = Artwork(pdf: page, size: CGSize(width: 128, height: 64), baseline: 48)
        #expect(art.fontSize == KaTeXRenderer.referenceFontSize)
        #expect(art.widthEm == 2 && art.heightEm == 1 && art.baselineEm == 0.75 && art.depthEm == 0.25)
        let small = art.scaled(toFontSize: 16)
        #expect(small.pdf == art.pdf && small.page === art.page)
        #expect(small.size == CGSize(width: 32, height: 16) && small.baseline == 12)
        #expect(small.widthEm == art.widthEm && small.baselineEm == art.baselineEm)
        #expect(art.scaled(toFontSize: art.fontSize) === art)
        #expect(art.scaled(toFontSize: .nan) === art)

        let decoded = try JSONDecoder().decode(Artwork.self, from: JSONEncoder().encode(small))
        #expect(decoded.pdf == small.pdf && decoded.size == small.size)
        #expect(decoded.baseline == small.baseline && decoded.fontSize == small.fontSize)
        #expect(decoded.page != nil)
        #expect(art.engineVersion == KaTeXRenderer.engineVersion && small.engineVersion == art.engineVersion)
        #expect(decoded.engineVersion == KaTeXRenderer.engineVersion)

        // Artwork written before engineVersion existed decodes with an empty one.
        var legacy = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(art)) as? [String: Any])
        legacy["engineVersion"] = nil
        let old = try JSONDecoder().decode(Artwork.self, from: JSONSerialization.data(withJSONObject: legacy))
        #expect(old.engineVersion.isEmpty && old.size == art.size)

        let corrupt = #"{"pdf":"AAAA","width":1,"height":1,"baseline":1,"fontSize":1}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Artwork.self, from: Data(corrupt.utf8)) }
    }

    private func onePagePDF(width: CGFloat, height: CGFloat) -> Data? {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: width, height: height)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        context.beginPDFPage(nil)
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
    #endif
}

/// HTML and MathML from JavaScriptCore, called off the main thread.
@Suite struct EngineOutput {
    let engine = KaTeXEngine.shared

    @Test func htmlRendersOffTheMainThread() async throws {
        let html = try await Task.detached { try KaTeXEngine.shared.renderHTML(#"\frac{a}{b}"#) }.value
        #expect(html.hasPrefix(#"<span class="katex-display">"#))
        #expect(html.contains(#"<span class="katex-html""#) && html.contains("<math"))
        let inline = try engine.renderHTML("x^2", displayMode: false)
        #expect(inline.hasPrefix(#"<span class="katex">"#))
    }

    @Test func concurrentCallsAreSerialized() async throws {
        let results = try await withThrowingTaskGroup(of: String.self) { group in
            for i in 0..<16 { group.addTask { try KaTeXEngine.shared.mathML("x_{\(i)}", displayMode: false) } }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(results.count == 16 && results.allSatisfy { $0.hasPrefix("<math") })
    }

    @Test func optionsApplyToStrings() throws {
        let options = KaTeXOptions(macros: ["\\RR": "\\mathbb{R}"])
        #expect(try engine.mathML(#"x \in \RR"#, options: options).contains(#"mathvariant="double-struck""#))
        do {
            _ = try engine.mathML(#"\RR"#)
            Issue.record("macros must not persist without options")
        } catch KaTeXError.parse {}
        // \gdef inside one formula doesn't reach the next, nor the options' table.
        _ = try engine.mathML(#"\gdef\leak{1} \leak"#, options: options)
        #expect(throws: KaTeXError.self) { try engine.mathML(#"\leak"#, options: options) }
        #expect(options.macros.count == 1)

        #expect(try engine.mathML("é").hasPrefix("<math"))
        #expect(throws: KaTeXError.self) { try engine.mathML("é", options: KaTeXOptions(strict: .error)) }
        #expect(throws: KaTeXError.self) { try engine.mathML(#"\def\a{\a}\a"#, options: KaTeXOptions(maxExpand: 50)) }
        #expect(throws: KaTeXError.self) { try engine.mathML("x", options: KaTeXOptions(maxSize: .infinity)) }

        let untrusted = try engine.renderHTML(#"\href{https://example.com}{x}"#)
        #expect(!untrusted.contains("href="))
        #expect(try engine.renderHTML(#"\href{https://example.com}{x}"#, options: KaTeXOptions(trust: true)).contains("href="))
    }

    @Test func parseErrorsCarryAPosition() throws {
        do {
            _ = try engine.renderHTML(#"a + \notacommand"#)
            Issue.record("accepted an undefined command")
        } catch KaTeXError.parse(let diagnostic) {
            #expect(diagnostic.message.contains("Undefined control sequence"))
            #expect(diagnostic.utf16Offset == 4 && diagnostic.line == 1 && diagnostic.column == 5)
        }
        let source = "é + \\bad"
        do {
            _ = try engine.mathML(source)
        } catch KaTeXError.parse(let diagnostic) {
            let position = try #require(diagnostic.utf16Offset)
            let index = String.Index(utf16Offset: position, in: source)
            #expect(source[index...] == "\\bad")
        }
        // Lines and columns count UTF-16 code units; CRLF is one line end.
        let multiline = "a \\\\\r\n\u{1F600} + \\bad"
        do {
            _ = try engine.mathML(multiline)
            Issue.record("accepted an undefined command")
        } catch KaTeXError.parse(let diagnostic) {
            #expect(diagnostic.line == 2 && diagnostic.column == 6, "\(diagnostic)")
            let offset = try #require(diagnostic.utf16Offset)
            #expect(multiline[String.Index(utf16Offset: offset, in: multiline)...] == "\\bad")
        }
        #expect(throws: KaTeXError.tooLong) {
            try engine.renderHTML(String(repeating: "x", count: KaTeXEngine.maximumSourceLength + 1))
        }
    }

    @Test func stylesheetNamesOnlyBundledFonts() throws {
        #expect(KaTeXEngine.fonts.count == 20)
        for font in KaTeXEngine.fonts {
            #expect(font.family.hasPrefix("KaTeX_") && [400, 700].contains(font.weight))
            #expect(try font.data().starts(with: Array("wOF2".utf8)), "\(font.fileName)")
        }
        #expect(KaTeXEngine.fonts.contains { $0.family == "KaTeX_Main" && $0.weight == 700 && $0.italic })

        let linked = try KaTeXEngine.stylesheet()
        #expect(!linked.contains(".woff)") && !linked.contains(".ttf)"))
        #expect(linked.components(separatedBy: #"format("woff2")"#).count - 1 == 20)
        #expect(linked.contains(".katex{"))
        for font in KaTeXEngine.fonts {
            #expect(FileManager.default.fileExists(atPath: KaTeXEngine.fontsDirectoryURL.appending(path: font.fileName).path))
        }

        let embedded = try KaTeXEngine.stylesheet(embeddingFonts: true)
        #expect(embedded.components(separatedBy: "url(data:font/woff2;base64,").count - 1 == 20)
        #expect(!embedded.contains("url(fonts/"))
    }
}

/// Reference-size artwork, the store and batches.
/// The contract's diagnostics, errors and versions, without WebKit.
@Suite struct ContractShapes {
    @Test func diagnosticsDeriveLinesAndColumnsFromTheOffset() {
        let literal: KaTeXDiagnostic = "Undefined control sequence"
        #expect(literal == KaTeXDiagnostic(message: "Undefined control sequence") && literal.description == literal.message)
        #expect(KaTeXError.parse("x") == .parse(KaTeXDiagnostic(message: "x")))
        let first = KaTeXDiagnostic(message: "m", utf16Offset: 4, in: "a + \\bad")
        #expect(first.line == 1 && first.column == 5 && first.utf16Offset == 4)
        #expect(first.description == "Line 1, column 5: m")
        let crlf = KaTeXDiagnostic(message: "m", utf16Offset: 11, in: "a \\\\\r\n\u{1F600} + \\bad")
        #expect(crlf.line == 2 && crlf.column == 6)
        let cr = KaTeXDiagnostic(message: "m", utf16Offset: 2, in: "a\rb")
        #expect(cr.line == 2 && cr.column == 1)
        for offset in [nil, -1, 99] {
            let none = KaTeXDiagnostic(message: "m", utf16Offset: offset, in: "abc")
            #expect(none.line == nil && none.column == nil && none.utf16Offset == nil)
        }
    }

    @Test func invalidArgumentsAreInvalidOptions() throws {
        #if canImport(WebKit)
        #expect(throws: KaTeXError.invalidOptions("unsupported color \"nope\"; use #rrggbb, #rrggbbaa or rgb()")) {
            try KaTeXRenderer.artworkKey("x", color: "nope")
        }
        #endif
        #expect(throws: KaTeXError.self) { try KaTeXEngine.shared.mathML("x", options: KaTeXOptions(maxExpand: -1)) }
        do {
            _ = try KaTeXEngine.shared.mathML("x", options: KaTeXOptions(maxSize: .nan))
            Issue.record("accepted an invalid maxSize")
        } catch KaTeXError.invalidOptions {}
    }

    @Test func engineVersionNamesKaTeXAndTheRevision() throws {
        let key = try portableKey("x")
        #expect(key.engineVersion == "katex-\(KaTeXEngine.katexVersion)+swift-katex.\(ArtworkKey.currentRevision)")
        #if canImport(WebKit)
        #expect(KaTeXRenderer.engineVersion == key.engineVersion)
        #expect(KaTeXRenderer.katexVersion == KaTeXEngine.katexVersion)
        #expect(KaTeXRenderer.maximumSourceLength == KaTeXEngine.maximumSourceLength)
        #endif
    }
}

#if canImport(WebKit)
@MainActor @Suite(.serialized) struct SharedArtwork {
    actor RecordingStore: ArtworkStore {
        var entries: [ArtworkKey: Artwork] = [:]
        var lookups = 0
        func artwork(for key: ArtworkKey) async -> Artwork? { lookups += 1; return entries[key] }
        func store(_ artwork: Artwork, for key: ArtworkKey) async { entries[key] = artwork }
    }

    @Test func everySizeSharesOneReferencePDF() async throws {
        let store = RecordingStore()
        let renderer = KaTeXRenderer(store: store)
        let small = try await renderer.render(#"\frac{a}{b}+x^2"#, displayMode: false, fontSize: 13)
        let large = try await renderer.render(#"\frac{a}{b}+x^2"#, displayMode: false, fontSize: 40)
        #expect(small.pdf == large.pdf)
        #expect(await store.entries.count == 1)
        #expect(abs(small.widthEm - large.widthEm) < 1e-9 && abs(small.baselineEm - large.baselineEm) < 1e-9)
        #expect(abs(large.size.width / small.size.width - 40.0 / 13.0) < 1e-9)
        #expect(small.depthEm > 0 && small.baselineEm > 0)
        let reference = try #require(await store.entries.values.first)
        #expect(reference.fontSize == KaTeXRenderer.referenceFontSize)
        // The margin is in the artwork: the ink box is narrower by two margins.
        #expect(reference.widthEm > 2 * Artwork.marginEm)
    }

    @Test func aSharedStoreAvoidsRenderingAgain() async throws {
        let store = RecordingStore()
        let first = KaTeXRenderer(store: store)
        let art = try await first.render(#"\sqrt{2}"#, fontSize: 17)
        let second = KaTeXRenderer(store: store)
        let again = try await second.render(#"\sqrt{2}"#, fontSize: 21)
        #expect(again.pdf == art.pdf)
        #expect(await store.entries.count == 1)
        #expect(await store.lookups == 2)
    }

    @Test func optionsReachTheArtwork() async throws {
        let renderer = KaTeXRenderer()
        let options = KaTeXOptions(macros: ["\\RR": "\\mathbb{R}"])
        _ = try await renderer.render(#"x \in \RR"#, options: options)
        await #expect(throws: KaTeXError.self) { try await renderer.render(#"x \in \RR"#) }
        await #expect(throws: KaTeXError.self) { try await renderer.render("é", options: KaTeXOptions(strict: .error)) }
        #expect(renderer.cached(#"x \in \RR"#, options: options) != nil)
    }

    @Test func batchKeepsOrderAndIsolatesFailures() async throws {
        let renderer = KaTeXRenderer()
        let requests = [
            KaTeXRenderer.Request("a^2", displayMode: false, fontSize: 17),
            KaTeXRenderer.Request(#"x + \notacommand"#),
            KaTeXRenderer.Request(#"\int_0^1 x\,dx"#, fontSize: 20, color: "#ff0000"),
            KaTeXRenderer.Request("a^2", displayMode: false, fontSize: 34),
            KaTeXRenderer.Request("y", color: "not a color"),
        ]
        let results = try await renderer.render(batch: requests)
        #expect(results.count == requests.count)
        let a = try results[0].get(), b = try results[3].get()
        #expect(a.pdf == b.pdf && abs(b.size.width - 2 * a.size.width) < 1e-9)
        guard case .failure(.parse(let diagnostic)) = results[1] else { Issue.record("expected a parse error"); return }
        #expect(diagnostic.utf16Offset == 4)
        #expect(try results[2].get().size.width > 20)
        guard case .failure(.invalidOptions) = results[4] else { Issue.record("expected a color error"); return }

        // Batch and single rendering produce the same measurements.
        let single = try await KaTeXRenderer().render(#"\int_0^1 x\,dx"#, fontSize: 20, color: "#ff0000")
        let batched = try results[2].get()
        #expect(abs(single.size.width - batched.size.width) < 0.01 && abs(single.baseline - batched.baseline) < 0.01)
    }

    @Test func eachBatchPDFHoldsOnlyItsFormula() async throws {
        let renderer = KaTeXRenderer()
        let results = try await renderer.render(batch: [
            KaTeXRenderer.Request(#"\text{alphaonly}"#), KaTeXRenderer.Request(#"\text{betaonly}"#),
        ])
        let alpha = try results[0].get(), beta = try results[1].get()
        #expect(alpha.pdf != beta.pdf)
        #expect(alpha.size.height < 2 * KaTeXRenderer.referenceFontSize)
    }

    @Test func rendererMathMLMatchesTheEngine() async throws {
        let options = KaTeXOptions(macros: ["\\RR": "\\mathbb{R}"])
        let viaRenderer = try await KaTeXRenderer.shared.mathML(#"\RR^n"#, options: options)
        let viaEngine = try KaTeXEngine.shared.mathML(#"\RR^n"#, options: options)
        #expect(viaRenderer == viaEngine)
        #expect(try KaTeXRenderer.shared.renderHTML("x") == KaTeXEngine.shared.renderHTML("x"))
    }
}

/// Cold, warm and batch timings. Run in release on the target hardware:
/// `SWIFT_KATEX_BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter Benchmarks`
@MainActor @Suite(.serialized) struct Benchmarks {
    static let formulas: [String] = (0..<40).map { i in
        [#"\frac{a_{\#(i)}}{b} + \sqrt{x^{\#(i)}}"#, #"\int_0^{\#(i)} e^{-x^2}\,dx"#,
         #"\sum_{k=1}^{\#(i)} k^2"#, #"\begin{pmatrix} \#(i) & 1 \\ 0 & 1 \end{pmatrix}"#][i % 4]
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["SWIFT_KATEX_BENCHMARK"] != nil))
    func timings() async throws {
        let clock = ContinuousClock()
        func ms(_ d: Duration) -> String { String(format: "%.1f ms", Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000) }

        let cold = KaTeXRenderer()
        let coldTime = try await clock.measure { _ = try await cold.render(Self.formulas[0]) }
        let warmNew = try await clock.measure { _ = try await cold.render(Self.formulas[1]) }
        let cached = try await clock.measure { _ = try await cold.render(Self.formulas[1]) }
        let rescaled = try await clock.measure { _ = try await cold.render(Self.formulas[1], fontSize: 31) }

        let sequential = KaTeXRenderer()
        _ = try await sequential.render("x")
        let sequentialTime = try await clock.measure {
            for tex in Self.formulas { _ = try await sequential.render(tex) }
        }
        let batched = KaTeXRenderer()
        _ = try await batched.render("x")
        let batchTime = try await clock.measure {
            _ = try await batched.render(batch: Self.formulas.map { KaTeXRenderer.Request($0) })
        }

        _ = try KaTeXEngine.shared.mathML("x")
        let mathMLTime = clock.measure { for tex in Self.formulas { _ = try? KaTeXEngine.shared.mathML(tex) } }
        let htmlTime = clock.measure { for tex in Self.formulas { _ = try? KaTeXEngine.shared.renderHTML(tex) } }

        let n = Self.formulas.count
        print("""
        Swift-KaTeX benchmark (\(n) formulas)
          cold first render:        \(ms(coldTime))
          warm, new formula:        \(ms(warmNew))
          cached, same size:        \(ms(cached))
          cached, new size:         \(ms(rescaled))
          sequential render × \(n): \(ms(sequentialTime))  (\(ms(sequentialTime / n)) each)
          batch render × \(n):      \(ms(batchTime))  (\(ms(batchTime / n)) each)
          engine MathML × \(n):     \(ms(mathMLTime))  (\(ms(mathMLTime / n)) each)
          engine HTML × \(n):       \(ms(htmlTime))  (\(ms(htmlTime / n)) each)
        """)
    }
}
#endif
