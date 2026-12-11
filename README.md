# Swift-KaTeX

TeX math for SwiftUI, rendered by the bundled [KaTeX](https://katex.org) 0.19.1 to **vector PDF artwork**.

## Gallery

Explore eight editable examples in the [macOS SwiftUI gallery](Examples/KaTeXGallery/README.md).
The images below are captured from its real `MathView` and `InlineMath` cards.
For notation and examples, see the [DocC mathematics guide](Sources/KaTeX/KaTeX.docc/MathNotation.md).

| Fractions and roots | Integrals |
| --- | --- |
| ![A quadratic formula with a fraction and square root](Sources/KaTeX/KaTeX.docc/Resources/fractions.png) | ![A definite integral](Sources/KaTeX/KaTeX.docc/Resources/calculus.png) |
| [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/fractions.tex) | [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/calculus.tex) |
| **Series and limits** | **Matrices** |
| ![An infinite sum](Sources/KaTeX/KaTeX.docc/Resources/series.png) | ![A matrix transformation](Sources/KaTeX/KaTeX.docc/Resources/matrix.png) |
| [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/series.tex) | [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/matrix.tex) |
| **Piecewise functions** | **Sets and logic** |
| ![A piecewise function](Sources/KaTeX/KaTeX.docc/Resources/cases.png) | ![A statement about real numbers](Sources/KaTeX/KaTeX.docc/Resources/symbols.png) |
| [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/cases.tex) | [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/symbols.tex) |
| **Aligned equations** | **Inline math** |
| ![An aligned algebraic derivation](Sources/KaTeX/KaTeX.docc/Resources/aligned.png) | ![A formula inside a SwiftUI paragraph](Sources/KaTeX/KaTeX.docc/Resources/inline.png) |
| [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/aligned.tex) | [TeX source](Examples/KaTeXGallery/Sources/GalleryContent/Formulas/inline.tex) |

## Installation

Add `https://github.com/ThorFuchs/Swift-KaTeX.git` as a Swift package dependency
and add the `KaTeX` product to your target. For a SwiftPM package:

```swift
dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-KaTeX.git", from: "0.4.0"),
],
targets: [
    .target(name: "YourTarget", dependencies: [.product(name: "KaTeX", package: "Swift-KaTeX")]),
]
```

## Usage

```swift
import KaTeX

MathView(#"\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}"#)              // display math
MathView(#"a^2 + b^2 = c^2"#, displayMode: false, fontSize: 15)           // inline layout

let art = try await KaTeXRenderer.shared.render(#"\binom{n}{k}"#, color: "#1d1d1f")
art.pdf       // one-page vector PDF, for export or printing
art.size      // points
art.baseline  // from the top, for inline alignment
try art.png(scale: 3)  // transparent PNG, 3 pixels per point

let mathML = try await KaTeXRenderer.shared.mathML(#"\binom{n}{k}"#)  // one <math> element
```

### One formula, every output

`KaTeXOptions` (`strict`, `maxExpand`, `maxSize`, `trust`, `macros`) is shared
by artwork, MathML and HTML, which all run the same bundled KaTeX through the
same option mapping. Set it for views with `.mathOptions(_:)`.

```swift
let options = KaTeXOptions(macros: [#"\RR"#: #"\mathbb{R}"#])

// Artwork is drawn once at a reference size and scaled: no re-render per size.
let art = try await KaTeXRenderer.shared.render(#"x \in \RR"#, displayMode: false, fontSize: 17, options: options)
art.widthEm; art.heightEm; art.baselineEm; art.depthEm   // size-independent metrics
let big = art.scaled(toFontSize: 24)                      // same PDF, new measurements

// Strings from JavaScriptCore, callable from any thread, no WebKit.
let html = try KaTeXEngine.shared.renderHTML(#"x \in \RR"#, options: options)
let mathML = try KaTeXEngine.shared.mathML(#"x \in \RR"#, options: options)
let css = try KaTeXEngine.stylesheet(embeddingFonts: true)   // @font-face with data: URIs

// Many formulas, one WebKit layout round trip per group.
let results = try await KaTeXRenderer.shared.render(batch: [.init("a^2"), .init(#"\sqrt{b}"#)])
```

`ArtworkKey` is a content hash (TeX SHA-256, display mode, options digest,
KaTeX version, RGBA color, reference size, layout revision); `Artwork` is
`Codable`. Give a renderer your own `ArtworkStore` to share artwork in memory
and on disk across the app: `KaTeXRenderer.shared.store = myStore`. See the
DocC guide *Sharing rendered math across outputs*.

Colors are `#rgb`, `#rrggbb`, `#rrggbbaa`, `rgb()`/`rgba()`, `black`, `white`
or `transparent`; other CSS color names are rejected so that equal colors
always share one cache key. Parse errors are `KaTeXError.parse(message, position:)`,
with KaTeX's zero-based UTF-16 offset of the offending token.

The default font size follows Dynamic Type. A `fontSize` passed explicitly is
a fixed point size; use `@ScaledMetric` in the caller if that size should scale.
For inline math, an `HStack(alignment: .firstTextBaseline)` aligns the formula
with adjacent views. This doesn't insert a view into a wrapping `Text` paragraph.

For a single formula in a wrapping paragraph, `InlineMath` supplies a `Text`
value that can be interpolated:

```swift
import KaTeX
import SwiftUI

struct FormulaParagraph: View {
    var body: some View {
        InlineMath(#"E = mc^2"#) { formula in
            Text("Einstein showed that \(formula) relates mass and energy.")
        }
    }
}
```

The formula is an image in the paragraph, rendered asynchronously at display
resolution. Its source is shown while loading and if rendering fails. The
paragraph wraps around it, but the formula doesn't split across lines. When
the closure returns `Text`, the paragraph's accessibility label includes
the TeX source. For other returned views, provide an accessibility label on
the view yourself. Use an explicit paragraph label for a spoken mathematical
description, and verify VoiceOver in your app.
Copying or selecting the image doesn't guarantee TeX output. The default size
scales with body Dynamic Type, not with arbitrary paragraph fonts; `fontSize:`
specifies a fixed point size.

Use the following modifiers on a math view or an ancestor to select a color and
share a custom renderer. Without them, math uses the primary color and
`KaTeXRenderer.shared`. The renderer is main-actor isolated; retain a custom
instance for as long as its views should share a host and cache.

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
        .mathColor(.blue)
    }
}
```

The color is resolved in the view's environment and baked into the PDF.
Arbitrary SwiftUI foreground styles, such as gradients, aren't inherited.

## How it works

- **A shared renderer by default.** One hidden `WKWebView` loads KaTeX from the package's own files, lays formulas out at a 64 pt reference size, and returns a PDF of each measured box with a small margin. Metrics aren't rounded. Each formula is drawn once per color and options and scaled to every size; reference artwork lives in the renderer's `ArtworkStore`. Custom renderers have their own hosts and caches.
- **Strings without WebKit.** MathML and HTML come from `KaTeXEngine`: the same `katex.min.js` and `render.js` in one long-lived, lock-guarded JavaScriptCore context.
- **The view draws artwork, not a WebView.** `MathView` draws that PDF natively:
  - it follows the primary text color in light and dark;
  - it scales down to fit;
  - its context menu has **Show Source** and **Copy Source**;
  - VoiceOver reads the TeX.
- **Rejected formulas stay visible.** A formula KaTeX rejects shows its source with KaTeX's reason, never a blank.
- Inline artwork exposes a baseline from its top through `Artwork.baseline`;
  `MathView` uses it for first and last baseline alignment with adjacent views.

## Safety

- **The TeX is data.** It is passed as an argument to the page, never interpolated into script.
- **Nothing is loaded from the network.** Every `http`/`https` load is blocked, and the CSP allows only the package's own script, styles and fonts.
- **KaTeX runs with `trust: false` by default:** `\href`, `\url` and `\includegraphics` render as text, never as links or loads. `KaTeXOptions.trust` enables them; artwork still never loads from the network, but HTML from `KaTeXEngine` then contains the source's links and image URLs.
- Sources are limited to 20,000 Swift characters; KaTeX uses `maxExpand: 1000` and `maxSize: 50` unless `KaTeXOptions` says otherwise. JavaScriptCore calls have no deadline; `maxExpand` and the source limit bound them. Waiting in the render queue is limited to 60 seconds. Content-rule compilation, page loading, JavaScript rendering, and PDF creation each have their own 30-second deadline. These are asynchronous operation deadlines, not a process sandbox or a complete resource limit for untrusted input.

## Benchmark

Run cold, warm, cached, batch and string timings in a release build:

```bash
SWIFT_KATEX_BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter Benchmarks
```

Results from the `benchmark` CI job (run 48676038125, commit `67f85f3`) on an
Apple M1 virtual machine, macOS 27.0.1, Swift 6.4.2, release build. A virtual
CI runner is slower and noisier than a local Mac, so treat these as an upper bound.

| Measurement (40 formulas) | Time |
| --- | --- |
| Cold first render (new WebKit page and fonts) | 2975 ms |
| Warm, new formula | 17.2 ms |
| Cached, same size | 0.2 ms |
| Cached, new size (rescaled, no render) | 0.1 ms |
| Sequential render, 40 formulas | 304.5 ms (7.6 ms each) |
| Batch render, 40 formulas | 223.0 ms (5.6 ms each) |
| `KaTeXEngine` MathML, 40 formulas | 16.0 ms (0.4 ms each) |
| `KaTeXEngine` HTML, 40 formulas | 36.5 ms (0.9 ms each) |

## Related project

[Swift-MD](https://github.com/ThorFuchs/Swift-MD) writes Markdown as HTML, EPUB, Typst, DOCX, ODT and LaTeX. It doesn't render math itself: a host renders each formula with this package and passes the result to Swift-MD's writers, as MathML for HTML and EPUB, PNG for DOCX and ODT, and PDF for Typst and LaTeX.

## Requirements

- macOS 14, iOS 17 or visionOS 1, and Swift 6.4 tools.
- Tested on macOS and the iOS Simulator. The visionOS Simulator build is supported; runtime tests are pending.
- The package uses SwiftUI and WebKit and does not support Linux.
- tvOS is not supported: its SDK does not provide the WebKit module used by the renderer.
- Run `swift test` on macOS. The rendering tests require a working WebKit content process.
- In Xcode, choose **Product > Build Documentation** to browse the DocC guides.
  Run `Scripts/build-docc.sh` to validate the API reference and guide examples.

## Updating KaTeX

```bash
Scripts/update-upstream.sh 0.19.1
```

- The script checks the npm registry integrity before it replaces anything, and rewrites `Upstream.json`.
- `swift test` then verifies every bundled file against `Upstream.json`.
- Check that a new version has been public for two weeks before adopting it; the script reports the publication date but does not enforce this policy.
- Set `SWIFT_KATEX_SAMPLES=<dir>` while running `swift test` to write sample PDFs for a visual check in light and dark.

## License

- Apache-2.0 for this package.
- KaTeX (`katex.min.js`, `katex.min.css`) is MIT-licensed; see `Licenses/KaTeX-LICENSE`.
- The bundled KaTeX fonts are under the SIL Open Font License 1.1, with a Reserved Font Name per family; see `Licenses/KaTeX-Fonts-OFL-1.1.txt`.
- `NOTICE` lists every bundled component. An app that ships this package should include both license texts in its acknowledgements.
