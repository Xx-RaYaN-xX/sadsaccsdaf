import CoreGraphics
import Foundation
import Observation

/// Loads and holds decoded basemap tiles for the visible viewport.
///
/// Syncs on camera changes (debounced ~50 ms): missing tiles resolve through
/// `TileCache`, `BundledTileSource` first and `ProceduralBasemapSource` as
/// fallback. Tiles outside the viewport are dropped from `images` but stay in
/// the cache for quick back-panning.
@MainActor
@Observable
public final class TileViewportModel {
    /// Decoded tiles currently eligible for drawing (visible set).
    public private(set) var images: [TileId: DecodedTile] = [:]

    private let cache = TileCache()
    private let bundled = BundledTileSource()
    private var procedural: ProceduralBasemapSource
    private var generation = 0

    public init(lines: [LineDto] = []) {
        procedural = ProceduralBasemapSource(lines: lines)
    }

    /// Replaces the polylines drawn by the procedural fallback (once loaded).
    public func updateLines(_ lines: [LineDto]) {
        procedural = ProceduralBasemapSource(lines: lines)
    }

    /// Brings `images` in line with `tiles` (the viewport tile list at the
    /// level chosen via `TileMath.zoomForSpan`).
    public func sync(tiles: [TileId]) {
        generation += 1
        let generation = self.generation

        let visible = Set(tiles)
        if !images.isEmpty {
            images = images.filter { visible.contains($0.key) }
        }

        // Centre-out order so the middle of the viewport paints first.
        var missing = tiles.filter { images[$0] == nil }
        guard !missing.isEmpty else { return }
        let centerTx = Double(tiles.map(\.tx).reduce(0, +)) / Double(max(tiles.count, 1))
        let centerTy = Double(tiles.map(\.ty).reduce(0, +)) / Double(max(tiles.count, 1))
        missing.sort { lhs, rhs in
            let l = abs(Double(lhs.tx) - centerTx) + abs(Double(lhs.ty) - centerTy)
            let r = abs(Double(rhs.tx) - centerTx) + abs(Double(rhs.ty) - centerTy)
            return l < r
        }

        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard let self, self.generation == generation else { return }
            for id in missing {
                guard self.generation == generation else { return }
                if let tile = await Self.loadTile(
                    id: id, cache: self.cache,
                    bundled: self.bundled, procedural: self.procedural) {
                    self.images[id] = tile
                }
            }
        }
    }

    /// Cache → bundled → procedural. Runs on the global executor; the main
    /// actor only publishes results (see `sync`).
    private nonisolated static func loadTile(
        id: TileId,
        cache: TileCache,
        bundled: BundledTileSource,
        procedural: ProceduralBasemapSource
    ) async -> DecodedTile? {
        if let cached = await cache.tile(id) {
            return cached
        }
        let image: CGImage?
        if let bundledImage = await bundled.tileImage(id) {
            image = bundledImage
        } else {
            image = await procedural.tileImage(id)
        }
        guard let image else { return nil }
        let tile = DecodedTile(image: image)
        await cache.insert(tile, for: id)
        return tile
    }
}
