// SPDX-License-Identifier: Apache-2.0
#if canImport(CryptoKit)
import CryptoKit
#endif
import Foundation
@testable import KaTeX
import Testing

/// The package's own SHA-256 against reference digests (Python's hashlib).
@Suite struct SHA256Vectors {
    @Test(arguments: [
        ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        ("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
    ])
    func knownMessages(_ message: String, _ expected: String) {
        #expect(sha256Hex(Data(message.utf8)) == expected)
    }

    /// Lengths around the 55/56/64-byte padding boundaries and across several blocks.
    @Test(arguments: [
        (55, "8aa994584139d128848eeebc4e815639ba5ab6e6e39574195a63ac4f14f7c43b"),
        (56, "ad574708f75c044c9b85de64cb568ee7711ff4f36448c6242f053ba8f6cc2b63"),
        (63, "280ed3e8ff1df845b2e7dfe6ac6cee817bef20e783cc65abc41b818b4d2fe076"),
        (64, "c6ab9724ade5b6a7a1edfffb12f3aa9181351355af8fd08c919952ad211339dd"),
        (65, "788367c73c7ddf4c53f65e68cc0d943e6227ab55b0e78ba63ace822b1c6301c0"),
        (119, "3d610547d68216dedf7435a4fb6260353911f6b3fd3f18805ddb8be285d726fe"),
        (120, "1f80156a804cb7862ad113e8200e9d74499723e7c7854d5f48776d3148e09656"),
        (1000, "5097e7d587352f5097062ae679f37bda5802d9f875aba14c8cb4d1a188ada179"),
    ])
    func blockBoundaries(_ length: Int, _ expected: String) {
        let data = Data((0..<length).map { UInt8(($0 * 31 + 7) % 256) })
        #expect(sha256Hex(data) == expected)
    }

    @Test func oneMillionBytes() {
        #expect(sha256Hex(Data(repeating: UInt8(ascii: "a"), count: 1_000_000)) == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    @Test func unicodeIsHashedAsUTF8() {
        #expect(sha256Hex(Data("ä \\frac{1}{2} 😀".utf8)) == "84e3dfd1be2f8434c757c7799142babe6588d5e753c8975bb10f27ab533e9ffb")
    }

    #if canImport(CryptoKit)
    /// Every length from 0 to 300 bytes matches CryptoKit, which earlier releases used.
    @Test func matchesCryptoKit() {
        for length in 0...300 {
            let data = Data((0..<length).map { UInt8(truncatingIfNeeded: $0 &* 131 &+ length) })
            let reference = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            #expect(sha256Hex(data) == reference, "length \(length)")
        }
    }
    #endif
}
