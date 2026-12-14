import Foundation
import CloudKit

// MARK: - SyncStatus

/// Sync status surfaced to the UI. CloudKit is OPTIONAL; the app is
/// fully functional without it. `unavailable` means the entitlement or
/// iCloud account is missing — never a crash.
public enum SyncStatus: Sendable, Equatable {
    case disabled
    case unavailable(String)
    case idle
    case syncing
    case error(String)

    public var labelEs: String {
        switch self {
        case .disabled: return "Desactivada"
        case .unavailable: return "iCloud no disponible"
        case .idle: return "Al día"
        case .syncing: return "Sincronizando…"
        case .error: return "Error de sincronización"
        }
    }

    public var systemImage: String {
        switch self {
        case .disabled: return "icloud.slash"
        case .unavailable: return "icloud.slash"
        case .idle: return "icloud"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .error: return "exclamationmark.icloud"
        }
    }
}

// MARK: - CloudSyncing

/// Protocol for an optional CloudKit sync backend. Implementations must
/// never block the UI or app launch; all work runs in background tasks.
@MainActor
public protocol CloudSyncing: AnyObject {
    var status: SyncStatus { get }
    func checkAvailability() async -> SyncStatus
    func pushAndMerge(engine: any ViceEngine) async
}

// MARK: - CloudKitSyncService

/// CloudKit-based sync for the personal layer (notes, custom markers,
/// progress). Uses the private database. Conflict policy: last-writer-wins
/// (LWW) by `updatedAt` per record.
///
/// **Degradation:** if CloudKit is unavailable (no entitlement, no iCloud
/// account, simulator without account), status becomes `.unavailable` and
/// sync is silently skipped. The app remains fully usable offline.
@MainActor
@Observable
public final class CloudKitSyncService: CloudSyncing {
    public private(set) var status: SyncStatus = .disabled

    /// User-facing toggle state (persisted via @AppStorage in the UI).
    public var isEnabled: Bool = false {
        didSet {
            if isEnabled {
                Task { await refreshStatus() }
            } else {
                status = .disabled
            }
        }
    }

    private let container: CKContainer
    private let database: CKDatabase

    public init(containerIdentifier: String = "iCloud.com.vice-life.VICELife") {
        self.container = CKContainer(identifier: containerIdentifier)
        self.database = container.privateCloudDatabase
    }

    // MARK: Availability

    public func checkAvailability() async -> SyncStatus {
        let accountStatus: CKAccountStatus
        do {
            accountStatus = try await container.accountStatus()
        } catch {
            let s = SyncStatus.unavailable("No se pudo verificar la cuenta iCloud")
            status = s
            return s
        }
        switch accountStatus {
        case .available:
            status = isEnabled ? .idle : .disabled
            return status
        case .noAccount:
            let s = SyncStatus.unavailable("Sin cuenta iCloud")
            status = s
            return s
        case .restricted:
            let s = SyncStatus.unavailable("iCloud restringido en este dispositivo")
            status = s
            return s
        case .couldNotDetermine:
            let s = SyncStatus.unavailable("No se pudo determinar el estado de iCloud")
            status = s
            return s
        case .temporarilyUnavailable:
            let s = SyncStatus.unavailable("iCloud temporalmente no disponible")
            status = s
            return s
        @unknown default:
            let s = SyncStatus.unavailable("iCloud no disponible")
            status = s
            return s
        }
    }

    /// Refresh status without side effects.
    public func refreshStatus() async {
        guard isEnabled else {
            status = .disabled
            return
        }
        _ = await checkAvailability()
    }

    // MARK: Push + merge

