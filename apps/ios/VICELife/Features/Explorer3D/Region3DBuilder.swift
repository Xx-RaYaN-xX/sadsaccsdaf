import RealityKit
import SwiftUI
import UIKit

/// Builds the Fase-5 3D prototype scene from catalog data.
///
/// Prototype scope (honest): flat geometry only — a dark ground plane,
/// straight box segments along `lines()` polylines, and small emissive
/// beacon spheres at marker positions. No topography is invented and no
/// terrain is implied: heights are constant. A data-driven LOD/streaming
/// design belongs to a later iteration; this builder is intentionally
/// one-shot (whole region, no streaming).
@MainActor
public enum Region3DBuilder {
    /// Representative region (Vice City area) in world units.
    public struct Region: Sendable {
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

        /// World x∈[300, 1400], y∈[600, 1700].
        public static let viceCitySample = Region(xMin: 300, yMin: 600, xMax: 1400, yMax: 1700)
    }

    /// Cap on beacon spheres so the prototype stays light.
    private static let maxBeacons = 32
    /// Route tube thickness in world units.
    private static let tubeThickness: Float = 6

    /// Root entity for the region: ground + route tubes + beacons.
    /// World (x, y) maps to RealityKit (x − cx, 0, −(y − cy)): north = −Z.
    public static func buildRoot(lines: [LineDto], beacons: [MarkerSummary], region: Region) -> Entity {
        let root = Entity()
        root.name = "region3d-root"

        root.addChild(makeGround(region: region))
        addRouteTubes(lines: lines, region: region, to: root)
        addBeacons(beacons: beacons, region: region, to: root)
        return root
    }

    /// Elevated orbit camera aimed at the region centre (origin of `root`).
    /// RealityKit virtual scenes render through `PerspectiveCameraComponent`
    /// entities; iOS 18+ `RealityViewCamera`/`CameraControls` can refine this
    /// later without touching the scene builder.
    public static func makeOrbitCamera() -> Entity {
        let camera = Entity()
        camera.name = "region3d-camera"
        camera.components.set(PerspectiveCameraComponent())
        camera.look(at: .zero, from: SIMD3<Float>(0, 900, 1150), relativeTo: nil)
        return camera
    }

    // MARK: - Scene pieces

    private static func makeGround(region: Region) -> Entity {
        let mesh = MeshResource.generatePlane(
            width: Float(region.width),
            depth: Float(region.height))
        let material = UnlitMaterial(color: UIColor(Theme.surface))
        let ground = ModelEntity(mesh: mesh, materials: [material])
        ground.name = "ground"
        return ground
    }

    private static func addRouteTubes(lines: [LineDto], region: Region, to root: Entity) {
        let material = UnlitMaterial(color: UIColor(Theme.accent).withAlphaComponent(0.85))
        let thickness = tubeThickness
        for line in lines {
            var previous: SIMD3<Float>?
            for point in line.points {
                guard region.contains(x: point.x, y: point.y) else {
                    previous = nil
                    continue
                }
                let current = worldPosition(x: point.x, y: point.y, region: region)
                if let previous {
                    let delta = current - previous
                    let length = simd_length(delta)
                    if length > 0.5 {
                        let mesh = MeshResource.generateBox(
                            width: thickness, height: thickness, depth: length)
                        let segment = ModelEntity(mesh: mesh, materials: [material])
                        let mid = (previous + current) * 0.5
                        segment.look(at: current, from: mid, relativeTo: root)
                        segment.name = "route-segment"
                        root.addChild(segment)
                    }
                }
                previous = current
            }
        }
    }

    private static func addBeacons(beacons: [MarkerSummary], region: Region, to root: Entity) {
        let inRegion = beacons
            .filter { region.contains(x: $0.x, y: $0.y) }
            .sorted { $0.sourceId < $1.sourceId }
            .prefix(maxBeacons)
        for marker in inRegion {
            let mesh = MeshResource.generateSphere(radius: 9)
            let color = GroupSlug(raw: marker.group).mapColor
            let material = UnlitMaterial(color: UIColor(color))
            let beacon = ModelEntity(mesh: mesh, materials: [material])
            var position = worldPosition(x: marker.x, y: marker.y, region: region)
            position.y = 22
            beacon.position = position
            beacon.name = "beacon"
            root.addChild(beacon)
        }
    }

    /// World (x, y) → scene position centred on the region (y up, north = −Z).
    private static func worldPosition(x: Double, y: Double, region: Region) -> SIMD3<Float> {
        SIMD3<Float>(
            Float(x - region.centerX),
            0,
            Float(-(y - region.centerY)))
    }
}

private extension Region3DBuilder.Region {
    func contains(x: Double, y: Double) -> Bool {
        x >= xMin && x <= xMax && y >= yMin && y <= yMax
    }
}
