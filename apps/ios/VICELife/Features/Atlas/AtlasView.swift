import SwiftUI

/// Atlas tab: interactive 2D map over the Leonida plane.
/// Drawing goes through `ActiveMapRenderer` (the Metal upgrade swaps the
/// backend via the `MapRenderer` seam, see MapRenderer.swift).
struct AtlasView: View {
    @Environment(AppState.self) private var app
    @State private var model = AtlasMapModel()
    @State private var didLoad = false
    @State private var show3D = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                Theme.background.ignoresSafeArea()

                ActiveMapRenderer(model: model)

                filterBar
                    .padding(.top, Spacing.xs)
            }
            .overlay(alignment: .bottomTrailing) {
                MapAttributionFooter()
                    .padding(.trailing, Spacing.md)
                    .padding(.bottom, Spacing.sm)
            }
            .navigationTitle("Atlas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SearchToolbarButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        show3D = true
                    } label: {
                        Image(systemName: "cube.transparent")
                    }
                    .accessibilityLabel("Abrir prototipo 3D")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        model.clearFilters()
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Limpiar filtros de grupo")
                }
            }
            .sheet(item: $model.selected) { point in
                POIDetailSheet(markerId: point.id, initialName: point.displayName)
                    .viceBottomSheetStyle()
            }
            .fullScreenCover(isPresented: $show3D) {
                Explorer3DView()
            }
            .task {
                guard !didLoad else { return }
                didLoad = true
                model.engine = app.engine
                await loadPoints()
                await loadLines()
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.sm) {
                ForEach(GroupSlug.allCases, id: \.rawValue) { slug in
                    let isOn = model.activeGroups.contains(slug.rawValue)
                    Button {
                        model.toggleGroup(slug.rawValue)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: slug.symbolName)
                                .font(Typography.caption)
                            Text(slug.titleEs)
                                .font(Typography.caption)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.sm)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isOn ? slug.mapColor.opacity(0.28) : Theme.surface.opacity(0.92))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isOn ? slug.mapColor : Theme.separator, lineWidth: 1)
                        )
                        .foregroundStyle(isOn ? Theme.textPrimary : Theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Filtrar \(slug.titleEs)")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.lg)
        }
    }

    private func loadPoints() async {
        do {
            var all: [MapPoint] = []
            for slug in GroupSlug.allCases {
                let rows = try await app.engine.markersInGroup(group: slug.rawValue)
                all.append(contentsOf: rows.map { $0.mapPoint })
            }
            model.replacePoints(all)
        } catch {
            // Keep the map empty; the filter bar still explains the groups.
            model.replacePoints([])
        }
    }

    private func loadLines() async {
        model.lines = (try? await app.engine.lines()) ?? []
    }
}
