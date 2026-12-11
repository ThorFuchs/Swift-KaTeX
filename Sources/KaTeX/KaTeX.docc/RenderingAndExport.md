# Rendering and exporting artwork

Render TeX independently of a SwiftUI view and obtain a vector PDF, a PNG
image, MathML or HTML.

## Render on the main actor

```swift
import Foundation
import KaTeX

@MainActor
func formulaPDF(source: String) async throws -> Data {
    let artwork = try await KaTeXRenderer.shared.render(source, displayMode: false)
    return artwork.pdf
}
```

``Artwork/pdf`` contains the transparent, one-page vector PDF, drawn at
``KaTeXRenderer/referenceFontSize``; ``Artwork/size`` is the size in points at
which to place it for the requested font size. Scale the PDF to that size when you embed it. ``Artwork/baseline`` is measured
from the top. For inline formulas, it is the measured text baseline.
The PDF color is selected when calling the renderer and doesn't adapt later.

## Export a PNG image

``Artwork/png(scale:)`` rasterizes the PDF with a transparent background, for
documents and applications that don't take PDF images:

```swift
let artwork = try await KaTeXRenderer.shared.render(source, displayMode: false)
let png = try artwork.png(scale: 3)
```

The image is ``Artwork/size`` times the scale in pixels, and its resolution
metadata places it at ``Artwork/size`` in points. Use 2 or 3 for screens and
4 or more for print.

## Render MathML

``KaTeXRenderer/mathML(_:displayMode:options:)`` returns KaTeX's MathML for web pages
and EPUB books:

```swift
let markup = try await KaTeXRenderer.shared.mathML(#"\frac{a}{b}"#)
// <math xmlns="http://www.w3.org/1998/Math/MathML" display="block">…</math>
```

The result is a single, well-formed `math` element with the TeX source as an
annotation, so it fits XHTML as well as HTML. MathML has no size or color: the
reader draws it in the surrounding text style, with its own math fonts. Parse
errors and limits are the same as for artwork.

For HTML pages that should look exactly like KaTeX, use
``KaTeXEngine/renderHTML(_:displayMode:options:)`` with
``KaTeXEngine/stylesheet(embeddingFonts:)``; see <doc:SharingRenderedMath>.
KaTeX produces HTML and MathML; it doesn't produce SVG.

## Share a custom renderer

``KaTeXRenderer/shared`` is used by default. If you need a separate queue and
cache, create a renderer and set `.mathRenderer(_:)` on an ancestor:

```swift
import KaTeX
import SwiftUI

struct FormulaGroup: View {
    @State private var renderer = KaTeXRenderer()

    var body: some View {
        VStack {
            MathView(#"a^2+b^2=c^2"#)
            MathView(#"\sqrt{x}"#)
        }
        .mathRenderer(renderer)
    }
}
```

Each renderer owns its own WebKit host and caches, and by default its own
in-memory ``ArtworkStore``. Pass a shared store to
``KaTeXRenderer/init(store:engine:)`` so renderers reuse each other's artwork.
Keep the instance stable for as long as its views should share work. An explicitly injected renderer doesn't
change the process-wide ``KaTeXRenderer/shared`` instance.
