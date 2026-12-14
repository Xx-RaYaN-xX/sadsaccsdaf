import Foundation
import Observation

/// Session-scoped ledger of items created this session (optimistic UI aid).
/// Persistence and read-back live in the engine (`listCustomMarkers`/`listNotes`).
@MainActor
@Observable
public final class SessionLedger {
    public private(set) var customMarkers: [CustomMarkerDto] = []
    public private(set) var notes: [NoteDto] = []

    public func register(_ marker: CustomMarkerDto) {
        customMarkers.insert(marker, at: 0)
    }

    public func register(_ note: NoteDto) {
        notes.insert(note, at: 0)
    }
}

/// Root application state: engine handle + session ledger + bootstrap status.
@MainActor
@Observable
public final class AppState {
    public let engine: any ViceEngine
    public let ledger = SessionLedger()

    public enum Phase: Equatable {
        case bootstrapping
        case ready
        case failed(String)
    }

    public private(set) var phase: Phase = .bootstrapping

    public init(engine: any ViceEngine) {
        self.engine = engine
    }

    /// On launch: if the catalog is empty, import the bundled gta6map dump.
    /// Dump path: `Bundle.main.resourceURL/data/gta6map` (copied by the XcodeGen
    /// build phase from `data/raw/gta6map`; see docs/IOS_BUILD.md).
    public func bootstrap(resourceURL: URL?) async {
        phase = .bootstrapping
        do {
            let counts = try await engine.counts()
            if counts.markers == 0, let dumpDir = Self.dumpDirectory(resourceURL: resourceURL) {
                _ = try await engine.importGta6mapDump(dir: dumpDir.path)
            }
            phase = .ready
        } catch {
            phase = .failed(EngineErrorMapper.message(error))
        }
    }

    static func dumpDirectory(resourceURL: URL?) -> URL? {
        guard let resourceURL else { return nil }
        let primary = resourceURL.appendingPathComponent("data/gta6map", isDirectory: true)
        if FileManager.default.fileExists(atPath: primary.path) {
            return primary
        }
        // Fallback for a folder reference copied at the bundle root.
        let fallback = resourceURL.appendingPathComponent("gta6map", isDirectory: true)
        if FileManager.default.fileExists(atPath: fallback.path) {
            return fallback
        }
        return nil
    }

    /// Default on-disk database location (Application Support).
    public static func defaultDatabasePath() -> String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vice-life", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("vice.sqlite").path
    }
}
