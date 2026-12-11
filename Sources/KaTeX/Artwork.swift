// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// A rendered formula as a one-page vector PDF and its layout measurements.
///
/// Obtain artwork from ``KaTeXRenderer/render(_:displayMode:fontSize:color:options:)``.
/// The PDF has a transparent background. Its color is fixed at rendering time.
/// The public data and measurements are immutable.
///
/// The PDF is the same at every size: the renderer draws a formula once at
/// ``KaTeXRenderer/referenceFontSize`` and scales it. ``size`` and ``baseline``
/// are in points at ``fontSize``; the em metrics, such as ``widthEm``, are
/// independent of size. Use ``scaled(toFontSize:)`` for another size without
/// rendering again. Artwork is `Codable`, for a persistent ``ArtworkStore``.
public final class Artwork: @unchecked Sendable, Codable {
    /// The one-page vector PDF data.
    ///
    /// The page is drawn at ``KaTeXRenderer/referenceFontSize``, so its media
    /// box is generally not ``size``. Place or draw it scaled to ``size``, as
    /// ``png(scale:)`` and ``MathView`` do; artwork at every size shares this PDF.
    public let pdf: Data
    /// The artwork size in points at ``fontSize``.
    ///
    /// It includes a small transparent margin on every side, so glyphs that
    /// extend beyond KaTeX's box aren't clipped.
    public let size: CGSize
    /// The baseline measured in points from the top of the artwork.
    ///
    /// For display math, this is the bottom edge. For inline math, it is the
    /// measured typographic baseline used by ``MathView`` for alignment.
    public let baseline: CGFloat
    /// The font size, in points, that ``size`` and ``baseline`` correspond to.
    public let fontSize: CGFloat
    /// The ``KaTeXRenderer/engineVersion`` that produced this artwork.
    ///
    /// Artwork decoded from data written before this property existed has an
    /// empty engine version.
    public let engineVersion: String
    /// Immutable after creation; only read for drawing.
    let page: CGPDFPage?

    /// Creates artwork from a PDF and its measurements.
    ///
    /// The PDF's media box is drawn scaled to `size`.
    ///
    /// - Parameters:
    ///   - pdf: One-page PDF data.
    ///   - size: The artwork size in points at `fontSize`.
    ///   - baseline: The baseline in points from the top.
    ///   - fontSize: The font size in points that `size` and `baseline` correspond to.
    ///   - engineVersion: The ``KaTeXRenderer/engineVersion`` that produced the artwork.
    public init(pdf: Data, size: CGSize, baseline: CGFloat, fontSize: CGFloat = KaTeXRenderer.referenceFontSize,
                engineVersion: String = KaTeXRenderer.engineVersion) {
        self.pdf = pdf
        self.size = size
        self.baseline = baseline
        self.fontSize = fontSize
        self.engineVersion = engineVersion
        page = CGDataProvider(data: pdf as CFData).flatMap(CGPDFDocument.init)?.page(at: 1)
    }

    private init(sharing artwork: Artwork, fontSize: CGFloat) {
        let factor = fontSize / artwork.fontSize
        pdf = artwork.pdf
        size = CGSize(width: artwork.size.width * factor, height: artwork.size.height * factor)
        baseline = artwork.baseline * factor
        self.fontSize = fontSize
        engineVersion = artwork.engineVersion
        page = artwork.page
    }

    /// The width in ems, including the margins.
    public var widthEm: CGFloat { size.width / fontSize }
    /// The height in ems, including the margins: ``baselineEm`` plus ``depthEm``.
    public var heightEm: CGFloat { size.height / fontSize }
    /// The distance from the top edge to the baseline, in ems.
    public var baselineEm: CGFloat { baseline / fontSize }
    /// The distance from the baseline to the bottom edge, in ems.
    public var depthEm: CGFloat { heightEm - baselineEm }
    /// The transparent margin on each side, in ems.
    ///
    /// The margin is part of ``size``. To place the ink box exactly, offset
    /// the artwork by this amount times the font size.
    public static let marginEm: CGFloat = 1.0 / 32

    /// The same PDF measured at another font size. Nothing is rendered.
    ///
    /// - Parameter fontSize: A finite, positive point size.
    /// - Returns: Artwork sharing this PDF, or `self` if the size is unchanged or invalid.
    public func scaled(toFontSize fontSize: CGFloat) -> Artwork {
        guard fontSize.isFinite, fontSize > 0, fontSize != self.fontSize, self.fontSize > 0 else { return self }
        return Artwork(sharing: self, fontSize: fontSize)
    }

    private enum CodingKeys: String, CodingKey { case pdf, width, height, baseline, fontSize, engineVersion }

    /// Decodes artwork encoded by ``encode(to:)``.
    ///
    /// - Parameter decoder: The decoder to read from.
    /// - Throws: `DecodingError` if a field is missing, a measurement isn't
    ///   finite and positive, or the PDF has no page.
    public convenience init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let pdf = try c.decode(Data.self, forKey: .pdf)
        let width = try c.decode(Double.self, forKey: .width)
        let height = try c.decode(Double.self, forKey: .height)
        let baseline = try c.decode(Double.self, forKey: .baseline)
        let fontSize = try c.decode(Double.self, forKey: .fontSize)
        let engineVersion = try c.decodeIfPresent(String.self, forKey: .engineVersion) ?? ""
        guard [width, height, fontSize].allSatisfy({ $0.isFinite && $0 > 0 }), baseline.isFinite else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "invalid artwork measurements"))
        }
        self.init(pdf: pdf, size: CGSize(width: width, height: height), baseline: baseline, fontSize: fontSize,
                  engineVersion: engineVersion)
        guard page != nil else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "the PDF has no page"))
        }
    }

    /// Encodes the PDF and its measurements.
    ///
    /// - Parameter encoder: The encoder to write to.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pdf, forKey: .pdf)
        try c.encode(Double(size.width), forKey: .width)
        try c.encode(Double(size.height), forKey: .height)
        try c.encode(Double(baseline), forKey: .baseline)
        try c.encode(Double(fontSize), forKey: .fontSize)
        try c.encode(engineVersion, forKey: .engineVersion)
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
    /// - Throws: ``KaTeXError/invalidOptions(_:)`` if `scale` isn't finite and
    ///   positive or the image would exceed ``maximumPixelCount``, and
    ///   ``KaTeXError/engine(_:)`` if drawing or encoding fails.
    public func png(scale: CGFloat = 2) throws -> Data {
        guard scale.isFinite, scale > 0 else { throw KaTeXError.invalidOptions("scale must be finite and positive") }
        let width = (size.width * scale).rounded(.up)
        let height = (size.height * scale).rounded(.up)
        guard width >= 1, height >= 1, width * height <= CGFloat(Self.maximumPixelCount) else {
            throw KaTeXError.invalidOptions("the image would exceed \(Self.maximumPixelCount) pixels")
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
