# Security and resource limits

Understand the renderers' safeguards and their boundaries.

## Artwork in WebKit

``KaTeXRenderer`` passes TeX to the page as a JavaScript argument, never as
executable script. The bundled page uses a restrictive Content Security
Policy, blocks HTTP and HTTPS through a WebKit content rule, and rejects
navigation away from the page.

Waiting for a renderer is limited to 60 seconds. Content-rule compilation,
page loading, JavaScript rendering and PDF creation each have a separate
30-second deadline; a timed-out render is retried once on a fresh page.
These are individual asynchronous deadlines, not a total time or a complete
CPU and memory limit.

## HTML and MathML in JavaScriptCore

``KaTeXEngine`` runs KaTeX in a JavaScriptCore context with no network,
DOM or file access, and passes TeX as a function argument. JavaScriptCore
calls have no deadline: ``KaTeXOptions/maxExpand`` and
``KaTeXRenderer/maximumSourceLength`` bound the work per formula.

## KaTeX settings

By default, KaTeX runs with `trust: false`, `maxExpand: 1000` and
`maxSize: 50`; ``KaTeXOptions`` can change each. With
``KaTeXOptions/trust`` enabled, `\href`, `\url`, `\includegraphics` and the
HTML extension commands take effect. Artwork still never loads anything from
the network, but HTML from ``KaTeXEngine/renderHTML(_:displayMode:options:)``
then contains the links, image URLs and attributes from the source. Keep
`trust` off for untrusted input.

``KaTeXRenderer/maximumSourceLength`` is 20,000 Swift characters. The
renderer's caches and the default ``MemoryArtworkStore`` limit entry count,
not total memory.

These protections aren't a general sandbox or a guarantee that arbitrary
hostile input is safe.

Swift-MD's experimental server-side KaTeX adapter runs separately in Node and
emits MathML rather than PDF. Its settings and limits differ; see the
[Swift-MD project](https://github.com/ThorFuchs/Swift-MD) for its status.
