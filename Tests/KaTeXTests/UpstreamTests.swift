import CryptoKit
import Foundation
@testable import KaTeX
import Testing

/// The bundled files are exactly the ones recorded in Upstream.json, at the version the code names.
@Suite struct Upstream {
    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func bundledFilesMatchTheManifest() throws {
        let manifest = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: Self.root.appending(path: "Upstream.json"))) as? [String: Any])
        #expect(manifest["version"] as? String == KaTeXRenderer.katexVersion)
        let files = try #require(manifest["files"] as? [String: String])
        let dir = Self.root.appending(path: "Sources/KaTeX/Resources/katex")
        var onDisk: Set<String> = []
        for case let path as String in FileManager.default.enumerator(atPath: dir.path)! {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: dir.appending(path: path).path, isDirectory: &isDirectory), !isDirectory.boolValue { onDisk.insert(path) }
        }
        #expect(onDisk == Set(files.keys))
        for (path, sha) in files {
            let digest = SHA256.hash(data: try Data(contentsOf: dir.appending(path: path))).map { String(format: "%02x", $0) }.joined()
            #expect(digest == sha, "\(path)")
        }
    }

    /// The WebKit host is the shared file recorded in the engine package contract.
    @Test func sharedHostMatchesTheContract() throws {
        let contract = try String(contentsOf: Self.root.appending(path: "Documentation/ENGINE-PACKAGE-CONTRACT.md"), encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: "`WebRenderHost.swift` SHA-256: `([0-9a-f]{64})`")
        let match = try #require(pattern.firstMatch(in: contract, range: NSRange(contract.startIndex..., in: contract)))
        let recorded = String(contract[Range(match.range(at: 1), in: contract)!])
        let host = try Data(contentsOf: Self.root.appending(path: "Sources/KaTeX/WebRenderHost.swift"))
        let digest = SHA256.hash(data: host).map { String(format: "%02x", $0) }.joined()
        #expect(digest == recorded, "WebRenderHost.swift differs from the shared host; change it in every engine package and update the contract")
    }

    @Test func everyBundledComponentIsLicensed() throws {
        let notice = try String(contentsOf: Self.root.appending(path: "NOTICE"), encoding: .utf8)
        let ofl = try String(contentsOf: Self.root.appending(path: "Licenses/KaTeX-Fonts-OFL-1.1.txt"), encoding: .utf8)
        let mit = try String(contentsOf: Self.root.appending(path: "Licenses/KaTeX-LICENSE"), encoding: .utf8)
        #expect(mit.contains("MIT License") && notice.contains("KaTeX \(KaTeXRenderer.katexVersion)"))
        #expect(ofl.contains("SIL OPEN FONT LICENSE") && ofl.contains("Version 1.1"))
        let families = Set(KaTeXEngine.fonts.map(\.family))
        #expect(families.count == 12)
        for family in families {
            #expect(notice.contains(family) && ofl.contains(family), "Reserved Font Name \(family)")
        }
    }
}
