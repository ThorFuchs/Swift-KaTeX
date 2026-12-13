# Swift-KaTeX

[![CI](https://github.com/ThorFuchs/Swift-KaTeX/actions/workflows/ci.yml/badge.svg)](https://github.com/ThorFuchs/Swift-KaTeX/actions/workflows/ci.yml)
[![Swift 6.4](https://img.shields.io/badge/Swift-6.4-orange.svg)](https://www.swift.org)
[![Platforms](https://img.shields.io/badge/platforms-macOS%2015%20%7C%20iOS%2018%20%7C%20visionOS%202%20%7C%20Linux-lightgrey.svg)](#requirements)
[![Swift Package Manager](https://img.shields.io/badge/SwiftPM-compatible-brightgreen.svg)](#installation)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

TeX mathematics for SwiftUI and document export, typeset by the bundled
[KaTeX](https://katex.org) 0.19.1 entirely on the device:

- **Vector PDF and PNG artwork** with measured, size-independent geometry and
  baseline, drawn by an offscreen WebKit view.
- **MathML and HTML** from JavaScriptCore, callable from any thread, on Apple
  platforms and on Linux.
- **SwiftUI views** for display and inline formulas, with Dynamic Type, dark
  mode and VoiceOver.
- **One set of KaTeX options** for every output, and **content-keyed,
  `Codable` artwork** for caching on disk.

## Gallery

Explore eight editable examples in the [macOS SwiftUI gallery](Examples/KaTeXGallery/README.md).
The images below are captured from its real `MathView` and `InlineMath` cards.
For notation and examples, see the [DocC mathematics guide](Sources/KaTeX/KaTeX.docc/MathNotation.md).

For a larger set of copy-ready formulas, browse the [example catalogue](Examples/Catalog/README.md):
57 examples across 19 kinds of notation, from fractions and matrices to
commutative diagrams, each in a simple, advanced and showcase version.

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
    .package(url: "https://github.com/ThorFuchs/Swift-KaTeX.git", from: "0.7.0"),
],
targets: [
    .target(name: "YourTarget", dependencies: [.product(name: "KaTeX", package: "Swift-KaTeX")]),
]
```

## Usage

### Show formulas in SwiftUI

```swift
import KaTeX
import SwiftUI

struct Formulas: View {
    var body: some View {
        VStack {
            MathView(#"\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}"#)   // display math
            MathView(#"a^2 + b^2 = c^2"#, displayMode: false, fontSize: 15) // inline layout
        }
    }
}
```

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
description, and verify VoiceOver in your app. Copying or selecting the image
doesn't guarantee TeX output.

Modifiers on a math view or an ancestor select the color, the KaTeX options
and a custom renderer. Without them, math uses the primary color,
`KaTeXOptions.default` and `KaTeXRenderer.shared`. The renderer is main-actor
isolated; retain a custom instance for as long as its views should share a
host and cache.

```swift
import KaTeX
import SwiftUI

struct FormulaGroup: View {
    @State private var renderer = KaTeXRenderer()

    var body: some View {
        VStack {
            MathView(#"a^2+b^2=c^2"#)
            MathView(#"\RR^n"#)
        }
        .mathRenderer(renderer)
        .mathColor(.blue)
        .mathOptions(KaTeXOptions(macros: [#"\RR"#: #"\mathbb{R}"#]))
    }
}
```

The color is resolved in the view's environment and baked into the artwork.
Arbitrary SwiftUI foreground styles, such as gradients, aren't inherited.

### Render artwork for export

```swift
let art = try await KaTeXRenderer.shared.render(#"\binom{n}{k}"#, displayMode: false,
                                                 fontSize: 17, color: "#1d1d1f")
art.pdf             // one-page vector PDF, drawn at 64 pt: scale it to art.size
art.size            // points at fontSize, including a small transparent margin
art.baseline        // points from the top, for inline alignment
art.baselineEm      // the same metrics in ems: widthEm, heightEm, depthEm
art.scaled(toFontSize: 24)  // same PDF, new measurements, no render
try art.png(scale: 3)       // transparent PNG, 3 pixels per point

// Many formulas, one WebKit layout round trip per group, one PDF each.
let results = try await KaTeXRenderer.shared.render(batch: [.init("a^2"), .init(#"\sqrt{b}"#)])
```

Each formula is drawn once per color and options at a 64 pt reference size and
scaled to every size requested. Colors are `#rgb`, `#rgba`, `#rrggbb`,
`#rrggbbaa`, `rgb()`/`rgba()`, `black`, `white` or `transparent`; other CSS
color names are rejected so that equal colors always share one cache key.

### MathML and HTML on any thread

```swift
let options = KaTeXOptions(macros: [#"\RR"#: #"\mathbb{R}"#])
let mathML = try KaTeXEngine.shared.mathML(#"x \in \RR"#, options: options)    // one <math> element
let html = try KaTeXEngine.shared.renderHTML(#"x \in \RR"#, options: options)  // KaTeX HTML
let css = try KaTeXEngine.stylesheet(embeddingFonts: true)                      // fonts as data: URIs
```

`KaTeXOptions` (`strict`, `maxExpand`, `maxSize`, `trust`, `macros`) is shared
by artwork, MathML and HTML, which all run the same bundled KaTeX through the
same option mapping. On the main actor, `KaTeXRenderer.shared.mathML(_:)`
returns the same MathML with caching.

### On Linux

On Linux, the package builds `KaTeXEngine`, `KaTeXOptions`, `ArtworkKey` and
`KaTeXError`, so a server or a command-line tool produces the same HTML and
MathML as the app. It uses the system's JavaScriptCore:

```sh
sudo apt-get install libjavascriptcoregtk-4.1-dev   # Debian, Ubuntu
```

Artwork (PDF and PNG), `KaTeXRenderer` and the SwiftUI views need WebKit,
CoreGraphics and SwiftUI and are available on Apple platforms only.

### Keep artwork across launches

`ArtworkKey` is a content hash of everything a formula's artwork depends on:
the TeX's SHA-256, display mode, options digest, KaTeX version, RGBA color,
reference size and layout revision. `Artwork` is `Codable`. Give the renderer
your own `ArtworkStore` to share artwork in memory and on disk across the app:

```swift
KaTeXRenderer.shared.store = myDiskStore  // uses ArtworkKey.digest as a file name
```

### Keep the renderer warm

Starting WebKit and loading KaTeX's fonts takes much longer than rendering a
formula. Keep one long-lived renderer, such as `KaTeXRenderer.shared`, call
`await renderer.prewarm()` when a document opens, and call `renderer.reset()`
under memory pressure; it empties the in-memory caches and releases the WebKit
view but keeps the `ArtworkStore`. A render that times out is tried once more
on a fresh page.

### Handle errors

A rejected formula throws `KaTeXError.parse(diagnostic)`: a `KaTeXDiagnostic`
with KaTeX's message and the line, column and UTF-16 offset of the offending
token. Invalid colors, sizes, scales and options throw
`KaTeXError.invalidOptions`. `MathView` shows the source and the reason instead
of a blank.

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
- **Nothing is loaded from the network.** In WebKit, every `http`/`https` load is blocked, and the CSP allows only the package's own script, styles and fonts. The JavaScriptCore context has no network or file access.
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

## Documentation

The DocC catalog covers the API, guides and a TeX notation reference:

- [Getting started](Sources/KaTeX/KaTeX.docc/GettingStarted.md)
- [Displaying mathematics](Sources/KaTeX/KaTeX.docc/DisplayingMath.md)
- [Rendering and exporting artwork](Sources/KaTeX/KaTeX.docc/RenderingAndExport.md)
- [Sharing rendered math across outputs](Sources/KaTeX/KaTeX.docc/SharingRenderedMath.md)
- [Errors, cancellation, and caching](Sources/KaTeX/KaTeX.docc/ErrorsAndCaching.md)
- [Security and resource limits](Sources/KaTeX/KaTeX.docc/SecurityAndLimits.md)
- [Mathematical notation](Sources/KaTeX/KaTeX.docc/MathNotation.md)

In Xcode, choose **Product > Build Documentation** to browse it.
Changes are listed in the [CHANGELOG](CHANGELOG.md).

## Related projects

Swift-KaTeX is one of a family of public Swift packages for Markdown documents
with code, math and diagrams. It and Swift-Mermaid follow the same
[engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md): the same
WebKit host, API shape, output formats and project setup.

| Package | Relationship |
| --- | --- |
| [Swift-Mermaid](https://github.com/ThorFuchs/Swift-Mermaid) | Mermaid diagrams for SwiftUI with the same design: bundled Mermaid in offscreen WebKit, producing vector PDF, SVG and PNG artwork. |
| [Swift-GFM](https://github.com/ThorFuchs/Swift-GFM) | GitHub Flavored Markdown parsing with typed ASTs, source positions and math recognition; a host renders the formulas it finds here. |
| [Swift-MD](https://github.com/ThorFuchs/Swift-MD) | Writes Markdown as HTML, EPUB, Typst, DOCX, ODT and LaTeX. It doesn't render math itself: a host renders each formula with this package and passes the result to Swift-MD's writers, as MathML for HTML and EPUB, PNG for DOCX and ODT, and PDF for Typst and LaTeX. |
| [Swift-Typst](https://github.com/ThorFuchs/Swift-Typst) | Embedded Typst for PDF generation, which can place this package's PDF or PNG artwork. |
| [Swift-Highlight](https://github.com/ThorFuchs/Swift-Highlight) | Native syntax highlighting for the code next to your formulas. |

## Requirements

- macOS 15, iOS 18 or visionOS 2, and Swift 6.4 tools.
- Linux (tested on Ubuntu 24.04 with Swift 6.4) for HTML and MathML only, with `libjavascriptcoregtk-4.1-dev` installed; see [On Linux](#on-linux).
- Tested on macOS, the iOS Simulator and Linux. The visionOS Simulator build is supported; runtime tests are pending.
- tvOS is not supported: its SDK does not provide the WebKit module used by the renderer.
- Run `swift test` on macOS for the full suite; the rendering tests require a working WebKit content process. On Linux, `swift test` runs the engine, options, key and checksum tests.
- Run `Scripts/build-docc.sh` to validate the API reference and guide examples.

## Updating KaTeX

```bash
Scripts/update-upstream.sh 0.19.1
```

- The script checks the npm registry integrity before it replaces anything, and rewrites `Upstream.json`.
- `swift test` then verifies every bundled file against `Upstream.json`.
- Check that a new version has been public for two weeks before adopting it; the script reports the publication date but does not enforce this policy.
- Then update `KaTeXConstants.katexVersion` in `Sources/KaTeX/KaTeXEngine.swift`, the version in `NOTICE` and this README, and check that the font licence and Reserved Font Names are unchanged; the script prints these steps.
- Set `SWIFT_KATEX_SAMPLES=<dir>` while running `swift test` to write sample PDFs for a visual check in light and dark.

## Contributing and security

Contributions are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md). Report security problems privately as
described in [SECURITY.md](SECURITY.md).

## License

- Apache-2.0 for this package.
- KaTeX (`katex.min.js`, `katex.min.css`) is MIT-licensed; see `Licenses/KaTeX-LICENSE`.
- The bundled KaTeX fonts are under the SIL Open Font License 1.1, with a Reserved Font Name per family; see `Licenses/KaTeX-Fonts-OFL-1.1.txt`.
- `NOTICE` lists every bundled component. An app that ships this package should include both license texts in its acknowledgements.
