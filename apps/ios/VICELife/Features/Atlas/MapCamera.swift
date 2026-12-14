import CoreGraphics
import Foundation
import Observation

/// Plane bounds for the Leonida map, in game units.
/// x ∈ [-12000, 5000], y ∈ [-11000, 11000]; +y is north (screen up).
public enum MapPlane {
    public static let xMin: Double = -12000
    public static let xMax: Double = 5000
    public static let yMin: Double = -11000
    public static let yMax: Double = 11000

    public static let width = xMax - xMin
    public static let height = yMax - yMin
}

/// Simple 2D camera over the map plane (pan + uniform zoom).
public struct MapCamera: Equatable, Sendable {
    public var centerX: Double
    public var centerY: Double
    /// Screen points per world unit.
    public var scale: CGFloat

    public static let minScale: CGFloat = 0.012
    public static let maxScale: CGFloat = 0.9

    public init(centerX: Double = (MapPlane.xMin + MapPlane.xMax) / 2,
                centerY: Double = (MapPlane.yMin + MapPlane.yMax) / 2,
                scale: CGFloat = 0.03) {
        self.centerX = centerX
        self.centerY = centerY
        self.scale = scale
    }

    /// World → screen. +y world (north) maps to smaller screen y (up).
    public func screenPosition(x: Double, y: Double, in size: CGSize) -> CGPoint {
        CGPoint(
            x: (CGFloat(x) - CGFloat(centerX)) * scale + size.width / 2,
            y: size.height / 2 - (CGFloat(y) - CGFloat(centerY)) * scale
        )
    }

    /// Screen → world.
    public func worldPosition(at point: CGPoint, in size: CGSize) -> (x: Double, y: Double) {
        let x = Double((point.x - size.width / 2) / scale) + centerX
        let y = Double((size.height / 2 - point.y) / scale) + centerY
        return (x, y)
    }

    public mutating func clamp() {
        scale = min(max(scale, Self.minScale), Self.maxScale)
        let marginX = MapPlane.width * 0.1
        let marginY = MapPlane.height * 0.1
        centerX = min(max(centerX, MapPlane.xMin - marginX), MapPlane.xMax + marginX)
        centerY = min(max(centerY, MapPlane.yMin - marginY), MapPlane.yMax + marginY)
    }

    /// Zoom to fit the whole plane inside `size`.
    public mutating func fit(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let sx = size.width / CGFloat(MapPlane.width)
        let sy = size.height / CGFloat(MapPlane.height)
        scale = min(max(min(sx, sy) * 0.92, Self.minScale), Self.maxScale)
        centerX = (MapPlane.xMin + MapPlane.xMax) / 2
        centerY = (MapPlane.yMin + MapPlane.yMax) / 2
    }

    /// World rect currently visible in a view of `size`.
    public func worldRect(in size: CGSize) -> WorldRect {
        let topLeft = worldPosition(at: .zero, in: size)
        let bottomRight = worldPosition(at: CGPoint(x: size.width, y: size.height), in: size)
        return WorldRect(
            xMin: min(topLeft.x, bottomRight.x), yMin: min(topLeft.y, bottomRight.y),
            xMax: max(topLeft.x, bottomRight.x), yMax: max(topLeft.y, bottomRight.y))
    }
}

/// Plottable point on the Atlas.
public struct MapPoint: Identifiable, Hashable, Sendable {
    public let id: String
    public let x: Double
    public let y: Double
    public let group: String
    public let nameEn: String
    public let nameEs: String?
    public let state: ProgressState
    public let isFavorite: Bool

    public init(id: String, x: Double, y: Double, group: String,
                nameEn: String, nameEs: String?, state: ProgressState, isFavorite: Bool) {
        self.id = id
        self.x = x
        self.y = y
        self.group = group
        self.nameEn = nameEn
        self.nameEs = nameEs
        self.state = state
        self.isFavorite = isFavorite
    }

    public var displayName: String { CatalogNames.displayName(en: nameEn, es: nameEs) }
}

public extension MarkerSummary {
    var mapPoint: MapPoint {
        MapPoint(
            id: sourceId, x: x, y: y, group: group,
            nameEn: nameEn, nameEs: nameEs,
            state: ProgressState(raw: progressState), isFavorite: isFavorite)
    }
}

/// Observable model shared between the Atlas feature and its `MapRenderer`.
@MainActor
@Observable
public final class AtlasMapModel {
    public var points: [MapPoint] = []
    /// Empty set = all groups visible.
    public var activeGroups: Set<String> = []
    public var camera = MapCamera()
    public var selected: MapPoint?

    // MARK: Viewport content (Fase 4)