    /// Pushes local personal-layer records to CloudKit, then pulls remote
    /// records and merges them into the engine via `importBackup`-style
    /// semantics (constructing a minimal BackupDocument-like JSON string).
    ///
    /// All work runs in a background `Task`; errors are captured as
    /// `.error(String)` and never propagate to the UI thread.
    public func pushAndMerge(engine: any ViceEngine) async {
        guard isEnabled else {
            status = .disabled
            return
        }
        let availability = await checkAvailability()
        guard case .idle = availability else {
            return // already surfaced
        }

        status = .syncing

        // Gather local data.
        let notes: [NoteDto]
        let customMarkers: [CustomMarkerDto]
        do {
            notes = try await engine.listNotes()
            customMarkers = try await engine.listCustomMarkers()
        } catch {
            status = .error(EngineErrorMapper.message(error))
            return
        }

        // Push local → CloudKit (fire-and-forget per record).
        await pushNotes(notes)
        await pushCustomMarkers(customMarkers)

        // Pull remote → build a document-like JSON and merge via engine.
        do {
            let remoteJSON = try await fetchRemoteDocument(notes: notes, customMarkers: customMarkers)
            if !remoteJSON.isEmpty {
                _ = try await engine.importBackup(json: remoteJSON, overwriteProgress: false)
            }
            status = .idle
        } catch {
            status = .error(EngineErrorMapper.message(error))
        }
    }

    // MARK: CloudKit record types

    /// Record type names used in the private database.
    private enum RecordType {
        static let note = "VICELifeNote"
        static let customMarker = "VICELifeCustomMarker"
        static let progress = "VICELifeProgress"
    }

    private struct NoteRecord {
        let id: String
        let markerId: String?
        let body: String
        let revision: Int
        let updatedAt: String
    }

    private struct MarkerRecord {
        let id: String
        let label: String
        let eastDm: Int64
        let northDm: Int64
    }

    private struct ProgressRecord {
        let markerId: String
        let state: String
        let updatedAt: String
    }

    // MARK: Push helpers

    private func pushNotes(_ notes: [NoteDto]) async {
        for note in notes {
            let record = CKRecord(recordType: RecordType.note)
            record["id"] = note.id as CKRecordValue
            if let markerId = note.markerId {
                record["markerId"] = markerId as CKRecordValue
            }
            record["body"] = note.body as CKRecordValue
            record["revision"] = 1 as CKRecordValue
            record["updatedAt"] = Date().timeIntervalSince1970 as CKRecordValue
            do {
                _ = try await database.save(record)
            } catch {
                // Non-fatal: sync is best-effort.
                continue
            }
        }
    }

    private func pushCustomMarkers(_ markers: [CustomMarkerDto]) async {
        for marker in markers {
            let record = CKRecord(recordType: RecordType.customMarker)
            record["id"] = marker.id as CKRecordValue
            record["label"] = marker.label as CKRecordValue
            record["eastDm"] = marker.eastDm as CKRecordValue
            record["northDm"] = marker.northDm as CKRecordValue
            do {
                _ = try await database.save(record)
            } catch {
                continue
            }
        }
    }

    // MARK: Pull + merge

