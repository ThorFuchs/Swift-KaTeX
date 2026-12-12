# Contributing to Swift-KaTeX

Thank you for helping. This guide covers how to report problems, propose
changes and get a pull request merged.

By taking part, you agree to the [Code of Conduct](CODE_OF_CONDUCT.md). Report
security problems privately as described in [SECURITY.md](SECURITY.md), never
in a public issue.

## Reporting bugs and requesting features

Open an [issue](https://github.com/ThorFuchs/Swift-KaTeX/issues/new/choose)
with the matching template. For a rendering problem, include the TeX source,
the display mode, the options, and the platform and version. Check first
whether KaTeX itself supports the command: see the
[supported functions](https://katex.org/docs/supported.html). Unsupported
commands are upstream features, not bugs in this package.

## Development setup

You need macOS with Xcode 27.2 or later (Swift 6.4). The rendering tests need
a working WebKit content process, so they run only on Apple platforms.

On Linux (Swift 6.4 and `libjavascriptcoregtk-4.1-dev`), `swift build` and
`swift test` cover the platform-independent part: `KaTeXEngine`,
`KaTeXOptions`, `ArtworkKey`, `KaTeXError` and the SHA-256 used for keys.
`Package.swift` leaves the Apple-only source files out on Linux; add a new
file that needs WebKit, CoreGraphics or SwiftUI to its `appleOnlySources`
list, and keep Apple-only tests inside `#if canImport(WebKit)`.
`WebRenderHost.swift` stays byte-identical to the shared host, so don't add
platform conditions to it.

```sh
swift build
swift test
swift test --package-path Examples/KaTeXGallery
Scripts/build-docc.sh
```

`Scripts/build-docc.sh` checks that every public symbol is documented,
type-checks the guide examples and builds the DocC archive with warnings as
errors. CI runs the same steps on macOS, release tests and the benchmark, the
tests on the iOS Simulator and a visionOS build, a Linux job that builds and
tests the package with Swift 6.4, and a Linux job that checks the scripts with
`shellcheck` and the page script and manifests.

## Making a change

- Keep pull requests focused on one change, and explain why it's needed.
- Add or update tests for every behavior change.
- Document every public symbol with a `///` comment, and update the DocC
  guides, the README and `CHANGELOG.md` when behavior changes.
- Keep the public API source-compatible where possible. Call out any breaking
  change in the pull request and under "Breaking" in the changelog.
- Follow the style of the surrounding code. New files start with the
  `// SPDX-License-Identifier: Apache-2.0` header.
- Follow the [engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md)
  shared with Swift-Mermaid. `WebRenderHost.swift` is the shared host: change
  it in both packages together and update the checksum in the contract.
- Keep files in the style of [`.editorconfig`](.editorconfig).
- Don't edit the files in `Sources/KaTeX/Resources/katex` by hand. Update
  KaTeX with `Scripts/update-upstream.sh`, as described in the README.

## Licensing

Swift-KaTeX is licensed under the [Apache License 2.0](LICENSE). Under its
section 5, contributions you submit are licensed under the same terms. Don't
contribute code or assets you aren't entitled to license that way, and add any
third-party component to `NOTICE` and `Licenses/`.
