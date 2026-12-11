# Errors, cancellation, and caching

Handle failed formulas and understand renderer reuse.

## Handle errors

``KaTeXRenderer/render(_:displayMode:fontSize:color:options:)`` throws
``KaTeXError`` for invalid or overlong input, invalid arguments and engine
failures. Cancellation is reported separately as `CancellationError`.

```swift
import KaTeX

@MainActor
func inspectFormula(_ source: String) async {
    do {
        let artwork = try await KaTeXRenderer.shared.render(source)
        _ = artwork.pdf
    } catch is CancellationError {
        // The caller no longer needs the result.
    } catch KaTeXError.tooLong {
        // Ask for shorter source.
    } catch KaTeXError.parse(let diagnostic) {
        // diagnostic.line, .column and .utf16Offset locate the offending token.
        print("KaTeX rejected the formula: \(diagnostic)")
    } catch KaTeXError.invalidOptions(let reason) {
        // Fix the color, font size or KaTeXOptions.
        print("Invalid argument: \(reason)")
    } catch {
        print("Rendering failed: \(error)")
    }
}
```

An in-flight WebKit operation can take until it finishes or times out before
cancellation is observed. Engine error messages are diagnostic text, not
stable error codes.

## Use the cache

Each renderer draws a formula once per color and ``KaTeXOptions`` at
``KaTeXRenderer/referenceFontSize`` and scales that artwork to every point
size, so a size change never renders again. The reference artwork goes to the
renderer's ``KaTeXRenderer/store``; requests and parse errors are also cached
in memory. Caches may evict entries; engine failures aren't cached.
``KaTeXRenderer/cached(_:displayMode:fontSize:color:options:)`` checks the
in-memory request cache without rendering. A `nil` result means no matching
entry is available. Calling `render` directly is normally sufficient because
it checks every cache.

To keep artwork across launches, see <doc:SharingRenderedMath>.

## Locate a parse error

``KaTeXError/parse(_:)`` carries a ``KaTeXDiagnostic`` with KaTeX's message
and, when KaTeX reports one, the position of the offending token: a 1-based
line and column and a zero-based offset, all in UTF-16 code units like
`NSRange`. Convert the offset with `String.Index(utf16Offset:in:)` to
highlight the source in an editor.

## Keep one renderer

Starting WebKit, loading KaTeX's fonts and creating the JavaScriptCore context
takes much longer than rendering a formula. Keep one long-lived renderer, such
as ``KaTeXRenderer/shared``, and call ``KaTeXRenderer/prewarm()`` early, for
example when a document opens. When the system reports memory pressure, call
``KaTeXRenderer/reset()``: it empties the in-memory caches and releases the
WebKit view once the renderer is idle, but keeps the ``KaTeXRenderer/store``.
