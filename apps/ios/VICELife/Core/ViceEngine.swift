import Foundation

/// App-facing engine contract. Mirrors `ViceStoreProtocol` (UniFFI) as async
/// wrappers so the UI never blocks the main actor.
///
/// Opening the store is construction, not a call: see `LiveEngine.open(dbPath:)`
/// and `MockEngine.init()`.
public protocol ViceEngine: Sendable {
    func importGta6mapDump(dir: String) async throws -> ImportReportDto
    func counts() async throws -> CatalogCountsDto
    func categories() async throws -> [CategoryDto]
    func search(query: String, limit: UInt32) async throws -> [MarkerSummary]
    func markersInCategory(categoryId: String) async throws -> [MarkerSummary]
    func markersInGroup(group: String) async throws -> [MarkerSummary]
    func markerDetail(markerId: String) async throws -> MarkerDetail
    func vehicles() async throws -> [VehicleDto]
    func lines() async throws -> [LineDto]
    func setProgress(markerId: String, state: String) async throws -> String
    func progressState(markerId: String) async throws -> String
    func progressHistory(markerId: String) async throws -> [ProgressEventDto]
    func stats() async throws -> StatsDto
    func toggleFavorite(markerId: String) async throws -> Bool
    func isFavorite(markerId: String) async throws -> Bool
    func addCustomMarker(label: String, eastDm: Int64, northDm: Int64) async throws -> CustomMarkerDto
    func addNote(markerId: String?, body: String) async throws -> NoteDto
    func listNotes() async throws -> [NoteDto]
    func listCustomMarkers() async throws -> [CustomMarkerDto]
    func exportBackup(appVersion: String) async throws -> String
    func importBackup(json: String, overwriteProgress: Bool) async throws -> BackupReportDto
    func clustersInView(eastMin: Int64, northMin: Int64, eastMax: Int64, northMax: Int64, cellDm: Int64) async throws -> [ClusterDto]
}

/// Production engine: thin async wrapper over the UniFFI `ViceStore`.
/// Every FFI call is dispatched off the main actor via a detached task.
public final class LiveEngine: ViceEngine, @unchecked Sendable {
    private let store: ViceStore

    public init(store: ViceStore) {
        self.store = store
    }

    /// Opens (creating if needed) the SQLite database at `dbPath`, off the main actor.
    public static func open(dbPath: String) async throws -> LiveEngine {
        try await Task.detached(priority: .userInitiated) {
            LiveEngine(store: try ViceStore.open(dbPath: dbPath))
        }.value
    }

    /// In-memory store for tests.
    public static func openInMemory() async throws -> LiveEngine {
        try await Task.detached(priority: .userInitiated) {
            LiveEngine(store: try ViceStore.openInMemory())
        }.value
    }

    private func perform<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
        try await Task.detached(priority: .userInitiated) { try body() }.value
    }

    public func importGta6mapDump(dir: String) async throws -> ImportReportDto {
        try await perform { try self.store.importGta6mapDump(dir: dir) }
    }

    public func counts() async throws -> CatalogCountsDto {
        try await perform { try self.store.counts() }
    }

    public func categories() async throws -> [CategoryDto] {
        try await perform { try self.store.categories() }
    }

    public func search(query: String, limit: UInt32) async throws -> [MarkerSummary] {
        try await perform { try self.store.search(query: query, limit: limit) }
    }

    public func markersInCategory(categoryId: String) async throws -> [MarkerSummary] {
        try await perform { try self.store.markersInCategory(categoryId: categoryId) }
    }

    public func markersInGroup(group: String) async throws -> [MarkerSummary] {
        try await perform { try self.store.markersInGroup(group: group) }
    }

    public func markerDetail(markerId: String) async throws -> MarkerDetail {
        try await perform { try self.store.markerDetail(markerId: markerId) }
    }

    public func vehicles() async throws -> [VehicleDto] {
        try await perform { try self.store.vehicles() }
    }

    public func lines() async throws -> [LineDto] {
        try await perform { try self.store.lines() }
    }

    public func setProgress(markerId: String, state: String) async throws -> String {
        try await perform { try self.store.setProgress(markerId: markerId, state: state) }
    }

    public func progressState(markerId: String) async throws -> String {
        try await perform { try self.store.progressState(markerId: markerId) }
    }

    public func progressHistory(markerId: String) async throws -> [ProgressEventDto] {
        try await perform { try self.store.progressHistory(markerId: markerId) }
    }

    public func stats() async throws -> StatsDto {
        try await perform { try self.store.stats() }
    }

    public func toggleFavorite(markerId: String) async throws -> Bool {
        try await perform { try self.store.toggleFavorite(markerId: markerId) }
    }

    public func isFavorite(markerId: String) async throws -> Bool {
        try await perform { try self.store.isFavorite(markerId: markerId) }
    }

    public func addCustomMarker(label: String, eastDm: Int64, northDm: Int64) async throws -> CustomMarkerDto {
        try await perform { try self.store.addCustomMarker(label: label, eastDm: eastDm, northDm: northDm) }
    }

    public func addNote(markerId: String?, body: String) async throws -> NoteDto {
        try await perform { try self.store.addNote(markerId: markerId, body: body) }
    }

    public func listNotes() async throws -> [NoteDto] {
        try await perform { try self.store.listNotes() }
    }

    public func listCustomMarkers() async throws -> [CustomMarkerDto] {
        try await perform { try self.store.listCustomMarkers() }
    }

    public func exportBackup(appVersion: String) async throws -> String {
        try await perform { try self.store.exportBackup(appVersion: appVersion) }
    }

    public func importBackup(json: String, overwriteProgress: Bool) async throws -> BackupReportDto {
        try await perform { try self.store.importBackup(json: json, overwriteProgress: overwriteProgress) }
    }

    public func clustersInView(eastMin: Int64, northMin: Int64, eastMax: Int64, northMax: Int64, cellDm: Int64) async throws -> [ClusterDto] {
        try await perform {
            try self.store.clustersInView(eastMin: eastMin, northMin: northMin, eastMax: eastMax, northMax: northMax, cellDm: cellDm)
        }
    }
}
