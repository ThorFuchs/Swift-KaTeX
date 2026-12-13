# Example catalogue

The official set of KaTeX examples for Swift-KaTeX: 19 kinds of notation, each
with three formulas that grow from a starting point to a polished showcase.
Every file is one display-mode formula body for the bundled KaTeX 0.19.1, with
no `$` delimiters, ready to pass to `MathView`, `KaTeXRenderer.render(_:)` or
`KaTeXEngine.renderHTML(_:)`.

The catalogue is the single source of truth for examples of this package. The
macOS app Swift-Diagram-Gallery copies this folder at build time (it never
fetches it at runtime), and the [KaTeX Gallery](../KaTeXGallery/README.md)
example app could read it in the same way later.

## Tiers

Each type has exactly one example per tier, in this order:

- **simple**: the smallest formula that shows what the type is for, in the
  caller's colour. Copy it as a starting point.
- **advanced**: a realistic, medium-sized case using the type's important
  commands and environments.
- **showcase**: a polished formula you would put in a document: multi-line
  derivations, annotations, boxed results and colours from the shared palette.

## Colours and dark mode

Formulas are drawn in the colour the caller passes (`MathView` follows the
environment's foreground colour), so a formula without explicit colours reads
well in light and dark mode. Explicit colours use the mid-tone palette values
that read on both backgrounds: Teal `#0D9488`, Coral `#F97362`, Violet
`#8B5CF6`, Sky `#0EA5E9`, Amber `#F59E0B` and Rose `#E11D48`. Highlighted
backgrounds use the soft fills (`#EEF2FF`, `#F0FDFA`, `#FFF1EE`, `#FFFBEB`)
with an explicit dark colour for the text inside, so they also work on a dark
page. Every example is marked `darkSafe`.

## Manifest

[`catalog.json`](catalog.json) lists the types from the most common to the most
exotic:

```json
{
  "schemaVersion": 1,
  "engine": "katex",
  "tiers": ["simple", "advanced", "showcase"],
  "types": [
    {
      "id": "fractions-roots",
      "title": "Fractions and roots",
      "symbol": "divide",
      "summary": "Fractions, continued fractions and square or nth roots.",
      "examples": [
        {
          "file": "fractions-roots/simple-mixed-arithmetic.tex",
          "tier": "simple",
          "title": "Mixed arithmetic",
          "summary": "A fraction, a square root and a cube root adding up to one result.",
          "features": ["\\frac", "\\sqrt", "nth root"],
          "darkSafe": true
        }
      ]
    }
  ]
}
```

- `id` is also the folder name; files are named `<tier>-<slug>.tex`.
- `symbol` is an SF Symbols name for the type.
- `features` lists the commands and environments an example demonstrates, so
  you can find "how do I write X".
- `darkSafe` is true when the example reads well on a dark background.

## Adding or changing an example

1. Write the formula body in `<type-id>/<tier>-<slug>.tex`. Keep it original,
   in English and offline: `\href`, `\url`, `\includegraphics` and the `\html…`
   commands are not allowed, and mhchem (`\ce`, `\pu`) is not bundled.
2. Add or update its entry in `catalog.json`, keeping one example per tier.
3. Run the catalogue tests. They check the manifest, render every formula as
   HTML with `strict: .error` on every platform and as PDF artwork on macOS:

   ```sh
   swift test --filter Catalog
   ```
