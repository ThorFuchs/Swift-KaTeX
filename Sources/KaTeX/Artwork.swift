// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// A rendered formula as a one-page vector PDF and its layout measurements.
///
/// Obtain artwork from ``KaTeXRenderer/render(_:displayMode:fontSize:color:)``.
/// The PDF has a transparent background. Its color is fixed at rendering time.
/// The public data and measurements are immutable.
public final class Artwork: @unchecked Sendable {
    /// The one-page vector PDF data.
    public let pdf: Data
    /// The natural artwork size in points.
    public let size: CGSize
    /// The baseline measured in points from the top of the artwork.
    ///
    /// For display math, this is the bottom edge. For inline math, it is the
    /// measured typographic baseline used by ``MathView`` for alignment.
    public let baseline: CGFloat
    /// Immutable after creation; only read for drawing.
    let page: CGPDFPage?

    init(pdf: Data, size: CGSize, baseline: CGFloat) {
        self.pdf = pdf
        self.size = size
        self.baseline = baseline
        page = CGDataProvider(data: pdf as CFData).flatMap(CGPDFDocument.init)?.page(at: 1)
    }

    /// The largest bitmap ``png(scale:)`` creates, in pixels.
    public static let maximumPixelCount = 64_000_000

    /// The artwork as a PNG image with a transparent background.
    ///
    /// The PDF is rasterized at `scale` pixels per point, so the image is
    /// ``size`` times `scale` pixels, rounded up. Its resolution metadata is
    /// 72 × `scale` pixels per inch, so applications that honor it place the
    /// image at ``size`` in points. ``baseline`` applies unchanged in points.
    ///
    /// - Parameter scale: Pixels per point, such as 2 or 3 for Retina screens
    ///   and 4 or more for print.
    /// - Returns: PNG data in the sRGB color space.
    /// - Throws: ``KaTeXError/engine(_:)`` if `scale` is not finite and
    ///   positive, the image would exceed ``maximumPixelCount``, or encoding fails.
    public func png(scale: CGFloat = 2) throws -> Data {
        guard scale.isFinite, scale > 0 else { throw KaTeXError.engine("scale must be finite and positive") }
        let width = (size.width * scale).rounded(.up)
        let height = (size.height * scale).rounded(.up)
        guard width >= 1, height >= 1, width * height <= CGFloat(Self.maximumPixelCount) else {
            throw KaTeXError.engine("the image would exceed \(Self.maximumPixelCount) pixels")
        }
        guard let page else { throw KaTeXError.engine("the PDF has no page") }
        let box = page.getBoxRect(.mediaBox)
        guard box.width > 0, box.height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw KaTeXError.engine("unable to create a bitmap") }
        context.interpolationQuality = .high
        context.scaleBy(x: size.width * scale / box.width, y: size.height * scale / box.height)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.drawPDFPage(page)
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw KaTeXError.engine("unable to encode PNG") }
        let dpi = 72 * scale
        CGImageDestinationAddImage(destination, image, [
            kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw KaTeXError.engine("unable to encode PNG") }
        return data as Data
    }
}

/// Draws an `Artwork` at its natural size, scaled down uniformly when narrower space is offered.
struct ArtworkCanvas: View {
    let artwork: Artwork

    var body: some View {
        Canvas { context, size in
            guard let page = artwork.page else { return }
            let box = page.getBoxRect(.mediaBox)
            guard box.width > 0, box.height > 0 else { return }
            context.withCGContext { cg in
                cg.translateBy(x: 0, y: size.height)
                cg.scaleBy(x: size.width / box.width, y: -size.height / box.height)
                cg.translateBy(x: -box.minX, y: -box.minY)
                cg.drawPDFPage(page)
            }
        }
        .aspectRatio(artwork.size, contentMode: .fit)
        .frame(maxWidth: artwork.size.width)
    }
}

/// A small bounded cache shared by a renderer's views.
@MainActor final class ArtworkCache {
    struct Key: Hashable {
        let tex: String
        let displayMode: Bool
        let fontSize: CGFloat
        let color: String
    }
    private final class CacheKey: NSObject {
        let value: Key
        init(_ value: Key) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? CacheKey)?.value == value }
    }
    private final class Box { let value: Result<Artwork, any Error>; init(_ v: Result<Artwork, any Error>) { value = v } }
    private let cache: NSCache<CacheKey, Box> = { let c = NSCache<CacheKey, Box>(); c.countLimit = 4_000; return c }()

    func value(_ key: Key) -> Result<Artwork, any Error>? { cache.object(forKey: CacheKey(key))?.value }
    func store(_ key: Key, _ value: Result<Artwork, any Error>) { cache.setObject(Box(value), forKey: CacheKey(key)) }
}

/// A small bounded cache of MathML results.
@MainActor final class MathMLCache {
    struct Key: Hashable {
        let tex: String
        let displayMode: Bool
    }
    private final class CacheKey: NSObject {
        let value: Key
        init(_ value: Key) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? CacheKey)?.value == value }
    }
    private final class Box { let value: Result<String, any Error>; init(_ v: Result<String, any Error>) { value = v } }
    private let cache: NSCache<CacheKey, Box> = { let c = NSCache<CacheKey, Box>(); c.countLimit = 4_000; return c }()

    func value(_ key: Key) -> Result<String, any Error>? { cache.object(forKey: CacheKey(key))?.value }
    func store(_ key: Key, _ value: Result<String, any Error>) { cache.setObject(Box(value), forKey: CacheKey(key)) }
}

extension Color {
    /// `#rrggbb` (or `#rrggbbaa`) for passing a resolved SwiftUI color to the page.
    /// `Color.Resolved` stores linear components, so convert through sRGB first.
    static func cssHex(_ resolved: Color.Resolved) -> String {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let comps = resolved.cgColor.converted(to: srgb, intent: .defaultIntent, options: nil)?.components ?? [0, 0, 0, 1]
        func c(_ v: CGFloat) -> String { String(format: "%02x", Int((max(0, min(1, v)) * 255).rounded())) }
        let alpha = comps.count > 3 ? comps[3] : 1
        return "#" + c(comps[0]) + c(comps[1]) + c(comps[2]) + (alpha < 1 ? c(alpha) : "")
    }
}
