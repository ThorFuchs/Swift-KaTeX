# Changelog

## Unreleased

### Added

- An example catalogue in `Examples/Catalog`: 57 original formulas across 19
  kinds of notation, each with a simple, advanced and showcase version, listed
  in `catalog.json` for the Swift-Diagram-Gallery app. `CatalogTests` checks the
  manifest and renders every formula (HTML on every platform, PDF on macOS).

## 0.7.0 (2026-12-13)

### Breaking changes

- The package now requires macOS 15, iOS 18 and visionOS 2 or later, the
  platform floor shared by every package in the engine portfolio.

## 0.6.0 (2026-12-12)

### Added

- Linux support for the platform-independent part of the package:
  `KaTeXEngine` (HTML, MathML, stylesheet and fonts), `KaTeXOptions`,
  `ArtworkKey` and `KaTeXError`. On Linux the engine uses the system's
  JavaScriptCore (`libjavascriptcoregtk-4.1-dev`) with the same bundled
  scripts. Artwork, `KaTeXRenderer` and the SwiftUI views remain Apple-only.
- `KaTeXEngine.katexVersion` and `KaTeXEngine.maximumSourceLength`, available
  on every platform; the renderer's constants have the same values.
- A Linux CI job that builds and tests the package with Swift 6.4.

### Changed

- `KaTeXEngine` uses JavaScriptCore's C API, which Apple platforms and Linux
  share, instead of `JSContext`. Output is unchanged.
- Keys and option digests use the package's own SHA-256 instead of CryptoKit.
  The digests are identical; a test compares both on Apple platforms.
- `ArtworkStore` and `MemoryArtworkStore` moved to their own source file.

## 0.5.0 (2026-12-11)

Aligns Swift-KaTeX with Swift-Mermaid under a shared
[engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md).

### Breaking

- `KaTeXError.parse` carries a `KaTeXDiagnostic` instead of a message and a
  position: `parse(KaTeXDiagnostic)`. The diagnostic has `message`, the 1-based
  `line` and `column` and the zero-based `utf16Offset` of the offending token,
  all in UTF-16 code units. Patterns such as
  `catch KaTeXError.parse(let message, let position)` become
  `catch KaTeXError.parse(let diagnostic)` with `diagnostic.message` and
  `diagnostic.utf16Offset`. `KaTeXDiagnostic` is `ExpressibleByStringLiteral`.
- New case `KaTeXError.invalidOptions(String)` for invalid arguments: an
  unsupported color, a font size or PNG scale that isn't finite and positive,
  an image over `Artwork.maximumPixelCount`, and invalid `KaTeXOptions`. These
  were `KaTeXError.engine` before. Exhaustive `switch` statements need a new branch.

### Added

- `KaTeXRenderer.prewarm()` loads WebKit, the page, KaTeX's fonts and the
  JavaScriptCore context ahead of the first formula; `reset()` empties the
  in-memory caches and releases the WebKit view, keeping the store.
- `KaTeXRenderer.engineVersion`, `Artwork.engineVersion` (encoded with the
  artwork; empty when decoding data from 0.4.0) and `ArtworkKey.engineVersion`.
- `Documentation/ENGINE-PACKAGE-CONTRACT.md`, shared with Swift-Mermaid, and a
  test that keeps `WebRenderHost.swift` identical to the shared host.
- `CITATION.cff`, `SUPPORT.md`, `RELEASING.md`, `.editorconfig`, `.spi.yml` for
  hosted documentation, `CODEOWNERS` and Dependabot for GitHub Actions.

### Changed

- `WebRenderHost.swift` is the shared host, which adds multi-operation sessions
  and unloading when idle.
- `MathView` shows the diagnostic's position with the reason.
- CI pins its actions, runs release tests and the benchmark on every build,
  builds for the visionOS Simulator, and checks scripts on Linux.
- The README's related projects list the companion packages.
- Output is unchanged: `ArtworkKey.currentRevision` stays 2.

## 0.4.0

### Added

- `KaTeXOptions` (`strict`, `maxExpand`, `maxSize`, `trust`, `macros`), taken by
  `render`, `cached`, `mathML` and the new string APIs, and by views through
  `.mathOptions(_:)`. The defaults equal the settings of earlier releases.
- `KaTeXEngine`: `renderHTML` and `mathML` in one long-lived, lock-guarded
  JavaScriptCore context, callable from any thread, without WebKit. It runs
  the same `katex.min.js` and option mapping (`render.js`) as the artwork renderer.
- `KaTeXEngine.stylesheet(embeddingFonts:)`, `stylesheetURL`,
  `fontsDirectoryURL` and `fonts` (`KaTeXFont`) for HTML hosts.
