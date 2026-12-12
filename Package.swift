// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

#if os(Linux)
// Linux builds the platform-independent part of the library: KaTeXOptions,
// ArtworkKey, KaTeXError and KaTeXEngine (HTML and MathML through the system's
// JavaScriptCore). Artwork, the renderer and the SwiftUI views need WebKit,
// CoreGraphics and SwiftUI, so their files are left out here.
let appleOnlySources = [
    "Artwork.swift", "ArtworkStore.swift", "InlineMath.swift", "KaTeXRenderer.swift",
    "MathEnvironment.swift", "MathView.swift", "WebRenderHost.swift", "Resources/render.html",
]
let platformTargets: [Target] = [
    .systemLibrary(name: "CJavaScriptCore", pkgConfig: "javascriptcoregtk-4.1",
                   providers: [.apt(["libjavascriptcoregtk-4.1-dev"])]),
]
let platformDependencies: [Target.Dependency] = ["CJavaScriptCore"]
let pageResources: [Resource] = []
#else
let appleOnlySources: [String] = []
let platformTargets: [Target] = []
let platformDependencies: [Target.Dependency] = []
let pageResources: [Resource] = [.copy("Resources/render.html")]
#endif

let package = Package(
    name: "Swift-KaTeX",
    platforms: [.macOS(.v14), .iOS(.v17), .visionOS(.v1)],
    products: [
        .library(name: "KaTeX", targets: ["KaTeX"]),
    ],
    targets: platformTargets + [
        .target(name: "KaTeX", dependencies: platformDependencies, exclude: appleOnlySources,
                resources: pageResources + [.copy("Resources/render.js"), .copy("Resources/katex")]),
        .testTarget(name: "KaTeXTests", dependencies: ["KaTeX"]),
    ],
    swiftLanguageModes: [.v6]
)
