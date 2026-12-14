import SwiftUI

/// Full-screen catalog search over `engine.search` with in-memory recents.
struct SearchView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results: [MarkerSummary] = []
    @State private var recent: [String] = []
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.md) {
                SearchBar(placeholder: "Buscar en el catálogo…", text: $query) {
                    Task { await runSearch() }
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.sm)

                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    recentsList
                } else {
                    resultsList
                }

                Spacer(minLength: 0)
            }
            .background(Theme.background)
            .navigationTitle("Buscar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .onChange(of: query) { _, _ in
                searchTask?.cancel()
                searchTask = Task { await runSearch() }
            }
        }
    }

    // MARK: - Recents

    private var recentsList: some View {
        Group {
            if recent.isEmpty {
                EmptyStateView(
                    symbolName: "clock",
                    title: "Sin búsquedas recientes",
                    message: "Escribe para buscar coleccionables, vehículos, atracos y más.")
            } else {
                List {
                    Section("Búsquedas recientes") {
                        ForEach(recent, id: \.self) { item in
                            Button {
                                query = item
                            } label: {
                                Label(item, systemImage: "clock.arrow.circlepath")
                                    .font(Typography.body)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Theme.background)
            }
        }
    }

    // MARK: - Results

    private var resultsList: some View {
        Group {
            if isSearching {
                ProgressView("Buscando…")
                    .tint(Theme.accent)
                    .padding(.top, Spacing.xl)
            } else if results.isEmpty {
                EmptyStateView(
                    symbolName: "magnifyingglass",
                    title: "Sin resultados",
                    message: errorMessage ?? "Nada coincide con “\(query)”.")
            } else {
                List {
                    Section {
                        ForEach(results, id: \.sourceId) { marker in
                            NavigationLink {
                                POIDetailView(
                                    markerId: marker.sourceId,
                                    initialName: CatalogNames.displayName(en: marker.nameEn, es: marker.nameEs))
                            } label: {
                                SearchResultRow(marker: marker)
                            }
                        }
                    } header: {
                        Text("\(results.count) resultado(s)")
                    }
                }
                .scrollContentBackground(.hidden)
                .background(Theme.background)
            }
        }
    }

    // MARK: - Actions

    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        do {
            let hits = try await app.engine.search(query: trimmed, limit: 50)
            guard !Task.isCancelled else { return }
            results = hits
            remember(trimmed)
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = EngineErrorMapper.message(error)
        }
        isSearching = false
    }

    private func remember(_ term: String) {
        recent.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
        recent.insert(term, at: 0)
        if recent.count > 8 {
            recent = Array(recent.prefix(8))
        }
    }
}

/// Toolbar button that presents `SearchView` full-screen-ish as a sheet.
/// Used on every tab so search is always one tap away.
struct SearchToolbarButton: View {
    @State private var isPresenting = false

    var body: some View {
        Button {
            isPresenting = true
        } label: {
            Image(systemName: "magnifyingglass")
        }
        .accessibilityLabel("Buscar en el catálogo")
        .sheet(isPresented: $isPresenting) {
            SearchView()
        }
    }
}

/// Result row: name (ES preferred), group badge and progress pill.
private struct SearchResultRow: View {
    let marker: MarkerSummary

    var body: some View {
        HStack(spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(CatalogNames.displayName(en: marker.nameEn, es: marker.nameEs))
                    .font(Typography.body)
                    .foregroundStyle(Theme.textPrimary)
                CategoryBadge(
                    nameEn: GroupSlug(raw: marker.group).titleEs,
                    nameEs: nil,
                    groupSlug: marker.group)
            }
            Spacer(minLength: Spacing.sm)
            ProgressPill(state: ProgressState(raw: marker.progressState), compact: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
