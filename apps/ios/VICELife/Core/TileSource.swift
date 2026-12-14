import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UIKit

// MARK: - Tile sources
//
// Both implementations are nonisolated `async` functions and therefore run on
// the global executor (SE-0338): decoding and procedural drawing never block
// the main actor. Callers cache results through `TileCache`.

/// Provides decoded 256×256 basemap tiles for the GTADB "day" pyramid.
public protocol TileSource: Sendable {
    /// Decoded tile image, or nil when this source has no data for `id`.
    func tileImage(_ id: TileId) async -> CGImage?
}

/// Loads bundled tiles: `tiles/day/{z}/{z},{ty},{tx}.webp` from the app bundle
/// (folder `tiles/` at the bundle root). Falls back to `.jpg`/`.png` so tiles
/// copied straight from `scripts/fetch-tiles.py` output also resolve.
/// Returns nil when the tile is not bundled — the renderer then falls back to
/// `ProceduralBasemapSource`.
public struct BundledTileSource: TileSource {
    private let bundle: Bundle

    public init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    public func tileImage(_ id: TileId) async -> CGImage? {
        guard let url = Self.tileURL(in: bundle, id: id) else { return nil }
        return Self.decode(url)
    }

    /// True when at least one pyramid level is present in the bundle.
    public func hasAnyTiles() -> Bool {
        if Self.tileURL(in: bundle, id: TileId(z: 0, tx: 0, ty: 0)) != nil { return true }
        // The z=0 corner tile is sparse in gtadb; probe the pyramid centre too.
        return Self.tileURL(in: bundle, id: TileMath.tileForPoint(z: 3, x: 0, y: 0)) != nil
    }

    static func tileURL(in bundle: Bundle, id: TileId) -> URL? {
        let subdirectory = "tiles/day/\(id.z)"
        for ext in ["webp", "jpg", "png"] {
            if let url = bundle.url(forResource: id.fileStem, withExtension: ext, subdirectory: subdirectory) {
                return url
            }
        }
        return nil
    }

    private static func decode(_ url: URL) -> CGImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, options)
    }
}

/// Fallback basemap when no tiles are bundled: draws a dark stylized map into
/// a 256×256 context — sea/land split from the data extent (the bounding box
/// of `lines.json`, not invented topography), graticule every 1000 world units,
/// and the catalog polylines as glowing routes.
public struct ProceduralBasemapSource: TileSource {
    private struct Polyline: Sendable {
        var points: [SIMD2<Double>]
    }

    private let polylines: [Polyline]
    private let landRect: WorldRect

    /// - Parameter lines: catalog polylines (`engine.lines()` / lines.json).
    public init(lines: [LineDto]) {
        var built: [Polyline] = []
        built.reserveCapacity(lines.count)
        var xMin = Double.greatestFiniteMagnitude
        var yMin = Double.greatestFiniteMagnitude
        var xMax = -Double.greatestFiniteMagnitude
        var yMax = -Double.greatestFiniteMagnitude
        for line in lines {
            let pts = line.points.map { SIMD2<Double>($0.x, $0.y) }
            guard pts.count >= 2 else { continue }
            built.append(Polyline(points: pts))
            for p in pts {
                xMin = min(xMin, p.x)
                yMin = min(yMin, p.y)
                xMax = max(xMax, p.x)
                yMax = max(yMax, p.y)
            }
        }
        polylines = built
        if xMin < xMax, yMin < yMax {
            // "Land" = data extent of the route network, padded slightly.
            landRect = WorldRect(xMin: xMin - 600, yMin: yMin - 600, xMax: xMax + 600, yMax: yMax + 600)
        } else {
            landRect = .plane
        }
    }

    public func tileImage(_ id: TileId) async -> CGImage? {
        draw(id)
    }

    // MARK: - Drawing

    private func draw(_ id: TileId) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: TileMath.tileSize,
            height: TileMath.tileSize,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

        let rect = TileMath.tileRect(id)
        let u = TileMath.unitsPerTile(z: id.z)
        let size = CGFloat(TileMath.tileSize)
        // World → tile pixel (+y north → smaller pixel y).
        func px(_ x: Double) -> CGFloat { CGFloat((x - rect.xMin) / u) * size }
        func py(_ y: Double) -> CGFloat { CGFloat((rect.yMax - y) / u) * size }

        // Sea / land (Theme background & surface family).
        ctx.setFillColor(cg(Theme.background))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

        let land = CGRect(
            x: px(landRect.xMin), y: py(landRect.yMax),
            width: CGFloat(landRect.width / u) * size,
            height: CGFloat(landRect.height / u) * size)
        ctx.setFillColor(cg(Theme.surface))
        ctx.fill(land)
        ctx.setStrokeColor(cg(Theme.separator))
        ctx.setLineWidth(1)
        ctx.addPath(land)
        ctx.strokePath()

        // Graticule every 1000 world units.
        let step = 1000.0
        var grid = CGMutablePath()
        var x = (rect.xMin / step).rounded(.up) * step
        while x < rect.xMax {
            grid.move(to: CGPoint(x: px(x), y: 0))
            grid.addLine(to: CGPoint(x: px(x), y: size))
            x += step
        }
        var y = (rect.yMin / step).rounded(.up) * step
        while y < rect.yMax {
            grid.move(to: CGPoint(x: 0, y: py(y)))
            grid.addLine(to: CGPoint(x: size, y: py(y)))
            y += step
        }
        ctx.setStrokeColor(cg(Theme.separator))
        ctx.setLineWidth(1)
        ctx.addPath(grid)
        ctx.strokePath()

        // Glowing routes: wide soft underlay + crisp core (Theme accent).
        let routePath = CGMutablePath()
        for line in polylines {
            var previous: SIMD2<Double>?
            for point in line.points {
                if let prev = previous {
                    let seg = WorldRect(
                        xMin: min(prev.x, point.x), yMin: min(prev.y, point.y),
                        xMax: max(prev.x, point.x), yMax: max(prev.y, point.y))
                    if seg.intersects(rect) {
                        routePath.move(to: CGPoint(x: px(prev.x), y: py(prev.y)))
                        routePath.addLine(to: CGPoint(x: px(point.x), y: py(point.y)))
                    }
                }
                previous = point
            }
        }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(cg(Theme.accent))
        ctx.setAlpha(0.22)
        ctx.setLineWidth(7)
        ctx.addPath(routePath)
        ctx.strokePath()
        ctx.setAlpha(0.55)
        ctx.setLineWidth(2.5)
        ctx.addPath(routePath)
        ctx.strokePath()
        ctx.setAlpha(1)

        return ctx.makeImage()
    }

    /// SwiftUI `Color` → `CGColor` (Theme keeps the single source of truth).
    private func cg(_ color: Color) -> CGColor {
        UIColor(color).cgColor
    }
}
