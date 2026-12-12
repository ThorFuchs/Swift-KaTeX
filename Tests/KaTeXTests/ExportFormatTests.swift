#if canImport(WebKit)
import CoreGraphics
import Foundation
import ImageIO
@testable import KaTeX
import Testing

@MainActor @Suite(.serialized) struct ExportFormats {
    let renderer = KaTeXRenderer.shared

    @Test func mathMLIsOneWellFormedMathElement() async throws {
        let display = try await renderer.mathML(#"\frac{a}{b} + \sqrt{x}"#)
        #expect(display.hasPrefix(#"<math xmlns="http://www.w3.org/1998/Math/MathML" display="block">"#))
        #expect(display.hasSuffix("</math>"))
        #expect(display.contains("<mfrac>") && display.contains("<msqrt>"))
        #expect(display.contains(#"<annotation encoding="application/x-tex">\frac{a}{b} + \sqrt{x}</annotation>"#))
        let inline = try await renderer.mathML("x^2", displayMode: false)
        #expect(inline.hasPrefix(#"<math xmlns="http://www.w3.org/1998/Math/MathML">"#))
        for markup in [display, inline] {
            #expect(XMLParser(data: Data(markup.utf8)).parse(), "well-formed: \(markup)")
        }
    }

    @Test func mathMLEscapesHostileText() async throws {
        let markup = try await renderer.mathML(#"\text{</math><script>alert(1)</script> " ' \&}"#)
        #expect(!markup.contains("<script>"))
        #expect(markup.contains("&lt;/math&gt;&lt;script&gt;"))
        #expect(XMLParser(data: Data(markup.utf8)).parse())
    }

    @Test func mathMLReportsParseErrorsAndLimits() async {
        do {
            _ = try await renderer.mathML(#"\notacommand{x}"#)
            Issue.record("accepted an undefined command")
        } catch KaTeXError.parse(let diagnostic) {
            #expect(diagnostic.message.contains("Undefined control sequence"))
            #expect(diagnostic.utf16Offset == 0 && diagnostic.line == 1 && diagnostic.column == 1)
        } catch {
            Issue.record("unexpected \(error)")
        }
        let long = String(repeating: "x", count: KaTeXRenderer.maximumSourceLength + 1)
        await #expect(throws: KaTeXError.tooLong) { try await renderer.mathML(long) }
    }

    @Test func mathMLDoesNotLink() async throws {
        let markup = try await renderer.mathML(#"\href{https://example.com}{x} \url{https://example.com}"#)
        #expect(!markup.contains("href="))
    }

    @Test func pngHasTheArtworkSizeTimesScale() async throws {
        let art = try await renderer.render(#"\int_0^1 x^2\,dx"#, displayMode: false)
        for scale: CGFloat in [1, 2, 3] {
            let png = try art.png(scale: scale)
            #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
            let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(image.width == Int((art.size.width * scale).rounded(.up)))
            #expect(image.height == Int((art.size.height * scale).rounded(.up)))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            let dpi = try #require(properties[kCGImagePropertyDPIWidth] as? Double)
            #expect(abs(dpi - Double(72 * scale)) < 0.5)
        }
    }

    @Test func pngIsTransparentWithInk() async throws {
        let art = try await renderer.render("x+y", color: "#ff0000")
        let png = try art.png(scale: 2)
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        #expect(drawn)
        var transparent = 0, red = 0
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[offset + 3] == 0 { transparent += 1 }
            if pixels[offset + 3] > 128, pixels[offset] > 128, pixels[offset + 2] < 64 { red += 1 }
        }
        #expect(transparent > width * height / 4)
        #expect(red > 0)
    }

    @Test func pngRejectsInvalidScales() async throws {
        let art = try await renderer.render("x")
        for scale: CGFloat in [0, -1, .infinity, .nan, 100_000] {
            do {
                _ = try art.png(scale: scale)
                Issue.record("accepted scale \(scale)")
            } catch KaTeXError.invalidOptions {}
        }
    }

    @Test func prewarmAndReset() async throws {
        let renderer = KaTeXRenderer()
        await renderer.prewarm()
        await renderer.prewarm()
        let first = try await renderer.render(#"\frac{a}{b}"#)
        #expect(renderer.cached(#"\frac{a}{b}"#) != nil)
        renderer.reset()
        #expect(renderer.cached(#"\frac{a}{b}"#) == nil)
        // The store keeps the reference artwork across a reset.
        let second = try await renderer.render(#"\frac{a}{b}"#)
        #expect(second.pdf == first.pdf && second.size == first.size)
        let fresh = try await KaTeXRenderer().render(#"\sqrt{x}"#)
        #expect(fresh.engineVersion == KaTeXRenderer.engineVersion)
    }
}
#endif
