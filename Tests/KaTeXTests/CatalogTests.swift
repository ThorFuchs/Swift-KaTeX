// SPDX-License-Identifier: Apache-2.0
import Foundation
import KaTeX
import Testing

/// The example catalogue in `Examples/Catalog`: its manifest and every formula in it.
///
/// The schema and HTML checks run on every platform. Artwork (PDF) rendering runs on
/// macOS only, so the iOS simulator job stays short.
@Suite(.serialized) struct Catalog {
    struct Manifest: Decodable {
        var schemaVersion: Int
        var engine: String
        var tiers: [String]
        var types: [Kind]
    }

    struct Kind: Decodable {
        var id: String
        var title: String
        var symbol: String
        var summary: String
        var examples: [Example]
    }

    struct Example: Decodable, Sendable, CustomTestStringConvertible {
        var file: String
        var tier: String
        var title: String
        var summary: String
        var features: [String]
        var darkSafe: Bool
        var testDescription: String { file }
    }

    static let directory = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Examples/Catalog")

    static func manifest() throws -> Manifest {
        try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: directory.appending(path: "catalog.json")))
    }

    static let examples: [Example] = (try? manifest().types.flatMap(\.examples)) ?? []

    static func source(_ example: Example) throws -> String {
        try String(contentsOf: directory.appending(path: example.file), encoding: .utf8)
    }

    @Test func manifestFollowsTheSchema() throws {
        let manifest = try Self.manifest()
        #expect(manifest.schemaVersion == 1)
        #expect(manifest.engine == "katex")
        #expect(manifest.tiers == ["simple", "advanced", "showcase"])
        #expect(!manifest.types.isEmpty)
        #expect(Set(manifest.types.map(\.id)).count == manifest.types.count, "type ids are unique")
        var listed: Set<String> = []
        for kind in manifest.types {
            #expect(!kind.title.isEmpty && !kind.symbol.isEmpty && !kind.summary.isEmpty, "\(kind.id)")
            #expect(kind.examples.map(\.tier) == manifest.tiers, "\(kind.id) has one example per tier, in order")
            for example in kind.examples {
                let name = example.file.split(separator: "/").map(String.init)
                #expect(name.count == 2 && name[0] == kind.id, "\(example.file) is in its type's folder")
                #expect(name.last?.hasPrefix("\(example.tier)-") == true && example.file.hasSuffix(".tex"), "\(example.file)")
                #expect(!example.title.isEmpty && !example.summary.isEmpty, "\(example.file)")
                #expect((2...6).contains(example.features.count), "\(example.file) lists 2 to 6 features")
                #expect(FileManager.default.fileExists(atPath: Self.directory.appending(path: example.file).path), "\(example.file) exists")
                #expect(listed.insert(example.file).inserted, "\(example.file) is listed once")
            }
        }
        var onDisk: Set<String> = []
        for case let path as String in FileManager.default.enumerator(atPath: Self.directory.path)! where path.hasSuffix(".tex") {
            onDisk.insert(path)
        }
        #expect(onDisk == listed, "every .tex file is in the manifest")
    }

    @Test(arguments: Catalog.examples) func everyExampleIsValidKaTeX(_ example: Example) throws {
        let source = try Self.source(example)
        #expect(!source.contains("$"), "a formula body has no math delimiters")
        // Strict mode: the catalogue must also be free of KaTeX's LaTeX-compatibility warnings.
        let html = try KaTeXEngine.shared.renderHTML(source, displayMode: true, options: KaTeXOptions(strict: .error))
        #expect(html.contains("katex-display"))
        #expect(!html.contains("katex-error"))
    }

    #if os(macOS)
    @MainActor @Test(arguments: Catalog.examples) func everyExampleRendersAsArtwork(_ example: Example) async throws {
        let source = try Self.source(example)
        let artwork = try await KaTeXRenderer.shared.render(source)
        #expect(artwork.size.width > 0 && artwork.size.height > 0)
        #expect(artwork.pdf.starts(with: Array("%PDF".utf8)))
    }
    #endif
}
