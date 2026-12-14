import Foundation

// MARK: - BackupValidationSummary

/// Read-only summary shown to the user before a restore is applied.
/// Parsed locally from the backup document; checksum validation is performed
/// again inside `engine.importBackup` (the FFI writes).
public struct BackupValidationSummary: Sendable, Equatable {
    public let schemaVersion: Int
    public let appVersion: String
    public let createdAt: String
    public let progressCount: Int
    public let favoriteCount: Int
    public let noteCount: Int
    public let customMarkerCount: Int

    public init(
        schemaVersion: Int,
        appVersion: String,
        createdAt: String,
        progressCount: Int,
        favoriteCount: Int,
        noteCount: Int,
        customMarkerCount: Int
    ) {
        self.schemaVersion = schemaVersion
        self.appVersion = appVersion
        self.createdAt = createdAt
        self.progressCount = progressCount
        self.favoriteCount = favoriteCount
        self.noteCount = noteCount
        self.customMarkerCount = customMarkerCount
    }

    /// Total records that would be touched.
    public var totalRecords: Int {
        progressCount + favoriteCount + noteCount + customMarkerCount
    }
}

// MARK: - Local Codable mirror of the backup document

/// Mirrors the Rust `BackupDocument` serde struct (snake_case JSON keys).
/// Used only for the non-writing validation pass; the engine re-validates
/// checksum and counts on import.
private struct BackupDocumentMirror: Codable {
    struct Counts: Codable {
        let progress: Int
        let favorites: Int
        let notes: Int
        let customMarkers: Int

        enum CodingKeys: String, CodingKey {
            case progress
            case favorites
            case notes
            case customMarkers = "custom_markers"
        }
    }

    let schemaVersion: Int
    let appVersion: String
    let createdAt: String
    let counts: Counts

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case appVersion = "app_version"
        case createdAt = "created_at"
        case counts
    }
}

// MARK: - BackupServiceError

public enum BackupServiceError: Error, Sendable {
    case invalidDocument(String)
    case writeFailed(String)
    case readFailed(String)

    public var messageEs: String {
        switch self {
        case .invalidDocument(let detail):
            return "Copia de seguridad no válida: \(detail)"
        case .writeFailed(let detail):
            return "No se pudo escribir el archivo: \(detail)"
        case .readFailed(let detail):
            return "No se pudo leer el archivo: \(detail)"
        }
    }
}

// MARK: - BackupService

/// @MainActor observable service that wraps engine backup calls and
/// writes/reads temporary files for `.fileExporter` / `.fileImporter`.
@MainActor
@Observable
public final class BackupService {
    public private(set) var isBusy = false

    /// Timestamp of the last successful export (ISO-ish, "unix:<secs>").
    /// Persisted via `@AppStorage` in the UI layer.
    public static let lastExportKey = "vice-life.lastBackupExport"

    public init() {}

    // MARK: Export

    /// Calls `engine.exportBackup`, writes the JSON to a temp file and
    /// returns its URL ready for `.fileExporter`.
    public func exportToURL(engine: any ViceEngine, appVersion: String) async throws -> URL {
        isBusy = true
        defer { isBusy = false }
        do {
            let json = try await engine.exportBackup(appVersion: appVersion)
            let filename = "vice-life-backup-\(Self.timestamp()).json"
            let dir = FileManager.default.temporaryDirectory
            let url = dir.appendingPathComponent(filename)
            try json.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch let error as BackupServiceError {
            throw error
        } catch {
            throw BackupServiceError.writeFailed(EngineErrorMapper.message(error))
        }
    }

    // MARK: Validate (read-only)

    /// Reads the file at `url` and parses the document header **without
    /// writing anything**. Returns a summary for the confirmation dialog.
    ///
    /// Note: checksum validation happens again inside `engine.importBackup`
    /// during `restore`; this pass is a fast pre-flight.
    public func validate(url: URL) async throws -> BackupValidationSummary {
        isBusy = true
        defer { isBusy = false }
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw BackupServiceError.readFailed(error.localizedDescription)
        }
        guard let data = text.data(using: .utf8) else {
            throw BackupServiceError.invalidDocument("codificación inválida")
        }
        do {
            let mirror = try JSONDecoder().decode(BackupDocumentMirror.self, from: data)
            return BackupValidationSummary(
                schemaVersion: mirror.schemaVersion,
                appVersion: mirror.appVersion,
                createdAt: mirror.createdAt,
                progressCount: mirror.counts.progress,
                favoriteCount: mirror.counts.favorites,
                noteCount: mirror.counts.notes,
                customMarkerCount: mirror.counts.customMarkers
            )
        } catch {
            throw BackupServiceError.invalidDocument("formato de documento no reconocido")
        }
    }

    // MARK: Restore

    /// Reads the JSON string at `url` and passes it to `engine.importBackup`.
    /// The engine validates checksum + counts and performs the merge.
    public func restore(
        engine: any ViceEngine,
        url: URL,
        overwriteProgress: Bool
    ) async throws -> BackupReportDto {
        isBusy = true
        defer { isBusy = false }
        let json: String
        do {
            json = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw BackupServiceError.readFailed(error.localizedDescription)
        }
        do {
            return try await engine.importBackup(json: json, overwriteProgress: overwriteProgress)
        } catch let error as BackupServiceError {
            throw error
        } catch {
            throw BackupServiceError.invalidDocument(EngineErrorMapper.message(error))
        }
    }

    // MARK: - Helpers

    private static func timestamp() -> String {
        "\(Int(Date().timeIntervalSince1970))"
    }
}
