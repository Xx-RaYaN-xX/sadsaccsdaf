import CoreGraphics
import Foundation

// MARK: - GTADB "day" tile pyramid
//
// Reimplemented from `crates/vice-spatial/src/tile.rs`, verified against
// `maps/tiles.py` in rolux/gtadb.org (CC BY 4.0 data; math only, no code).
//
// - World plane: square [-16384, 16384]² in world units (+y = north).
// - Levels z = 0…6, tile edge 256 px.
// - Tiles per side at z: n = 2^(z+2)  (z=0 → 4×4; z=5 → 128×128 = 1 px/unit).
// - Units per tile edge: u = 2^(13−z)  (z=0 → 8192; z=5 → 256; z=6 → 128).
// - Tile (z, tx, ty) covers:
//     x ∈ [-16384 + tx·u, +u], y ∈ [16384 − (ty+1)·u, 16384 − ty·u]
//   (ty grows south; the gtadb filename stem is "{z},{ty},{tx}" — note the
//   (z, ty, tx) order).

/// Identifies one tile of the pyramid.
public struct TileId: Hashable, Sendable {
    public var z: Int
    public var tx: Int
    public var ty: Int

    public init(z: Int, tx: Int, ty: Int) {
        self.z = z
        self.tx = tx
        self.ty = ty
    }

    /// gtadb file stem: `{z},{ty},{tx}` (ty before tx).
    public var fileStem: String {
        "\(z),\(ty),\(tx)"
    }
}

/// Axis-aligned rectangle in world units (+y = north).
public struct WorldRect: Equatable, Sendable {
    public var xMin: Double
    public var yMin: Double
    public var xMax: Double
    public var yMax: Double

    public init(xMin: Double, yMin: Double, xMax: Double, yMax: Double) {
        self.xMin = xMin
        self.yMin = yMin
        self.xMax = xMax
        self.yMax = yMax
    }

    public var width: Double { xMax - xMin }
    public var height: Double { yMax - yMin }
    public var centerX: Double { (xMin + xMax) / 2 }
    public var centerY: Double { (yMin + yMax) / 2 }

    public func contains(x: Double, y: Double) -> Bool {
        x >= xMin && x <= xMax && y >= yMin && y <= yMax
    }

    public func intersects(_ other: WorldRect) -> Bool {
        xMin < other.xMax && xMax > other.xMin && yMin < other.yMax && yMax > other.yMin
    }

    /// The whole tile plane.
    public static let plane = WorldRect(xMin: -16384, yMin: -16384, xMax: 16384, yMax: 16384)
}

/// Stateless tile math over the gta6map-plane.
public enum TileMath {
    /// Tile edge in pixels (gtadb tiles are 256 px).
    public static let tileSize: Int = 256

    /// Maximum zoom level of the pyramid (z = 6 covers 0.5 units/px).
    public static let maxZoom: Int = 6

    /// Map units covered by one tile edge at level `z`.
    public static func unitsPerTile(z: Int) -> Double {
        Double(1 << (13 - min(max(z, 0), 13)))
    }

    /// Tiles per side at level `z` (4 at z=0 … 128 at z=5, 256 at z=6).
    public static func tilesPerSide(z: Int) -> Int {
        1 << (max(z, 0) + 2)
    }

    /// World rect covered by a tile.
    public static func tileRect(_ id: TileId) -> WorldRect {
        let u = unitsPerTile(z: id.z)
        let xMin = WorldRect.plane.xMin + Double(id.tx) * u
        let yMax = WorldRect.plane.yMax - Double(id.ty) * u
        return WorldRect(xMin: xMin, yMin: yMax - u, xMax: xMin + u, yMax: yMax)
    }

    /// The tile containing a world point at level `z` (clamped to the pyramid).
    public static func tileForPoint(z: Int, x: Double, y: Double) -> TileId {
        let u = unitsPerTile(z: z)
        let n = Double(tilesPerSide(z: z))
        let tx = ((x - WorldRect.plane.xMin) / u).rounded(.down)
        let ty = ((WorldRect.plane.yMax - y) / u).rounded(.down)
        return TileId(
            z: z,
            tx: Int(min(max(tx, 0), n - 1)),
            ty: Int(min(max(ty, 0), n - 1)))
    }

    /// All tiles covering `rect` at level `z` (row-major, clipped to the pyramid).
    public static func tilesCovering(z: Int, _ rect: WorldRect) -> [TileId] {
        let u = unitsPerTile(z: z)
        let n = Double(tilesPerSide(z: z))
        let clampIndex: (Double) -> Int = { v in Int(min(max(v, 0), n - 1)) }
        let tx0 = clampIndex((rect.xMin - WorldRect.plane.xMin) / u)
        let tx1 = clampIndex((rect.xMax - WorldRect.plane.xMin) / u)
        // ty grows toward south: larger world y → smaller ty.
        let ty0 = clampIndex((WorldRect.plane.yMax - rect.yMax) / u)
        let ty1 = clampIndex((WorldRect.plane.yMax - rect.yMin) / u)
        var out: [TileId] = []
        out.reserveCapacity((tx1 - tx0 + 1) * (ty1 - ty0 + 1))
        var ty = ty0
        while ty <= ty1 {
            var tx = tx0
            while tx <= tx1 {
                out.append(TileId(z: z, tx: tx, ty: ty))
                tx += 1
            }
            ty += 1
        }
        return out
    }

    /// Best zoom level for a viewport span in world units and pixels, clamped
    /// to the pyramid. Picks the level whose units/px best fits the span.
    public static func zoomForSpan(worldSpan: Double, pixels: Double) -> Int {
        let targetMpp = max(worldSpan / max(pixels, 1), 1e-9)
        // mpp(z) = 32768 / (tilesPerSide(z) · 256) = 2^(5−z)
        let z = (5.0 - log2(targetMpp)).rounded()
        return Int(min(max(z, 0), Double(TileMath.maxZoom)))
    }
}