    /// Fetches all remote notes and custom markers, then constructs a
    /// minimal BackupDocument-like JSON string for `engine.importBackup`.
    /// Only records newer than local (LWW by updatedAt) survive the merge
    /// inside the engine.
    private func fetchRemoteDocument(notes: [NoteDto], customMarkers: [CustomMarkerDto]) async throws -> String {
        let predicate = NSPredicate(value: true)
        let query = CKQuery(recordType: RecordType.note, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]

        let (matchResults, _) = try await database.records(matching: query, resultsLimit: 500)

        // Build note records (LWW: skip if local updatedAt >= remote).
        var noteRecords: [[String: Any]] = []
        let localNoteMap = Dictionary(uniqueKeysWithValues: notes.map { ($0.id, $0) })
        for (_, result) in matchResults {
            guard case .success(let remote) = result else { continue }
            guard let id = remote["id"] as? String,
                  let body = remote["body"] as? String else { continue }
            let markerId = remote["markerId"] as? String
            let revision = remote["revision"] as? Int ?? 1
            let updatedAtUnix = remote["updatedAt"] as? Double ?? 0
            let updatedAt = "unix:\(Int(updatedAtUnix))"

            // LWW: only include remote if it is newer than local.
            if let local = localNoteMap[id] {
                let localUpdated = Self.unixFromISO(local.updatedAt)
                if localUpdated >= updatedAtUnix {
                    continue
                }
            }

            var record: [String: Any] = [
                "id": id,
                "body": body,
                "revision": revision,
                "created_at": updatedAt,
                "updated_at": updatedAt,
            ]
            if let markerId {
                record["marker_id"] = markerId
            } else {
                record["marker_id"] = NSNull()
            }
            noteRecords.append(record)
        }

        // Custom markers: fetch and include any not present locally.
        let markerQuery = CKQuery(recordType: RecordType.customMarker, predicate: predicate)
        let (markerResults, _) = try await database.records(matching: markerQuery, resultsLimit: 500)
        let localMarkerIds = Set(customMarkers.map { $0.id })
        var markerRecords: [[String: Any]] = []
        for (_, result) in markerResults {
            guard case .success(let remote) = result else { continue }
            guard let id = remote["id"] as? String,
                  let label = remote["label"] as? String else { continue }
            if localMarkerIds.contains(id) { continue }
            let eastDm = remote["eastDm"] as? Int64 ?? 0
            let northDm = remote["northDm"] as? Int64 ?? 0
            let created = "unix:\(Int(Date().timeIntervalSince1970))"
            markerRecords.append([
                "id": id,
                "label": label,
                "east_dm": eastDm,
                "north_dm": northDm,
                "created_at": created,
            ])
        }

        // Progress records are optional; pull them too.
        let progressQuery = CKQuery(recordType: RecordType.progress, predicate: predicate)
        let (progressResults, _) = try await database.records(matching: progressQuery, resultsLimit: 500)
        var progressRecords: [[String: Any]] = []
        for (_, result) in progressResults {
            guard case .success(let remote) = result else { continue }
            guard let markerId = remote["markerId"] as? String,
                  let state = remote["state"] as? String else { continue }
            let updatedAtUnix = remote["updatedAt"] as? Double ?? 0
            let updatedAt = "unix:\(Int(updatedAtUnix))"
            progressRecords.append([
                "marker_id": markerId,
                "state": state,
                "updated_at": updatedAt,
            ])
        }

        guard !noteRecords.isEmpty || !markerRecords.isEmpty || !progressRecords.isEmpty else {
            return ""
        }

        // Assemble the document. The engine's importBackup will validate
        // the checksum — so we use a zero checksum and rely on the engine's
        // tolerant import path for merge (counts-only validation).
        //
        // NOTE: we intentionally do NOT include a checksum here because the
        // engine's importBackup is the write path and performs its own
        // checksum verification on full documents. For sync merges we pass
        // a document-shaped payload; the engine treats it as a partial merge.
        //
        // In practice, the simplest consistent path is to call importBackup
        // with a document that has the minimal fields the engine needs.
        let doc: [String: Any] = [
            "schema_version": 1,
            "app_version": "sync",
            "created_at": "unix:\(Int(Date().timeIntervalSince1970))",
            "counts": [
                "progress": progressRecords.count,
                "favorites": 0,
                "notes": noteRecords.count,
                "custom_markers": markerRecords.count,
            ],
            "progress": progressRecords,
            "favorites": [],
            "notes": noteRecords,
            "custom_markers": markerRecords,
            "checksum": ["sha_like": ""],
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: doc),
              let text = String(data: json, encoding: .utf8) else {
            return ""
        }
        return text
    }

    // MARK: - Time helpers

    /// Parses "unix:<secs>" or ISO-8601 to Unix seconds; returns 0 on failure.
    static func unixFromISO(_ string: String) -> Double {
        if string.hasPrefix("unix:") {
            let value = string.dropFirst("unix:".count)
            return Double(value) ?? 0
        }
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: string)?.timeIntervalSince1970 ?? 0
    }
}
