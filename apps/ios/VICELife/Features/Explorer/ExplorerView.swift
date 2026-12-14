import SwiftUI

/// Explorador tab: groups → categories → markers.
struct ExplorerView: View {
    @Environment(AppState.self) private var app
    @State private var categories: [CategoryDto] = []
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                ForEach(GroupSlug.allCases, id: \.rawValue) { slug in
                    let rows = categories.filter { $0.group == slug.rawValue }
                    Section {
                        ForEach(rows, id: \.sourceId) { category in
                            NavigationLink(value: category) {
                                CategoryRow(category: category)
                            }
                        }
                    } header: {
                        Label(slug.titleEs, systemImage: slug.symbolName)
                            .foregroundStyle(slug.mapColor)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Explorador")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SearchToolbarButton()
                }
            }
            .navigationDestination(for: CategoryDto.self) { category in
                CategoryMarkersView(category: category)
            }
            .overlay {
                if categories.isEmpty {
                    EmptyStateView(
                        symbolName: "square.stack.3d.up.slash",
                        title: "Catálogo vacío",
                        message: errorMessage ?? "Todavía no hay categorías. Importa el dump gta6map en el primer arranque.")
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            categories = try await app.engine.categories()
            errorMessage = nil
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }
}

private struct CategoryRow: View {
    let category: CategoryDto

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: GroupSlug(raw: category.group).symbolName)
                .foregroundStyle(GroupSlug(raw: category.group).mapColor)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(CatalogNames.displayName(en: category.nameEn, es: category.nameEs))
                    .font(Typography.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text("Icono: \(category.icon)")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.sm)
            if category.progressEnabled {
                Text("\(category.foundCount)/\(category.markerCount)")
                    .font(Typography.footnote.monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}

/// Marker list inside one category, with search-within and progress pills.
struct CategoryMarkersView: View {
    @Environment(AppState.self) private var app
    let category: CategoryDto

    @State private var markers: [MarkerSummary] = []
    @State private var query = ""
    @State private var errorMessage: String?

    private var filtered: [MarkerSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return markers }
        return markers.filter {
            $0.nameEn.lowercased().contains(trimmed) || ($0.nameEs?.lowercased().contains(trimmed) ?? false)
        }
    }

    var body: some View {
        List {
            Section {
                SearchBar(placeholder: "Buscar en \(category.nameEn)…", text: $query)
                    .listRowBackground(Theme.background)
                    .listRowInsets(EdgeInsets(top: Spacing.sm, leading: Spacing.lg, bottom: Spacing.sm, trailing: Spacing.lg))
            }
            Section {
                ForEach(filtered, id: \.sourceId) { marker in
                    NavigationLink {
                        POIDetailView(markerId: marker.sourceId,
                                      initialName: CatalogNames.displayName(en: marker.nameEn, es: marker.nameEs))
                    } label: {
                        MarkerRow(marker: marker)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(CatalogNames.displayName(en: category.nameEn, es: category.nameEs))
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if filtered.isEmpty {
                EmptyStateView(
                    symbolName: "magnifyingglass",
                    title: "Sin resultados",
                    message: query.isEmpty
                        ? "Esta categoría todavía no tiene marcadores."
                        : "Ningún marcador coincide con “\(query)”.")
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            markers = try await app.engine.markersInCategory(categoryId: category.sourceId)
            errorMessage = nil
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }
}

struct MarkerRow: View {
    let marker: MarkerSummary

    var body: some View {
        HStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(CatalogNames.displayName(en: marker.nameEn, es: marker.nameEs))
                    .font(Typography.body)
                    .foregroundStyle(Theme.textPrimary)
                Text("x: \(Int(marker.x)) · y: \(Int(marker.y))")
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: Spacing.sm)
            if marker.isFavorite {
                Image(systemName: "star.fill")
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Favorito")
            }
            ProgressPill(state: ProgressState(raw: marker.progressState), compact: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
