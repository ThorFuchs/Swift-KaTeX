# ``KaTeX``

Display TeX mathematics in SwiftUI and export it as vector PDF and PNG artwork, MathML or HTML.

## Overview

Swift-KaTeX bundles KaTeX and renders formulas locally: artwork with WebKit,
HTML and MathML with JavaScriptCore. Use ``MathView`` to show a formula,
``InlineMath`` for an interpolated formula in a text paragraph,
``KaTeXRenderer`` to obtain ``Artwork`` for a custom export or display flow,
and ``KaTeXEngine`` for HTML and MathML on any thread. One ``KaTeXOptions``
value configures every output, and ``ArtworkKey`` with an ``ArtworkStore``
lets an app keep rendered formulas across launches.

```swift
import KaTeX

MathView(#"\int_0^1 x^2\,dx = \frac{1}{3}"#)
```

## Topics

### Guides

- <doc:GettingStarted>
- <doc:DisplayingMath>
- <doc:RenderingAndExport>
- <doc:ErrorsAndCaching>
- <doc:SharingRenderedMath>
- <doc:SecurityAndLimits>

### Learn mathematical notation

- <doc:MathNotation>
- <doc:MathQuickReference>
- <doc:MathSourceAndGroups>
- <doc:MathFractionsAndRoots>
- <doc:MathSymbolsAndAccents>
- <doc:MathOperatorsAndLimits>
- <doc:MathMatricesAndEquations>
- <doc:MathSpacingAndStyle>
- <doc:MathCompatibility>
- <doc:MathGallery>

### Display and rendering

- ``MathView``
- ``InlineMath``
- ``SwiftUICore/View/mathRenderer(_:)``
- ``SwiftUICore/View/mathColor(_:)``
- ``SwiftUICore/View/mathOptions(_:)``
- ``KaTeXRenderer``
- ``Artwork``
- ``KaTeXError``
- ``KaTeXDiagnostic``

### Options, keys and storage

- ``KaTeXOptions``
- ``ArtworkKey``
- ``ArtworkStore``
- ``MemoryArtworkStore``

### HTML and MathML on any thread

- ``KaTeXEngine``
- ``KaTeXFont``
