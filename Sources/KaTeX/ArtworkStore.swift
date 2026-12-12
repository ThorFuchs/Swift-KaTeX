// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Storage for reference artwork, shared by renderers and by the app.
///
/// A renderer asks its store before it draws a formula and saves each new
/// artwork it draws. The artwork stored is at ``KaTeXRenderer/referenceFontSize``;
/// the renderer scales it to the requested size. Parse errors aren't stored.
///
/// Implementations may evict entries at any time and must be safe to call
/// from any task. A disk store can encode ``Artwork`` with `Codable` and use
/// ``ArtworkKey/digest`` as a file name.
public protocol ArtworkStore: Sendable {
    /// Returns stored artwork, or `nil` if there is none.
    ///
    /// - Parameter key: The artwork's key.
    func artwork(for key: ArtworkKey) async -> Artwork?

    /// Saves artwork, replacing any entry for the key.
    ///
    /// - Parameters:
    ///   - artwork: Reference artwork from the renderer.
    ///   - key: The artwork's key.
    func store(_ artwork: Artwork, for key: ArtworkKey) async
}

/// A bounded in-memory ``ArtworkStore``, the default for new renderers.
public final class MemoryArtworkStore: ArtworkStore, @unchecked Sendable {
    private final class CacheKey: NSObject {
        let value: ArtworkKey
        init(_ value: ArtworkKey) { self.value = value }
        override var hash: Int { value.hashValue }
        override func isEqual(_ object: Any?) -> Bool { (object as? CacheKey)?.value == value }
    }
    /// NSCache is thread-safe.
    private let cache = NSCache<CacheKey, Artwork>()

    /// Creates an empty store.
    ///
    /// - Parameter countLimit: The number of entries kept before eviction starts.
    public init(countLimit: Int = 4_000) {
        cache.countLimit = countLimit
    }

    /// Returns stored artwork, or `nil` if there is none.
    ///
    /// - Parameter key: The artwork's key.
    public func artwork(for key: ArtworkKey) async -> Artwork? {
        cache.object(forKey: CacheKey(key))
    }

    /// Saves artwork, replacing any entry for the key.
    ///
    /// - Parameters:
    ///   - artwork: Reference artwork from the renderer.
    ///   - key: The artwork's key.
    public func store(_ artwork: Artwork, for key: ArtworkKey) async {
        cache.setObject(artwork, forKey: CacheKey(key))
    }
}
