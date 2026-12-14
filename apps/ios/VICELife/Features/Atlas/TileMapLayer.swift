import SwiftUI

/// 2D tile map layer: basemap tiles (or procedural fallback) → lines → markers.
///
/// Markers come from `engine.clustersInView` (cell sized to ~48 pt on screen),
/// so only viewport clusters are drawn and the layer stays at 60 fps with the
/// full catalog loaded. Tap a multi-member cluster to zoom in; a singular
/// cluster opens the POI sheet.
struct TileMapLayer: View {
    @Bindable var model: AtlasMapModel
    @State private var tileViewport = TileViewportModel()
    @State private var panStartCamera: MapCamera?
    @State private var magnifyStartCamera: MapCamera?
    @State private var didFit = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Canvas { context, canvasSize in
                drawTiles(&context, size: canvasSize)
                drawLines(&context, size: canvasSize)
                drawMarkers(&context, size: canvasSize)
            }
            .background(Theme.background)
            .contentShape(Rectangle())
            .gesture(panGesture)
            .simultaneousGesture(magnifyGesture)
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        handleTap(value.location, in: size)
                    }
            )
            .onAppear {
                tileViewport.updateLines(model.lines)
                if !didFit {
                    model.camera.fit(to: size)
                    didFit = true
                }
                syncViewport(size: size)
            }
            .onChange(of: model.camera) { _, _ in
                syncViewport(size: size)
            }
            .onChange(of: model.lines) { _, lines in
                tileViewport.updateLines(lines)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: Viewport sync

    private func syncViewport(size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let rect = model.camera.worldRect(in: size)
        let level = TileMath.zoomForSpan(worldSpan: rect.width, pixels: Double(size.width))
        tileViewport.sync(tiles: TileMath.tilesCovering(z: level, rect))

        // Cluster cell ≈ 48 pt on screen (spec: cellDm scaled by zoom,
        // floor 200 dm = 20 world units). 1 world unit = 10 dm.
        let cellDm = max(200, Int64((48.0 / Double(model.camera.scale)) * 10.0))
        model.refreshClusters(viewport: rect, cellDm: cellDm)
    }

    // MARK: Gestures

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if panStartCamera == nil {
                    panStartCamera = model.camera
                }
                guard let start = panStartCamera else { return }
                var camera = start
                camera.centerX -= Double(value.translation.width / camera.scale)
                camera.centerY += Double(value.translation.height / camera.scale)
                camera.clamp()
                model.camera = camera
            }
            .onEnded { _ in
                panStartCamera = nil
            }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if magnifyStartCamera == nil {
                    magnifyStartCamera = model.camera
                }
                guard let start = magnifyStartCamera else { return }
                var camera = start
                camera.scale = start.scale * value.magnification
                camera.clamp()
                model.camera = camera
            }
            .onEnded { _ in
                magnifyStartCamera = nil
            }
    }

    private func handleTap(_ location: CGPoint, in size: CGSize) {
        if let cluster = model.cluster(near: location, in: size) {
            if cluster.memberIds.count > 1 {
                model.zoomToCluster(cluster)
            } else {
                model.selected = model.mapPoint(forCluster: cluster)
            }
            return
        }
        if let hit = model.point(near: location, in: size) {
            model.selected = hit
        }
    }

    // MARK: Drawing (tiles → lines → markers)

    private func drawTiles(_ context: inout GraphicsContext, size: CGSize) {
        for (id, tile) in tileViewport.images {
            let rect = TileMath.tileRect(id)
            let topLeft = model.camera.screenPosition(x: rect.xMin, y: rect.yMax, in: size)
            let bottomRight = model.camera.screenPosition(x: rect.xMax, y: rect.yMin, in: size)
            let drawRect = CGRect(
                x: topLeft.x, y: topLeft.y,
                width: bottomRight.x - topLeft.x,
                height: bottomRight.y - topLeft.y)
            context.draw(Image(decorative: tile.image, scale: 1), in: drawRect)
        }
    }

    /// Catalog polylines as glowing routes (double stroke: soft + crisp).
    private func drawLines(_ context: inout GraphicsContext, size: CGSize) {
        for line in model.lines {
            guard line.points.count >= 2 else { continue }
            var path = Path()
            for (index, point) in line.points.enumerated() {
                let screen = model.camera.screenPosition(x: point.x, y: point.y, in: size)
                if index == 0 {
                    path.move(to: screen)
                } else {
                    path.addLine(to: screen)
                }
            }
            let soft = StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
            let crisp = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            context.stroke(path, with: .color(Theme.accent.opacity(0.18)), style: soft)
            context.stroke(path, with: .color(Theme.accent.opacity(0.8)), style: crisp)
        }
    }

    /// Viewport clusters from the engine; falls back to raw points while the
    /// first cluster query is in flight or if the engine has none.
    private func drawMarkers(_ context: inout GraphicsContext, size: CGSize) {
        if !model.clusters.isEmpty {
            drawClusters(&context, size: size)
        } else {
            drawIndividual(&context, points: model.visiblePoints, size: size)
        }
    }

    private func drawClusters(_ context: inout GraphicsContext, size: CGSize) {
        for cluster in model.clusters {
            let point = model.mapPoint(forCluster: cluster)
            if !model.activeGroups.isEmpty, !model.activeGroups.contains(point.group) {
                continue
            }
            let position = AtlasMapModel.clusterPosition(cluster)
            let screen = model.camera.screenPosition(x: position.x, y: position.y, in: size)
            guard screen.x > -40, screen.x < size.width + 40,
                  screen.y > -40, screen.y < size.height + 40 else { continue }

            let color = GroupSlug(raw: point.group).mapColor
            let count = cluster.memberIds.count
            if count <= 1 {
                let radius: CGFloat = 4.5
                let rect = CGRect(x: screen.x - radius, y: screen.y - radius,
                                  width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect),
                             with: .color(color.opacity(point.state == .completed ? 0.55 : 0.95)))
                if point.isFavorite {
                    context.stroke(Path(ellipseIn: rect.insetBy(dx: -2, dy: -2)),
                                   with: .color(Color.white.opacity(0.8)), lineWidth: 1.5)
                }
            } else {
                let radius = min(8 + CGFloat(count) * 1.2, 22)
                let rect = CGRect(x: screen.x - radius, y: screen.y - radius,
                                  width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(0.35)))
                context.stroke(Path(ellipseIn: rect), with: .color(color), lineWidth: 1.5)
                let label = Text("\(count)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                context.draw(context.resolve(label), at: screen)
            }
        }
    }

    private func drawIndividual(_ context: inout GraphicsContext, points: [MapPoint], size: CGSize) {
        let radius: CGFloat = 4.5
        for point in points {
            let screen = model.camera.screenPosition(x: point.x, y: point.y, in: size)
            guard screen.x > -radius, screen.x < size.width + radius,
                  screen.y > -radius, screen.y < size.height + radius else { continue }
            let color = GroupSlug(raw: point.group).mapColor
            let rect = CGRect(x: screen.x - radius, y: screen.y - radius,
                              width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect),
                         with: .color(color.opacity(point.state == .completed ? 0.55 : 0.95)))
            if point.isFavorite {
                context.stroke(Path(ellipseIn: rect.insetBy(dx: -2, dy: -2)),
                               with: .color(Color.white.opacity(0.8)), lineWidth: 1.5)
            }
        }
    }
}
