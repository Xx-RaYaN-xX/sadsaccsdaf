import Foundation

/// In-memory engine for SwiftUI previews and UI development.
///
/// ALL data here is synthetic placeholder content ("Ejemplo …"). It is NOT real
/// game content and must never be presented as GTA VI lore.
public final class MockEngine: ViceEngine, @unchecked Sendable {

    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var progress: [String: String] = [:]
        var favorites: Set<String> = []
        var notes: [NoteDto] = []
        var customMarkers: [CustomMarkerDto] = []
    }

    private let storage = Storage()

    private let categories: [CategoryDto]
    private let markers: [MarkerSummary]
    private let vehicleList: [VehicleDto]
    private let lineList: [LineDto]

    public init() {
        let cat1 = CategoryDto(
            sourceId: "ejemplo-cat-1", group: "collectibles", groupNameEn: "Collectibles",
            nameEn: "Ejemplo Coleccionable", nameEs: "Ejemplo Coleccionable",
            icon: "example/icon-1.png", progressEnabled: true, markerCount: 7, foundCount: 0, completedCount: 0)
        let cat2 = CategoryDto(
            sourceId: "ejemplo-cat-2", group: "robberies", groupNameEn: "Robberies",
            nameEn: "Ejemplo Atraco", nameEs: "Ejemplo Atraco",
            icon: "example/icon-2.png", progressEnabled: true, markerCount: 5, foundCount: 0, completedCount: 0)
        let cat3 = CategoryDto(
            sourceId: "ejemplo-cat-3", group: "activities", groupNameEn: "Activities",
            nameEn: "Ejemplo Actividad", nameEs: "Ejemplo Actividad",
            icon: "example/icon-3.png", progressEnabled: true, markerCount: 5, foundCount: 0, completedCount: 0)
        let cat4 = CategoryDto(
            sourceId: "ejemplo-cat-4", group: "vehicles", groupNameEn: "Vehicles",
            nameEn: "Ejemplo Vehículo", nameEs: "Ejemplo Vehículo",
            icon: "example/icon-4.png", progressEnabled: false, markerCount: 3, foundCount: 0, completedCount: 0)
        self.categories = [cat1, cat2, cat3, cat4]

        // 20 synthetic markers spread across the map plane bounds.
        let seeds: [(String, String, String?, String, Double, Double, String, Bool)] = [
            ("ejemplo-01", "Ejemplo A", "Ejemplo A", "ejemplo-cat-1", -9500, 8200, "pending", true),
            ("ejemplo-02", "Ejemplo B", "Ejemplo B", "ejemplo-cat-1", -7200, 5400, "found", false),
            ("ejemplo-03", "Ejemplo C", nil, "ejemplo-cat-1", -4100, 9100, "pending", false),
            ("ejemplo-04", "Ejemplo D", "Ejemplo D", "ejemplo-cat-1", -1200, 3300, "completed", true),
            ("ejemplo-05", "Ejemplo E", "Ejemplo E", "ejemplo-cat-1", 2600, -2100, "skipped", false),
            ("ejemplo-06", "Ejemplo F", nil, "ejemplo-cat-1", -8800, -6400, "pending", false),
            ("ejemplo-07", "Ejemplo G", "Ejemplo G", "ejemplo-cat-1", 3900, 7700, "pending", false),
            ("ejemplo-08", "Ejemplo H", "Ejemplo H", "ejemplo-cat-2", -6100, 1200, "found", false),
            ("ejemplo-09", "Ejemplo I", "Ejemplo I", "ejemplo-cat-2", -3400, -4500, "pending", false),
            ("ejemplo-10", "Ejemplo J", nil, "ejemplo-cat-2", 700, -8300, "pending", false),
            ("ejemplo-11", "Ejemplo K", "Ejemplo K", "ejemplo-cat-2", -10400, -1500, "completed", false),
            ("ejemplo-12", "Ejemplo L", "Ejemplo L", "ejemplo-cat-2", 3100, 400, "pending", false),
            ("ejemplo-13", "Ejemplo M", "Ejemplo M", "ejemplo-cat-3", -2300, 6800, "found", false),
            ("ejemplo-14", "Ejemplo N", "Ejemplo N", "ejemplo-cat-3", -5600, -9200, "pending", false),
            ("ejemplo-15", "Ejemplo O", nil, "ejemplo-cat-3", 1500, 10200, "pending", false),
            ("ejemplo-16", "Ejemplo P", "Ejemplo P", "ejemplo-cat-3", -11500, 4600, "skipped", false),
            ("ejemplo-17", "Ejemplo Q", "Ejemplo Q", "ejemplo-cat-3", 4600, -6900, "pending", false),
            ("ejemplo-18", "Ejemplo R", "Ejemplo R", "ejemplo-cat-4", -700, -300, "pending", false),
            ("ejemplo-19", "Ejemplo S", nil, "ejemplo-cat-4", -4900, 2200, "pending", false),
            ("ejemplo-20", "Ejemplo T", "Ejemplo T", "ejemplo-cat-4", 2200, -10400, "pending", false),
        ]
        self.markers = seeds.map { id, nameEn, nameEs, categoryId, x, y, state, favorite in
            MarkerSummary(
                sourceId: id, categoryId: categoryId,
                group: categoryId == "ejemplo-cat-1" ? "collectibles"
                    : categoryId == "ejemplo-cat-2" ? "robberies"
                    : categoryId == "ejemplo-cat-3" ? "activities" : "vehicles",
                nameEn: nameEn, nameEs: nameEs, x: x, y: y,
                eastDm: Int64(x * 10), northDm: Int64(y * 10),
                progressState: state, isFavorite: favorite)
        }

        self.vehicleList = [
            VehicleDto(
                sourceId: "ejemplo-veh-1", nameEn: "Ejemplo Vehículo A", nameEs: "Ejemplo Vehículo A",
                family: "ejemplo-familia-a", page: "example/vehicle-a", standoutCount: 0,
                spawnPoints: [
                    SpawnPointDto(x: -3000, y: 1500, eastDm: -30000, northDm: 15000),
                    SpawnPointDto(x: 2400, y: -4200, eastDm: 24000, northDm: -42000),
                ]),
            VehicleDto(
                sourceId: "ejemplo-veh-2", nameEn: "Ejemplo Vehículo B", nameEs: nil,
                family: "ejemplo-familia-b", page: "example/vehicle-b", standoutCount: 0,
                spawnPoints: [
                    SpawnPointDto(x: -8200, y: 6100, eastDm: -82000, northDm: 61000),
                ]),
        ]

        self.lineList = [
            LineDto(sourceId: "ejemplo-linea-1", points: [
                SpawnPointDto(x: -6000, y: -2000, eastDm: -60000, northDm: -20000),
                SpawnPointDto(x: -1000, y: 3000, eastDm: -10000, northDm: 30000),
                SpawnPointDto(x: 3500, y: 1000, eastDm: 35000, northDm: 10000),
            ]),
        ]

        for marker in markers where marker.isFavorite {
            storage.favorites.insert(marker.sourceId)
        }
        storage.progress = Dictionary(
            markers.map { ($0.sourceId, $0.progressState) },
            uniquingKeysWith: { first, _ in first })
    }

    private func withLock<T>(_ body: (Storage) -> T) -> T {
        storage.lock.lock()
        defer { storage.lock.unlock() }
        return body(storage)
    }

    public func importGta6mapDump(dir: String) async throws -> ImportReportDto {
        ImportReportDto(markersImported: 0, categoriesImported: 0, vehiclesImported: 0, linesImported: 0)
    }

    public func counts() async throws -> CatalogCountsDto {
        CatalogCountsDto(
            categories: Int64(categories.count), markers: Int64(markers.count),
            vehicles: Int64(vehicleList.count), lines: Int64(lineList.count))
    }

    public func categories() async throws -> [CategoryDto] { categories }

    public func search(query: String, limit: UInt32) async throws -> [MarkerSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        let hits = markers.filter {
            $0.nameEn.lowercased().contains(trimmed) || ($0.nameEs?.lowercased().contains(trimmed) ?? false)
        }
        return Array(hits.prefix(Int(limit)))
    }

    public func markersInCategory(categoryId: String) async throws -> [MarkerSummary] {
        decorated(markers.filter { $0.categoryId == categoryId })
    }

    public func markersInGroup(group: String) async throws -> [MarkerSummary] {
        decorated(markers.filter { $0.group == group })
    }

    public func markerDetail(markerId: String) async throws -> MarkerDetail {
        guard let summary = markers.first(where: { $0.sourceId == markerId }) else {
            throw ViceError.UnknownMarker(markerId: markerId)
        }
        let category = categories.first { $0.sourceId == summary.categoryId }
        return MarkerDetail(
            summary: decorated([summary])[0],
            categoryNameEn: category?.nameEn ?? "Ejemplo",
            categoryNameEs: category?.nameEs,
            categoryIcon: category?.icon ?? "example/icon-1.png",
            descriptionEn: "Contenido sintetico de demostracion.",
            descriptionEs: "Contenido sintético de demostración. No representa datos reales del juego.",
            detailEn: "Synthetic detail for UI previews only.",
            detailEs: "Detalle sintético solo para vistas previas de la interfaz.",
            extraJson: "{\"nota\":\"sintético\",\"numero\":1}",
            evidence: "Sin evidencia (datos de ejemplo)")
    }

    public func vehicles() async throws -> [VehicleDto] { vehicleList }

    public func lines() async throws -> [LineDto] { lineList }

    public func setProgress(markerId: String, state: String) async throws -> String {
        _ = try await markerDetail(markerId: markerId) // validates existence
        return withLock { (storage: Storage) -> String in
            storage.progress[markerId] = state
            return state
        }
    }

    public func progressState(markerId: String) async throws -> String {
        withLock { $0.progress[markerId] ?? "pending" }
    }

    public func progressHistory(markerId: String) async throws -> [ProgressEventDto] {
        []
    }

    public func stats() async throws -> StatsDto {
        let stateMap = withLock { $0.progress }
        let favorites = withLock { $0.favorites }
        var pending = 0, found = 0, completed = 0, skipped = 0
        for marker in markers {
            switch ProgressState(raw: stateMap[marker.sourceId] ?? "pending") {
            case .pending: pending += 1
            case .found: found += 1
            case .completed: completed += 1
            case .skipped: skipped += 1
            }
        }
        let perCategory = categories.map { category -> CategoryProgressDto in
            let subset = markers.filter { $0.categoryId == category.sourceId }
            return CategoryProgressDto(
                categoryId: category.sourceId, nameEn: category.nameEn,
                total: Int64(subset.count),
                found: Int64(subset.filter { (stateMap[$0.sourceId] ?? "pending") == "found" }.count),
                completed: Int64(subset.filter { (stateMap[$0.sourceId] ?? "pending") == "completed" }.count),
                skipped: Int64(subset.filter { (stateMap[$0.sourceId] ?? "pending") == "skipped" }.count))
        }
        let perGroup = GroupSlug.allCases.map { slug -> GroupProgressDto in
            let subset = markers.filter { $0.group == slug.rawValue }
            return GroupProgressDto(
                group: slug.rawValue, total: Int64(subset.count),
                done: Int64(subset.filter {
                    ["found", "completed"].contains(stateMap[$0.sourceId] ?? "pending")
                }.count))
        }
        return StatsDto(
            total: Int64(markers.count), pending: Int64(pending), found: Int64(found),
            completed: Int64(completed), skipped: Int64(skipped), favorites: Int64(favorites.count),
            perCategory: perCategory, perGroup: perGroup)
    }

    public func toggleFavorite(markerId: String) async throws -> Bool {
        _ = try await markerDetail(markerId: markerId)
        return withLock { (storage: Storage) -> Bool in
            if storage.favorites.contains(markerId) {
                storage.favorites.remove(markerId)
                return false
            } else {
                storage.favorites.insert(markerId)
                return true
            }
        }
    }

    public func isFavorite(markerId: String) async throws -> Bool {
        withLock { $0.favorites.contains(markerId) }
    }

    public func addCustomMarker(label: String, eastDm: Int64, northDm: Int64) async throws -> CustomMarkerDto {
        let marker = CustomMarkerDto(
            id: "ejemplo-custom-\(UUID().uuidString.prefix(8))",
            label: label, eastDm: eastDm, northDm: northDm)
        withLock { $0.customMarkers.append(marker) }
        return marker
    }

    public func addNote(markerId: String?, body: String) async throws -> NoteDto {
        let note = NoteDto(
            id: "ejemplo-note-\(UUID().uuidString.prefix(8))",
            markerId: markerId, body: body,
            createdAt: "", updatedAt: "")
        withLock { $0.notes.append(note) }
        return note
    }

    public func listNotes() async throws -> [NoteDto] {
        withLock { $0.notes.reversed() }
    }

    public func listCustomMarkers() async throws -> [CustomMarkerDto] {
        withLock { $0.customMarkers.reversed() }
    }

    public func exportBackup(appVersion: String) async throws -> String {
        #"""
        {"schema_version": 1, "app_version": "\#(appVersion)", "note": "mock"}
        """#
    }

    public func importBackup(json: String, overwriteProgress: Bool) async throws -> BackupReportDto {
        BackupReportDto(progress: 0, favorites: 0, notes: 0, customMarkers: 0)
    }

    public func clustersInView(eastMin: Int64, northMin: Int64, eastMax: Int64, northMax: Int64, cellDm: Int64) async throws -> [ClusterDto] {
        let rows = try await markersInGroup(group: "collectibles")
        return rows.prefix(3).map {
            ClusterDto(representativeId: $0.sourceId, eastDm: $0.eastDm, northDm: $0.northDm, memberIds: [$0.sourceId])
        }
    }

    /// Overrides progress/favorite from storage so the UI reflects user actions.
    private func decorated(_ rows: [MarkerSummary]) -> [MarkerSummary] {
        let stateMap = withLock { $0.progress }
        let favorites = withLock { $0.favorites }
        return rows.map { row in
            MarkerSummary(
                sourceId: row.sourceId, categoryId: row.categoryId, group: row.group,
                nameEn: row.nameEn, nameEs: row.nameEs, x: row.x, y: row.y,
                eastDm: row.eastDm, northDm: row.northDm,
                progressState: stateMap[row.sourceId] ?? row.progressState,
                isFavorite: favorites.contains(row.sourceId))
        }
    }
}
