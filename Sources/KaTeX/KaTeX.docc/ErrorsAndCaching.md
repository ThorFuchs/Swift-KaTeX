# Errors, cancellation, and caching

Handle failed formulas and understand renderer reuse.

## Handle errors

``KaTeXRenderer/render(_:displayMode:fontSize:color:options:)`` throws
``KaTeXError`` for invalid or overlong input and engine failures. Cancellation
is reported separately as `CancellationError`.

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
    } catch KaTeXError.parse(let message, let position) {
        print("KaTeX rejected the formula at \(position ?? 0): \(message)")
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

``KaTeXError/parse(_:position:)`` carries KaTeX's message and, when KaTeX
reports one, the zero-based offset of the offending token in UTF-16 code
units. Convert it with `String.Index(utf16Offset:in:)` to highlight the
source in an editor.
