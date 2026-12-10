# Changelog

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