- `KaTeXRenderer.renderHTML` (nonisolated) and `KaTeXRenderer.engine`.
- `ArtworkKey`: SHA-256 of the TeX, display mode, options digest, KaTeX
  version, RGBA color, reference size and layout revision, with a `digest`
  usable as a file name. `KaTeXRenderer.artworkKey(_:displayMode:color:options:)`.
- `ArtworkStore` and `MemoryArtworkStore`; `KaTeXRenderer(store:engine:)` and
  the settable `KaTeXRenderer.store`.
- `Artwork` is `Codable` and has a public `init(pdf:size:baseline:fontSize:)`.
- Size-independent metrics: `Artwork.fontSize`, `widthEm`, `heightEm`,
  `baselineEm`, `depthEm`, `marginEm` and `scaled(toFontSize:)`.
- `KaTeXRenderer.render(batch:)` and `KaTeXRenderer.Request`.
- `Licenses/KaTeX-Fonts-OFL-1.1.txt` and a complete `NOTICE`.
- An opt-in benchmark (`SWIFT_KATEX_BENCHMARK=1`).
- Community files: `CODE_OF_CONDUCT.md` (Contributor Covenant 2.1),
  `CONTRIBUTING.md`, `SECURITY.md`, issue forms and a pull request template.

### Changed

- Formulas are drawn once at `KaTeXRenderer.referenceFontSize` (64 pt) and
  scaled to the requested size, so a size change no longer renders again.
- Metrics are no longer rounded up to whole points. Artwork has a transparent
  margin of `Artwork.marginEm` on each side instead, so sizes and baselines
  differ slightly from 0.3.0.
- `mathML` runs in JavaScriptCore off the main actor instead of WebKit.
- README reorganized (badges, usage by task, documentation links); DocC topic
  pages for `KaTeXOptions`, `ArtworkKey` and `KaTeXEngine`; the security guide
  covers JavaScriptCore and configurable `trust`.

### Breaking

- `Artwork.pdf` is always the reference-size drawing (64 pt), shared by every
  size. Its media box no longer equals `Artwork.size`: embed or draw the PDF
  scaled to `size` (a Typst `image(width:)`, a LaTeX `\includegraphics[width=]`,
  or a CoreGraphics transform). `png(scale:)` and the SwiftUI views already do.

- `KaTeXError.parse` carries a position: `parse(String, position: Int?)`.
  Patterns such as `catch KaTeXError.parse(let message)` become
  `catch KaTeXError.parse(let message, _)`.
- Colors must be `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()`/`rgba()`,
  `black`, `white` or `transparent`. Other CSS colors fail with
  `KaTeXError.engine`. Colors from `MathView`, `InlineMath` and `Color` are unaffected.

## 0.3.0

- Add `KaTeXRenderer.mathML(_:displayMode:)`, which returns KaTeX's MathML as one well-formed `math` element, cached like artwork.
- Add `Artwork.png(scale:)`, which rasterizes the artwork to a transparent sRGB PNG with resolution metadata that keeps its size in points.

## 0.2.1 (2026-11-18)

- Add a runnable SwiftUI formula gallery, source examples, and reproducible screenshots.
- Add a task-oriented DocC guide to KaTeX notation, with upstream references and executable examples.

## 0.2.0 (2026-11-18)

- Add `InlineMath` for interpolating one image-based formula into a wrapping SwiftUI `Text` paragraph, with a source fallback and accessibility label.
- Add optional renderer and color injection for math view hierarchies.
- Scale the default math size with Dynamic Type while preserving explicit point sizes.
- Align inline formulas with adjacent views using their measured baseline.
- Add DocC API documentation, guides, and automated documentation checks.
- Wait for the iOS simulator to finish booting before starting CI tests.

## 0.1.1 (2026-11-17)

- Avoid stale artwork when a view's inputs change and honor cancellation before rendering cached or queued requests.
- Use unambiguous cache keys, reject invalid font sizes, and reset the previous CSS color before each render.
- Bound queue waits, content-rule compilation, page loading, JavaScript rendering, and PDF creation; recover the host after a rendering or PDF timeout.
- Allow additional startup time for WebKit on slower iOS simulators.
- Document installation, platform limits, and the distinct Swift-MD server-side adapter.
- Add macOS and iOS Simulator test jobs for GitHub Actions.

## 0.1.0 (2026-11-16)

- First version: `KaTeXRenderer` renders to vector PDF artwork in one shared offscreen WKWebView; `MathView` shows it in SwiftUI with light and dark, scale-to-fit, Show/Copy Source and VoiceOver.
- Bundles katex 0.19.1 (npm `sha512-jG8uKntjSEcm2EpQOh0XturpPuuC9r3Sq5HLHdsFdWZT27E672SF19QEi+of0/YeOy15lDgRhKvr5614uRrEfA==`).
