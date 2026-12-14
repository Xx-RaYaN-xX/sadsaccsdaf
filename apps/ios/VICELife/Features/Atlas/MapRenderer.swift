import SwiftUI

// MARK: - Renderer seam
//
// The Atlas draws through `MapRenderer`. Fase 4 ships `CanvasMapRenderer`
// (SwiftUI Canvas over the tile pipeline in Core: TileMath/TileSource/TileCache).
//
// The Metal upgrade swaps in `MetalTileMapRenderer` by changing
// `ActiveMapRenderer` below — no feature code changes required. The Metal
// backend reuses the same pipeline: `TileMath` for the pyramid,
// `TileSource`/`TileCache` for decoded tiles (uploaded to `MTLTexture`
// instead of drawn via `GraphicsContext`), and `AtlasMapModel` for viewport
// clusters, lines and tap semantics.

/// Contract for a map drawing backend over `AtlasMapModel`.
public protocol MapRenderer: View {
    @MainActor
    init(model: AtlasMapModel)
}

/// Concrete renderer today: tile basemap + lines + clusters, 2D Canvas.
public struct CanvasMapRenderer: MapRenderer {
    private let model: AtlasMapModel

    @MainActor
    public init(model: AtlasMapModel) {
        self.model = model
    }

    public var body: some View {
        TileMapLayer(model: model)
    }
}

/// Swap point for the Metal upgrade.
public typealias ActiveMapRenderer = CanvasMapRenderer
