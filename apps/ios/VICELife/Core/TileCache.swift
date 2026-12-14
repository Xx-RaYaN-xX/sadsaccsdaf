import CoreGraphics
import Foundation

/// A decoded tile bitmap handed across isolation boundaries.
/// `CGImage` is immutable; the wrapper keeps strict concurrency clean on SDKs
/// that do not mark `CGImage` as `Sendable`.
public struct DecodedTile: @unchecked Sendable {
    public let image: CGImage
    /// Approximate decoded footprint (RGBA bytes), used for LRU budgeting.
    public let byteCost: Int

    public init(image: CGImage) {
        self.image = image
        self.byteCost = max(image.width * image.height * 4, 1)
    }
}

/// LRU cache of decoded tiles with a byte budget (default ~48 MB).
/// Lookups touch recency; insertion evicts oldest-first while over budget.
public actor TileCache {
    public static let defaultBudgetBytes = 48 * 1024 * 1024

    private struct Entry {
        var tile: DecodedTile
    }

    private let budgetBytes: Int
    private var storage: [TileId: Entry] = [:]
    /// Front = least recently used, back = most recently used.
    private var lruOrder: [TileId] = []
    private var usedBytes = 0

    public init(budgetBytes: Int = TileCache.defaultBudgetBytes) {
        self.budgetBytes = budgetBytes
    }

    /// Returns the cached tile and marks it as recently used.
    public func tile(_ id: TileId) -> DecodedTile? {
        guard let entry = storage[id] else { return nil }
        touch(id)
        return entry.tile
    }

    /// Stores a decoded tile, evicting least-recently-used entries as needed.
    public func insert(_ tile: DecodedTile, for id: TileId) {
        if let existing = storage[id] {
            usedBytes -= existing.tile.byteCost
            storage[id] = Entry(tile: tile)
            usedBytes += tile.byteCost
            touch(id)
        } else {
            storage[id] = Entry(tile: tile)
            usedBytes += tile.byteCost
            lruOrder.append(id)
        }
        evictToBudget()
    }

    public func removeAll() {
        storage.removeAll()
        lruOrder.removeAll()
        usedBytes = 0
    }

    public var cost: Int { usedBytes }
    public var count: Int { storage.count }

    // MARK: - Private

    private func touch(_ id: TileId) {
        if let index = lruOrder.firstIndex(of: id) {
            lruOrder.remove(at: index)
        }
        lruOrder.append(id)
    }

    private func evictToBudget() {
        while usedBytes > budgetBytes, let oldest = lruOrder.first {
            lruOrder.removeFirst()
            if let entry = storage.removeValue(forKey: oldest) {
                usedBytes -= entry.tile.byteCost
            }
        }
    }
}
