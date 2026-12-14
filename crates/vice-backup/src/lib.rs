//! Export/import of the personal layer (progress, favorites, notes, custom
//! markers) as a versioned, checksummed JSON document.
//!
//! Design goals (Fase 6):
//! - Restoring never corrupts: validation happens **before** any write.
//! - Merges are additive per record with explicit conflict policy (newest
//!   `updated_at` wins for notes; progress states can be forced or merged).
//! - The catalog itself is NOT backed up (it is re-importable from the dump);
//!   only user-owned data travels.

pub mod schema;

pub use schema::{
    BackupDocument, BackupReport, CustomMarkerRecord, FavoriteRecord, NoteRecord, ProgressRecord,
    BACKUP_SCHEMA_VERSION,
};

use std::time::{SystemTime, UNIX_EPOCH};

use schema::Checksum;

/// Build a backup document from personal-layer rows.
pub fn build_backup(
    progress: Vec<ProgressRecord>,
    favorites: Vec<FavoriteRecord>,
    notes: Vec<NoteRecord>,
    custom_markers: Vec<CustomMarkerRecord>,
    app_version: &str,
) -> BackupDocument {
    let mut doc = BackupDocument {
        schema_version: BACKUP_SCHEMA_VERSION,
        app_version: app_version.to_string(),
        created_at: now_iso_like(),
        counts: BackupReport {
            progress: progress.len(),
            favorites: favorites.len(),
            notes: notes.len(),
            custom_markers: custom_markers.len(),
        },
        progress,
        favorites,
        notes,
        custom_markers,
        checksum: Checksum {
            sha_like: String::new(),
        },
    };
    doc.checksum.sha_like = checksum_of(&doc);
    doc
}

/// Validate a document before applying it. Returns the record counts on success.
pub fn validate_backup(text: &str) -> Result<BackupReport, String> {
    let doc: BackupDocument =
        serde_json::from_str(text).map_err(|e| format!("JSON inválido: {e}"))?;
    if doc.schema_version > BACKUP_SCHEMA_VERSION {
        return Err(format!(
            "esquema {} no soportado (máximo {})",
            doc.schema_version, BACKUP_SCHEMA_VERSION
        ));
    }
    let expected = checksum_of(&doc);
    // An empty checksum marks an unsigned document (e.g. a CloudKit sync
    // merge payload). A non-empty checksum must match — this is what protects
    // file restores against corruption or edits.
    if !doc.checksum.sha_like.is_empty() && doc.checksum.sha_like != expected {
        return Err("checksum del documento no coincide — archivo dañado o modificado".into());
    }
    let actual = BackupReport {
        progress: doc.progress.len(),
        favorites: doc.favorites.len(),
        notes: doc.notes.len(),
        custom_markers: doc.custom_markers.len(),
    };
    if actual != doc.counts {
        return Err("los recuentos declarados no coinciden con el contenido".into());
    }
    // Duplicate ids would make merges ambiguous.
    let dup = |ids: Vec<&str>| {
        let mut seen = std::collections::HashSet::new();
        ids.into_iter().any(|id| !seen.insert(id))
    };
    if dup(doc.progress.iter().map(|r| r.marker_id.as_str()).collect()) {
        return Err("progress con marker_id duplicados".into());
    }
    if dup(doc.notes.iter().map(|r| r.id.as_str()).collect()) {
        return Err("notes con id duplicados".into());
    }
    if dup(doc.custom_markers.iter().map(|r| r.id.as_str()).collect()) {
        return Err("custom_markers con id duplicados".into());
    }
    Ok(actual)
}

/// Merge policy for restoring a backup into an existing store.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct BackupOptions {
    /// When true, progress states in the backup overwrite local ones.
    /// When false, only local `pending` rows are filled from the backup.
    pub overwrite_progress: bool,
}

/// Result of a restore merge (what would change, per record class).
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct RestorePlan {
    pub progress_writes: usize,
    pub favorites_added: usize,
    pub notes_added: usize,
    pub notes_updated: usize,
    pub custom_markers_added: usize,
}

/// Plan a restore of `incoming` given current local rows. Pure — no I/O.
pub fn plan_restore(
    incoming: &BackupDocument,
    local_progress: &[ProgressRecord],
    local_favorites: &[FavoriteRecord],
    local_notes: &[NoteRecord],
    local_custom_markers: &[CustomMarkerRecord],
    options: BackupOptions,
) -> RestorePlan {
    let mut plan = RestorePlan::default();

    let local_prog: std::collections::HashMap<&str, &ProgressRecord> = local_progress
        .iter()
        .map(|r| (r.marker_id.as_str(), r))
        .collect();
    for inc in &incoming.progress {
        match local_prog.get(inc.marker_id.as_str()) {
            None => plan.progress_writes += 1,
            Some(local) => {
                let differs = local.state != inc.state;
                let fills_pending = local.state == "pending" && inc.state != "pending";
                if (options.overwrite_progress && differs) || fills_pending {
                    plan.progress_writes += 1;
                }
            }
        }
    }

    let favs: std::collections::HashSet<&str> = local_favorites
        .iter()
        .map(|r| r.marker_id.as_str())
        .collect();
    plan.favorites_added = incoming
        .favorites
        .iter()
        .filter(|r| !favs.contains(r.marker_id.as_str()))
        .count();

    let local_notes: std::collections::HashMap<&str, &NoteRecord> =
        local_notes.iter().map(|r| (r.id.as_str(), r)).collect();
    for inc in &incoming.notes {
        match local_notes.get(inc.id.as_str()) {
            None => plan.notes_added += 1,
            Some(local) => {
                if inc.updated_at > local.updated_at {
                    plan.notes_updated += 1;
                }
            }
        }
    }

    let cms: std::collections::HashSet<&str> =
        local_custom_markers.iter().map(|r| r.id.as_str()).collect();
    plan.custom_markers_added = incoming
        .custom_markers
        .iter()
        .filter(|r| !cms.contains(r.id.as_str()))
        .count();

    plan
}

/// Stable checksum over the document content (id-sorted JSON, checksum field
/// blanked). Not cryptographic — it detects corruption and edits, not attackers.
pub fn checksum_of(doc: &BackupDocument) -> String {
    let mut copy = doc.clone();
    copy.checksum = Checksum {
        sha_like: String::new(),
    };
    copy.progress.sort_by(|a, b| a.marker_id.cmp(&b.marker_id));
    copy.favorites.sort_by(|a, b| a.marker_id.cmp(&b.marker_id));
    copy.notes.sort_by(|a, b| a.id.cmp(&b.id));
    copy.custom_markers.sort_by(|a, b| a.id.cmp(&b.id));
    let json = serde_json::to_string(&copy).unwrap_or_default();
    // FNV-1a 64 — dependency-free, deterministic across platforms.
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for b in json.as_bytes() {
        hash ^= u64::from(*b);
        hash = hash.wrapping_mul(0x0000_0100_0000_01b3);
    }
    format!("fnv1a64:{hash:016x}")
}

fn now_iso_like() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    format!("unix:{secs}")
}
