import RealityKit
import SwiftUI

/// Optional Fase-5 3D prototype, presented full-screen from the Atlas toolbar
/// ("3D"). Loaded on demand; the scene is released when the cover dismisses.
///
/// Prototype scope: flat geometry over a small Vice City region
/// (x ∈ [300, 1400], y ∈ [600, 1700]) — ground plane, route tubes from
/// `lines()`, beacon spheres at marker positions. No invented topography;
/// data-driven LOD/streaming belongs to a later iteration.
struct Explorer3DView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var scene = Scene3DHolder()

    private static let beaconGroups: [GroupSlug] = [.important, .missions, .robberies, .activities]

    var body: some View {
        // Locals keep the @Sendable RealityView closure free of `self`.
        let engine = app.engine
        let holder = scene
        ZStack {
            Theme.background.ignoresSafeArea()

            RealityView { content in
                let lines = (try? await engine.lines()) ?? []
                var beacons: [MarkerSummary] = []
                for slug in Self.beaconGroups {
                    beacons.append(contentsOf: (try? await engine.markersInGroup(group: slug.rawValue)) ?? [])
                }
                let root = Region3DBuilder.buildRoot(
                    lines: lines, beacons: beacons, region: .viceCitySample)
                content.add(root)
                content.add(Region3DBuilder.makeOrbitCamera())
                holder.root = root
                holder.isReady = true
            }
            .ignoresSafeArea()

            if !scene.isReady {
                ProgressView("Cargando escena 3D…")
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack {
                header
                Spacer()
                disclaimer
            }
            .padding(Spacing.lg)
        }
        .onDisappear {
            scene.root?.removeFromParent()
            scene.root = nil
            scene.isReady = false
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Prototipo 3D")
                    .font(Typography.title)
                    .foregroundStyle(Theme.textPrimary)
                Text("Zona de Vice City · geometría plana")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityLabel("Cerrar")
        }
    }

    private var disclaimer: some View {
        Text("Prototipo a partir de datos del catálogo: sin terreno inventado.")
            .font(Typography.caption)
            .foregroundStyle(Theme.textTertiary)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// Holds the scene root for explicit teardown on dismissal.
@MainActor
@Observable
final class Scene3DHolder {
    var root: Entity?
    var isReady = false
}
