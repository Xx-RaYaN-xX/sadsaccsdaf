import SwiftUI

/// Colección tab: favorites + custom markers + personal notes.
///
/// All three lists are read back from the local database (`listCustomMarkers`,
/// `listNotes`, favorite flags on markers).
struct CollectionView: View {
    @Environment(AppState.self) private var app

    @State private var favorites: [MarkerSummary] = []
    @State private var favoritesLoaded = false
    @State private var customMarkers: [CustomMarkerDto] = []
    @State private var notes: [NoteDto] = []
    @State private var errorMessage: String?

    @State private var markerLabel = ""
    @State private var markerEast = ""
    @State private var markerNorth = ""

    @State private var noteBody = ""

    var body: some View {
        NavigationStack {
            List {
                favoritesSection
                customMarkersSection
                notesSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Colección")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SearchToolbarButton()
                }
            }
            .refreshable { await loadAll(force: true) }
            .task { await loadAll(force: false) }
        }
    }

    // MARK: - Favoritos

    private var favoritesSection: some View {
        Section("Favoritos") {
            if favorites.isEmpty {
                EmptyStateView(
                    symbolName: "star",
                    title: "Sin favoritos",
                    message: errorMessage ?? "Marca puntos de interés con la estrella y aparecerán aquí.")
                    .listRowBackground(Theme.background)
            } else {
                ForEach(favorites, id: \.sourceId) { marker in
                    NavigationLink {
                        POIDetailView(markerId: marker.sourceId,
                                      initialName: CatalogNames.displayName(en: marker.nameEn, es: marker.nameEs))
                    } label: {
                        MarkerRow(marker: marker)
                    }
                }
            }
        }
    }

    // MARK: - Marcadores personalizados

    private var customMarkersSection: some View {
        Section {
            ForEach(customMarkers, id: \.id) { marker in
                VStack(alignment: .leading, spacing: 2) {
                    Text(marker.label)
                        .font(Typography.body)
                        .foregroundStyle(Theme.textPrimary)
                    Text("este: \(marker.eastDm) dm · norte: \(marker.northDm) dm")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.vertical, 2)
            }

            VStack(alignment: .leading, spacing: Spacing.sm) {
                TextField("Etiqueta del marcador", text: $markerLabel)
                    .font(Typography.body)
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: Spacing.sm) {
                    TextField("Este (dm)", text: $markerEast)
                        .keyboardType(.numbersAndPunctuation)
                        .font(Typography.mono)
                        .foregroundStyle(Theme.textPrimary)
                    TextField("Norte (dm)", text: $markerNorth)
                        .keyboardType(.numbersAndPunctuation)
                        .font(Typography.mono)
                        .foregroundStyle(Theme.textPrimary)
                }
                Button {
                    Task { await addCustomMarker() }
                } label: {
                    Label("Añadir marcador", systemImage: "mappin.and.ellipse")
                        .font(Typography.headline)
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(!canAddMarker)
                .accessibilityLabel("Añadir marcador personalizado")
            }
            .padding(.vertical, Spacing.xs)

            if customMarkers.isEmpty {
                Text("Sin marcadores personalizados todavía.")
                    .font(Typography.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        } header: {
            Text("Marcadores personalizados")
        } footer: {
            Text("Guardados en tu biblioteca local.")
                .font(Typography.caption)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    // MARK: - Notas

    private var notesSection: some View {
        Section {
            ForEach(notes, id: \.id) { note in
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.body)
                        .font(Typography.body)
                        .foregroundStyle(Theme.textPrimary)
                    if let markerId = note.markerId {
                        Text("Vinculada a: \(markerId)")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textTertiary)
                    } else {
                        Text("Nota general")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .padding(.vertical, 2)
            }

            HStack(spacing: Spacing.sm) {
                TextField("Nueva nota…", text: $noteBody, axis: .vertical)
                    .font(Typography.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1...3)
                Button {
                    Task { await addNote() }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(noteBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Añadir nota")
            }

            if notes.isEmpty {
                Text("Sin notas todavía.")
                    .font(Typography.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        } header: {
            Text("Notas")
        } footer: {
            Text("Guardadas en tu biblioteca local.")
                .font(Typography.caption)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    // MARK: - Actions

    private var canAddMarker: Bool {
        !markerLabel.trimmingCharacters(in: .whitespaces).isEmpty
            && Int64(markerEast) != nil
            && Int64(markerNorth) != nil
    }

    private func loadAll(force: Bool) async {
        guard force || !favoritesLoaded else { return }
        do {
            var collected: [MarkerSummary] = []
            for slug in GroupSlug.allCases {
                let rows = try await app.engine.markersInGroup(group: slug.rawValue)
                collected.append(contentsOf: rows.filter { $0.isFavorite })
            }
            favorites = collected
            customMarkers = try await app.engine.listCustomMarkers()
            notes = try await app.engine.listNotes()
            favoritesLoaded = true
            errorMessage = nil
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }

    private func addCustomMarker() async {
        guard let east = Int64(markerEast), let north = Int64(markerNorth) else { return }
        let label = markerLabel.trimmingCharacters(in: .whitespaces)
        guard !label.isEmpty else { return }
        do {
            let marker = try await app.engine.addCustomMarker(label: label, eastDm: east, northDm: north)
            app.ledger.register(marker)
            markerLabel = ""
            markerEast = ""
            markerNorth = ""
            await loadAll(force: true)
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }

    private func addNote() async {
        let body = noteBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        do {
            let note = try await app.engine.addNote(markerId: nil, body: body)
            app.ledger.register(note)
            noteBody = ""
            await loadAll(force: true)
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }
}