    /// Engine handle for viewport queries; set by `AtlasView` on appear.
    public var engine: (any ViceEngine)?
    /// Catalog polylines (`engine.lines()`), drawn as glowing routes.
    public var lines: [LineDto] = []
    /// Clusters inside the current viewport, from `engine.clustersInView`.
    public private(set) var clusters: [ClusterDto] = []
    /// Lookup of loaded points by id (cluster colour / POI resolution).
    public private(set) var pointIndex: [String: MapPoint] = [:]

    public init() {}

    public var visiblePoints: [MapPoint] {
        if activeGroups.isEmpty { return points }
        return points.filter { activeGroups.contains($0.group) }
    }

    public func toggleGroup(_ slug: String) {
        if activeGroups.contains(slug) {
            activeGroups.remove(slug)
        } else {
            activeGroups.insert(slug)
        }
    }

    public func clearFilters() {
        activeGroups.removeAll()
    }

    /// Replaces the loaded points and rebuilds the id lookup.
    public func replacePoints(_ newPoints: [MapPoint]) {
        points = newPoints
        var index: [String: MapPoint] = [:]
        index.reserveCapacity(newPoints.count)
        for point in newPoints {
            index[point.id] = point
        }
        pointIndex = index
    }

    /// Nearest point to `screenPoint` within `radius` pt, or nil.
    public func point(near screenPoint: CGPoint, in size: CGSize, radius: CGFloat = 24) -> MapPoint? {
        var best: (MapPoint, CGFloat)?
        for point in visiblePoints {
            let screen = camera.screenPosition(x: point.x, y: point.y, in: size)
            let dx = screen.x - screenPoint.x
            let dy = screen.y - screenPoint.y
            let distance = (dx * dx + dy * dy).squareRoot()
            if distance <= radius, distance < (best?.1 ?? .greatestFiniteMagnitude) {
                best = (point, distance)
            }
        }
        return best?.0
    }

    // MARK: Clusters

    /// World position of a cluster (DTO coordinates are decimetres).
    public static func clusterPosition(_ cluster: ClusterDto) -> (x: Double, y: Double) {
        (Double(cluster.eastDm) / 10.0, Double(cluster.northDm) / 10.0)
    }

    /// Point to open for a tapped cluster: its sole member, else the representative.
    public func mapPoint(forCluster cluster: ClusterDto) -> MapPoint {
        let id = cluster.memberIds.count == 1 ? cluster.memberIds[0] : cluster.representativeId
        if let known = pointIndex[id] { return known }
        let position = Self.clusterPosition(cluster)
        return MapPoint(id: id, x: position.x, y: position.y, group: "important",
                        nameEn: id, nameEs: nil, state: .pending, isFavorite: false)
    }

    /// Nearest cluster to `screenPoint` within `radius` pt, or nil.
    public func cluster(near screenPoint: CGPoint, in size: CGSize, radius: CGFloat = 26) -> ClusterDto? {
        var best: (ClusterDto, CGFloat)?
        for cluster in clusters {
            let position = Self.clusterPosition(cluster)
            let screen = camera.screenPosition(x: position.x, y: position.y, in: size)
            let dx = screen.x - screenPoint.x
            let dy = screen.y - screenPoint.y
            let distance = (dx * dx + dy * dy).squareRoot()
            if distance <= radius, distance < (best?.1 ?? .greatestFiniteMagnitude) {
                best = (cluster, distance)
            }
        }
        return best?.0
    }

    /// Zooms toward a multi-member cluster.
    public func zoomToCluster(_ cluster: ClusterDto) {
        let position = Self.clusterPosition(cluster)
        var camera = self.camera
        camera.centerX = position.x
        camera.centerY = position.y
        camera.scale = min(camera.scale * 2.6, MapCamera.maxScale)
        camera.clamp()
        self.camera = camera
    }

    private var clusterGeneration = 0

    /// Refreshes viewport clusters. Debounced ~120 ms so continuous panning
    /// coalesces into one engine query per settled viewport.
    public func refreshClusters(viewport: WorldRect, cellDm: Int64) {
        clusterGeneration += 1
        let generation = clusterGeneration
        guard let engine else {
            clusters = []
            return
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard let self, self.clusterGeneration == generation else { return }
            let eastMin = Int64((viewport.xMin * 10).rounded(.down))
            let northMin = Int64((viewport.yMin * 10).rounded(.down))
            let eastMax = Int64((viewport.xMax * 10).rounded(.up))
            let northMax = Int64((viewport.yMax * 10).rounded(.up))
            guard let rows = try? await engine.clustersInView(
                eastMin: eastMin, northMin: northMin, eastMax: eastMax, northMax: northMax,
                cellDm: cellDm) else { return }
            guard self.clusterGeneration == generation else { return }
            self.clusters = rows
        }
    }
}
