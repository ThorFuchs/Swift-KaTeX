# Sharing rendered math across outputs

Render each formula once and use the result for screen, print, web and
office documents.

## One set of options

``KaTeXOptions`` holds every KaTeX setting the package passes: `strict`,
`maxExpand`, `maxSize`, `trust` and `macros`. The artwork renderer, the MathML
renderer and the HTML engine map it to KaTeX through the same script, so a
formula that parses in one output parses the same way in the others. Set it
for views with `.mathOptions(_:)` and pass the same value to the renderer and
the engine:

```swift
import Foundation
import KaTeX

let options = KaTeXOptions(macros: [#"\RR"#: #"\mathbb{R}"#])

@MainActor
func formulaOutputs(_ tex: String) async throws -> (pdf: Data, mathML: String) {
    let artwork = try await KaTeXRenderer.shared.render(tex, displayMode: false, options: options)
    let mathML = try await KaTeXRenderer.shared.mathML(tex, displayMode: false, options: options)
    return (artwork.pdf, mathML)
}
```

## Size-independent artwork

The renderer draws each formula at ``KaTeXRenderer/referenceFontSize`` and
measures it without rounding. ``Artwork/widthEm``, ``Artwork/heightEm``,
``Artwork/baselineEm`` and ``Artwork/depthEm`` describe it in ems, so one
PDF serves every font size: ``Artwork/scaled(toFontSize:)`` returns the same
PDF measured at another size, and `render` with a new `fontSize` does the same
from the cache. The artwork includes a transparent margin of
``Artwork/marginEm`` on each side, so glyphs that extend past KaTeX's box
aren't clipped.

## A persistent store

``ArtworkKey`` names reference artwork by content: a SHA-256 of the TeX, the
layout mode, the options digest, the KaTeX version, the color, the reference
size and the renderer's layout revision. ``Artwork`` is `Codable`. Together
they let an app keep artwork on disk with its own ``ArtworkStore``:

```swift
import Foundation
import KaTeX

actor DiskArtworkStore: ArtworkStore {
    let directory: URL
    init(directory: URL) { self.directory = directory }

    func artwork(for key: ArtworkKey) async -> Artwork? {
        let url = directory.appending(path: key.digest)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(Artwork.self, from: data)
    }

    func store(_ artwork: Artwork, for key: ArtworkKey) async {
        let url = directory.appending(path: key.digest)
        try? PropertyListEncoder().encode(artwork).write(to: url, options: .atomic)
    }
}

@MainActor
func useDiskStore(at directory: URL) {
    KaTeXRenderer.shared.store = DiskArtworkStore(directory: directory)
}
```

Set the store before views start rendering. A store sees only reference
artwork; parse errors stay in the renderer's memory.

## Many formulas at once

``KaTeXRenderer/render(batch:)`` answers cached formulas first, then lays out
the rest on the page in one JavaScript call per group and gives each its own
PDF. Results come back in request order, one per request.

The batch deliberately makes one PDF per formula rather than one PDF of the
whole page cropped to each formula. Cropping only changes the visible box: the
other formulas' drawing commands and fonts would stay inside every cropped
file, hidden. That would multiply file sizes, and text extraction or search in
an exported document would find formulas that aren't visible. Separate PDFs
keep each file limited to its own formula.

## HTML and MathML off the main actor

``KaTeXEngine`` runs the bundled KaTeX in JavaScriptCore, without WebKit, and
can be called from any thread. It's also available on Linux, where it uses the
system's JavaScriptCore library (`libjavascriptcoregtk-4.1`) with the same
bundled scripts, so a server produces the same HTML and MathML as the app. ``KaTeXEngine/renderHTML(_:displayMode:options:)``
returns KaTeX's HTML; ``KaTeXEngine/stylesheet(embeddingFonts:)`` returns the
matching CSS, with the fonts either beside it in ``KaTeXEngine/fontsDirectoryURL``
or inlined as data URIs. ``KaTeXEngine/mathML(_:displayMode:options:)``
returns the same MathML as the renderer.

```swift
import KaTeX

func htmlPage(for tex: String) throws -> String {
    let body = try KaTeXEngine.shared.renderHTML(tex)
    let css = try KaTeXEngine.stylesheet(embeddingFonts: true)
    return "<!doctype html><style>\(css)</style><p>\(body)</p>"
}
```

The bundled fonts are under the SIL Open Font License 1.1, with a Reserved
Font Name for each family; see ``KaTeXEngine/fonts`` and the package's
`NOTICE` before modifying or renaming them.
