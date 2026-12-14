//! SQLite persistence: schema migrations, catalog storage and the personal layer
//! (progress, favorites, notes, custom markers) with transactional writes.
//!
//! SQLite is the single source of truth on device. Every write that the user can
//! observe is committed atomically; crash recovery relies on WAL + transactional
//! progress updates.

use std::path::Path;

use rusqlite::{params, Connection, OptionalExtension, Transaction};
use vice_core::{
    Category, CategoryGroup, Evidence, Gta6MapAdapter, Line, Marker, ProgressState, RawPoint,
    Vehicle, VehicleFamily,
};

use crate::gta6map::{Catalog, ImportReport};

pub const SCHEMA_VERSION: i64 = 1;

const SCHEMA_SQL: &str = r#"
CREATE TABLE IF NOT EXISTS schema_migrations (
    version INTEGER PRIMARY KEY,
    applied_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS categories (
    source_id TEXT PRIMARY KEY,
    group_slug TEXT NOT NULL,
    group_name_en TEXT NOT NULL DEFAULT '',
    name_en TEXT NOT NULL,
    name_es TEXT,
    icon TEXT NOT NULL DEFAULT '',
    min_zoom REAL,
    progress INTEGER NOT NULL DEFAULT 0,
    marker_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS markers (
    source_id TEXT PRIMARY KEY,
    category_id TEXT NOT NULL,
    group_slug TEXT NOT NULL DEFAULT '',
    name_en TEXT NOT NULL DEFAULT '',
    name_es TEXT,
    description_en TEXT,
    description_es TEXT,
    detail_en TEXT,
    detail_es TEXT,
    extra_json TEXT,
    x REAL NOT NULL,
    y REAL NOT NULL,
    east_dm INTEGER NOT NULL,
    north_dm INTEGER NOT NULL,
    evidence TEXT NOT NULL DEFAULT 'community',
    FOREIGN KEY (category_id) REFERENCES categories(source_id)
);
CREATE INDEX IF NOT EXISTS idx_markers_category ON markers(category_id);
CREATE INDEX IF NOT EXISTS idx_markers_group ON markers(group_slug);
CREATE INDEX IF NOT EXISTS idx_markers_pos ON markers(east_dm, north_dm);

CREATE TABLE IF NOT EXISTS vehicles (
    source_id TEXT PRIMARY KEY,
    name_en TEXT NOT NULL DEFAULT '',
    name_es TEXT,
    family TEXT NOT NULL DEFAULT '',
    page TEXT NOT NULL DEFAULT '',
    standout_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS vehicle_spawns (
    vehicle_id TEXT NOT NULL,
    seq INTEGER NOT NULL,
    x REAL NOT NULL,
    y REAL NOT NULL,
    east_dm INTEGER NOT NULL,
    north_dm INTEGER NOT NULL,
    PRIMARY KEY (vehicle_id, seq),
    FOREIGN KEY (vehicle_id) REFERENCES vehicles(source_id)
);

CREATE TABLE IF NOT EXISTS lines (
    source_id TEXT PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS line_points (
    line_id TEXT NOT NULL,
    seq INTEGER NOT NULL,
    x REAL NOT NULL,
    y REAL NOT NULL,
    PRIMARY KEY (line_id, seq),
    FOREIGN KEY (line_id) REFERENCES lines(source_id)
);

CREATE TABLE IF NOT EXISTS progress (
    marker_id TEXT PRIMARY KEY,
    state TEXT NOT NULL DEFAULT 'pending',
    updated_at TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (marker_id) REFERENCES markers(source_id)
);

CREATE TABLE IF NOT EXISTS progress_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    marker_id TEXT NOT NULL,
    from_state TEXT NOT NULL,
    to_state TEXT NOT NULL,
    happened_at TEXT NOT NULL DEFAULT (datetime('now'))
);
CREATE INDEX IF NOT EXISTS idx_events_marker ON progress_events(marker_id);

CREATE TABLE IF NOT EXISTS favorites (
    marker_id TEXT PRIMARY KEY,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (marker_id) REFERENCES markers(source_id)
);

CREATE TABLE IF NOT EXISTS custom_markers (
    id TEXT PRIMARY KEY,
    label TEXT NOT NULL,
    east_dm INTEGER NOT NULL,
    north_dm INTEGER NOT NULL,
    icon_key TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS personal_notes (
    id TEXT PRIMARY KEY,
    marker_id TEXT,
    body TEXT NOT NULL,
    revision INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS app_meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"#;

#[derive(Debug)]
pub struct Store {
    conn: Connection,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CatalogCounts {
    pub categories: i64,
    pub markers: i64,
    pub vehicles: i64,
    pub lines: i64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgressStats {
    pub total: i64,
    pub pending: i64,
    pub found: i64,
    pub completed: i64,
    pub skipped: i64,
    pub favorites: i64,
}

impl Store {
    pub fn open(path: &Path) -> Result<Self, String> {
        let conn = Connection::open(path).map_err(|e| format!("open db: {e}"))?;
        Self::init(conn)
    }

    pub fn open_in_memory() -> Result<Self, String> {
        let conn = Connection::open_in_memory().map_err(|e| format!("open db: {e}"))?;
        Self::init(conn)
    }

    fn init(conn: Connection) -> Result<Self, String> {
        conn.execute_batch("PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;")
            .map_err(|e| format!("pragma: {e}"))?;
        conn.execute_batch(SCHEMA_SQL)
            .map_err(|e| format!("schema: {e}"))?;
        conn.execute(
            "INSERT OR IGNORE INTO schema_migrations (version) VALUES (?1)",
            params![SCHEMA_VERSION],
        )
        .map_err(|e| format!("migrate: {e}"))?;
        Ok(Self { conn })
    }

    /// Import a normalized catalog. Replaces catalog rows atomically; the personal
    /// layer (progress/favorites/notes) is preserved.
    pub fn import_catalog(&mut self, catalog: &Catalog) -> Result<ImportReport, String> {
        let tx = self.conn.transaction().map_err(|e| format!("tx: {e}"))?;
        tx.execute_batch(
            "DELETE FROM vehicle_spawns; DELETE FROM vehicles;
             DELETE FROM line_points; DELETE FROM lines;
             DELETE FROM progress_events; DELETE FROM progress; DELETE FROM favorites;
             DELETE FROM markers; DELETE FROM categories;",
        )
        .map_err(|e| format!("clear catalog: {e}"))?;

        for c in &catalog.categories {
            tx.execute(
                "INSERT INTO categories (source_id, group_slug, group_name_en, name_en, name_es,
                                        icon, min_zoom, progress, marker_count)
                 VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9)",
                params![
                    c.source_id,
                    group_slug(&c.group),
                    c.group_name_en,
                    c.name_en,
                    c.name_es,
                    c.icon,
                    c.min_zoom,
                    c.progress as i64,
                    c.marker_count as i64,
                ],
            )
            .map_err(|e| format!("insert category {}: {e}", c.source_id))?;
        }

        let adapter = Gta6MapAdapter;
        for m in &catalog.markers {
            let extra_json = m
                .extra
                .as_ref()
                .map(|v| serde_json::to_string(v).unwrap_or_default());
            tx.execute(
                "INSERT INTO markers (source_id, category_id, group_slug, name_en, name_es,
                                      description_en, description_es, detail_en, detail_es,
                                      extra_json, x, y, east_dm, north_dm, evidence)
                 VALUES (?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15)",
                params![
                    m.source_id,
                    m.category_id,
                    m.group,
                    m.name_en,
                    m.name_es,
                    m.description_en,
                    m.description_es,
                    m.detail_en,
                    m.detail_es,
                    extra_json,
                    m.coord_original.x,
                    m.coord_original.y,
                    m.coord_canonical.east_dm,
                    m.coord_canonical.north_dm,
                    evidence_slug(&m.evidence),
                ],
            )
            .map_err(|e| format!("insert marker {}: {e}", m.source_id))?;
        }

        for v in &catalog.vehicles {
            tx.execute(
                "INSERT INTO vehicles (source_id, name_en, name_es, family, page, standout_count)
                 VALUES (?1,?2,?3,?4,?5,?6)",
                params![
                    v.source_id,
                    v.name_en,
                    v.name_es,
                    family_slug(&v.family),
                    v.page,
                    v.standout_count as i64,
                ],
            )
            .map_err(|e| format!("insert vehicle {}: {e}", v.source_id))?;
            for (seq, raw) in v.spawn_points.iter().enumerate() {
                let c = adapter.to_canonical(raw);
                tx.execute(
                    "INSERT INTO vehicle_spawns (vehicle_id, seq, x, y, east_dm, north_dm)
                     VALUES (?1,?2,?3,?4,?5,?6)",
                    params![v.source_id, seq as i64, raw.x, raw.y, c.east_dm, c.north_dm],
                )
                .map_err(|e| format!("insert spawn {}:{}: {e}", v.source_id, seq))?;
            }
        }

        for l in &catalog.lines {
            tx.execute(
                "INSERT INTO lines (source_id) VALUES (?1)",
                params![l.source_id],
            )
            .map_err(|e| format!("insert line {}: {e}", l.source_id))?;
            for (seq, raw) in l.points.iter().enumerate() {
                tx.execute(
                    "INSERT INTO line_points (line_id, seq, x, y) VALUES (?1,?2,?3,?4)",
                    params![l.source_id, seq as i64, raw.x, raw.y],
                )
                .map_err(|e| format!("insert line point {}:{}: {e}", l.source_id, seq))?;
            }
        }

        tx.commit().map_err(|e| format!("commit: {e}"))?;
        Ok(ImportReport {
            markers_imported: catalog.markers.len(),
            categories_imported: catalog.categories.len(),
            vehicles_imported: catalog.vehicles.len(),
            ..Default::default()
        })
    }

    pub fn counts(&self) -> Result<CatalogCounts, String> {
        let one = |sql: &str| -> Result<i64, String> {
            self.conn
                .query_row(sql, [], |r| r.get(0))
                .map_err(|e| format!("count: {e}"))
        };
        Ok(CatalogCounts {
            categories: one("SELECT COUNT(*) FROM categories")?,
            markers: one("SELECT COUNT(*) FROM markers")?,
            vehicles: one("SELECT COUNT(*) FROM vehicles")?,
            lines: one("SELECT COUNT(*) FROM lines")?,
        })
    }

    // ---------- personal layer: progress ----------

    /// Set progress state transactionally; records history. Returns previous state.
    pub fn set_progress(
        &mut self,
        marker_id: &str,
        state: ProgressState,
    ) -> Result<ProgressState, String> {
        let tx = self.conn.transaction().map_err(|e| format!("tx: {e}"))?;
        let exists: Option<String> = tx
            .query_row(
                "SELECT source_id FROM markers WHERE source_id = ?1",
                params![marker_id],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("lookup: {e}"))?;
        if exists.is_none() {
            return Err(format!("unknown marker {marker_id}"));
        }
        let prev: String = tx
            .query_row(
                "SELECT state FROM progress WHERE marker_id = ?1",
                params![marker_id],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("lookup progress: {e}"))?
            .unwrap_or_else(|| "pending".to_string());
        let prev_state = ProgressState::from_slug(&prev).unwrap_or(ProgressState::Pending);
        tx.execute(
            "INSERT INTO progress (marker_id, state, updated_at) VALUES (?1, ?2, datetime('now'))
             ON CONFLICT(marker_id) DO UPDATE SET state = excluded.state, updated_at = excluded.updated_at",
            params![marker_id, state.as_slug()],
        )
        .map_err(|e| format!("upsert progress: {e}"))?;
        tx.execute(
            "INSERT INTO progress_events (marker_id, from_state, to_state) VALUES (?1, ?2, ?3)",
            params![marker_id, prev_state.as_slug(), state.as_slug()],
        )
        .map_err(|e| format!("event: {e}"))?;
        tx.commit().map_err(|e| format!("commit: {e}"))?;
        Ok(prev_state)
    }

    pub fn progress_state(&self, marker_id: &str) -> Result<ProgressState, String> {
        let slug: Option<String> = self
            .conn
            .query_row(
                "SELECT state FROM progress WHERE marker_id = ?1",
                params![marker_id],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| format!("query: {e}"))?;
        Ok(slug
            .and_then(|s| ProgressState::from_slug(&s))
            .unwrap_or(ProgressState::Pending))
    }

    /// Global counts. Untouched markers count as pending.
    pub fn progress_stats(&self) -> Result<ProgressStats, String> {
        let total: i64 = self
            .conn
            .query_row("SELECT COUNT(*) FROM markers", [], |r| r.get(0))
            .map_err(|e| e.to_string())?;
        let mut stats = ProgressStats {
            total,
            pending: total,
            found: 0,
            completed: 0,
            skipped: 0,
            favorites: 0,
        };
        let mut stmt = self
            .conn
            .prepare("SELECT state, COUNT(*) FROM progress GROUP BY state")
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, i64>(1)?)))
            .map_err(|e| e.to_string())?;
        let mut explicit_pending = 0i64;
        for row in rows {
            let (slug, n) = row.map_err(|e| e.to_string())?;
            match slug.as_str() {
                "pending" => explicit_pending += n,
                "found" => stats.found += n,
                "completed" => stats.completed += n,
                "skipped" => stats.skipped += n,
                _ => {}
            }
        }
        stats.pending = total - stats.found - stats.completed - stats.skipped;
        let _ = explicit_pending;
        stats.favorites = self
            .conn
            .query_row("SELECT COUNT(*) FROM favorites", [], |r| r.get(0))
            .map_err(|e| e.to_string())?;
        Ok(stats)
    }

    pub fn progress_history(
        &self,
        marker_id: &str,
    ) -> Result<Vec<(String, String, String)>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT from_state, to_state, happened_at FROM progress_events
                 WHERE marker_id = ?1 ORDER BY id",
            )
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map(params![marker_id], |r| {
                Ok((r.get(0)?, r.get(1)?, r.get(2)?))
            })
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    // ---------- favorites / notes / custom markers ----------

    /// Toggle favorite; returns new state. Unknown markers are rejected.
    pub fn toggle_favorite(&mut self, marker_id: &str) -> Result<bool, String> {
        let tx = self.conn.transaction().map_err(|e| e.to_string())?;
        let exists: Option<String> = tx
            .query_row(
                "SELECT source_id FROM markers WHERE source_id = ?1",
                params![marker_id],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| e.to_string())?;
        if exists.is_none() {
            return Err(format!("unknown marker {marker_id}"));
        }
        let existing: Option<String> = tx
            .query_row(
                "SELECT marker_id FROM favorites WHERE marker_id = ?1",
                params![marker_id],
                |r| r.get(0),
            )
            .optional()
            .map_err(|e| e.to_string())?;
        let now = if existing.is_some() {
            tx.execute(
                "DELETE FROM favorites WHERE marker_id = ?1",
                params![marker_id],
            )
            .map_err(|e| e.to_string())?;
            false
        } else {
            tx.execute(
                "INSERT INTO favorites (marker_id) VALUES (?1)",
                params![marker_id],
            )
            .map_err(|e| e.to_string())?;
            true
        };
        tx.commit().map_err(|e| e.to_string())?;
        Ok(now)
    }

    pub fn is_favorite(&self, marker_id: &str) -> Result<bool, String> {
        let n: i64 = self
            .conn
            .query_row(
                "SELECT COUNT(*) FROM favorites WHERE marker_id = ?1",
                params![marker_id],
                |r| r.get(0),
            )
            .map_err(|e| e.to_string())?;
        Ok(n > 0)
    }

    pub fn add_custom_marker(
        &mut self,
        id: &str,
        label: &str,
        east_dm: i64,
        north_dm: i64,
        icon_key: &str,
    ) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO custom_markers (id, label, east_dm, north_dm, icon_key) VALUES (?1,?2,?3,?4,?5)",
                params![id, label, east_dm, north_dm, icon_key],
            )
            .map_err(|e| e.to_string())?;
        Ok(())
    }

    pub fn add_note(
        &mut self,
        id: &str,
        marker_id: Option<&str>,
        body: &str,
    ) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO personal_notes (id, marker_id, body) VALUES (?1,?2,?3)",
                params![id, marker_id, body],
            )
            .map_err(|e| e.to_string())?;
        Ok(())
    }

    /// All personal notes: (id, marker_id, body, created_at, updated_at).
    pub fn list_notes(&self) -> Result<Vec<(String, Option<String>, String, String, String)>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, marker_id, body, created_at, updated_at FROM personal_notes ORDER BY created_at, id",
            )
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| {
                Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?, r.get(4)?))
            })
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    /// All custom markers: (id, label, east_dm, north_dm).
    pub fn list_custom_markers(&self) -> Result<Vec<(String, String, i64, i64)>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, label, east_dm, north_dm FROM custom_markers ORDER BY created_at, id",
            )
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get(3)?)))
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    /// Explicit progress rows: (marker_id, state, updated_at).
    pub fn list_progress(&self) -> Result<Vec<(String, String, String)>, String> {
        let mut stmt = self
            .conn
            .prepare("SELECT marker_id, state, updated_at FROM progress ORDER BY marker_id")
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    /// Favorites: (marker_id, created_at).
    pub fn list_favorites(&self) -> Result<Vec<(String, String)>, String> {
        let mut stmt = self
            .conn
            .prepare("SELECT marker_id, created_at FROM favorites ORDER BY marker_id")
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| Ok((r.get(0)?, r.get(1)?)))
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    /// Restore a favorite from a backup (insert if missing). Returns true if added.
    pub fn restore_favorite(&mut self, marker_id: &str, created_at: &str) -> Result<bool, String> {
        let n = self
            .conn
            .execute(
                "INSERT OR IGNORE INTO favorites (marker_id, created_at) VALUES (?1, ?2)",
                params![marker_id, created_at],
            )
            .map_err(|e| e.to_string())?;
        Ok(n > 0)
    }

    /// Restore/upsert a note from a backup (keeps backup timestamps).
    pub fn restore_note(
        &mut self,
        id: &str,
        marker_id: Option<&str>,
        body: &str,
        revision: i64,
        created_at: &str,
        updated_at: &str,
    ) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO personal_notes (id, marker_id, body, revision, created_at, updated_at)
                 VALUES (?1,?2,?3,?4,?5,?6)
                 ON CONFLICT(id) DO UPDATE SET
                    body = excluded.body, revision = excluded.revision,
                    updated_at = excluded.updated_at
                 WHERE excluded.updated_at >= personal_notes.updated_at",
                params![id, marker_id, body, revision, created_at, updated_at],
            )
            .map_err(|e| e.to_string())?;
        Ok(())
    }

    // ---------- read models for the UI ----------

    pub fn load_categories(&self) -> Result<Vec<Category>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT source_id, group_slug, group_name_en, name_en, name_es, icon, min_zoom, progress, marker_count
                 FROM categories ORDER BY rowid",
            )
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| {
                Ok(Category {
                    source_id: r.get(0)?,
                    group: CategoryGroup::from_slug(&r.get::<_, String>(1)?),
                    group_name_en: r.get(2)?,
                    name_en: r.get(3)?,
                    name_es: r.get(4)?,
                    icon: r.get(5)?,
                    min_zoom: r.get(6)?,
                    progress: r.get::<_, i64>(7)? != 0,
                    marker_count: r.get::<_, i64>(8)? as usize,
                })
            })
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    pub fn load_vehicles(&self) -> Result<Vec<Vehicle>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT source_id, name_en, name_es, family, page, standout_count FROM vehicles ORDER BY name_en",
            )
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map([], |r| {
                Ok(Vehicle {
                    source_id: r.get(0)?,
                    name_en: r.get(1)?,
                    name_es: r.get(2)?,
                    family: VehicleFamily::from_slug(&r.get::<_, String>(3)?),
                    page: r.get(4)?,
                    standout_count: r.get::<_, i64>(5)? as usize,
                    spawn_points: Vec::new(),
                    spawn_points_canonical: Vec::new(),
                    evidence: Evidence::Community,
                })
            })
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    /// Spawn points of one vehicle, in original coordinates.
    pub fn vehicle_spawns(&self, vehicle_id: &str) -> Result<Vec<RawPoint>, String> {
        let mut stmt = self
            .conn
            .prepare("SELECT x, y FROM vehicle_spawns WHERE vehicle_id = ?1 ORDER BY seq")
            .map_err(|e| e.to_string())?;
        let rows = stmt
            .query_map(params![vehicle_id], |r| {
                Ok(RawPoint::gta6map(r.get(0)?, r.get(1)?))
            })
            .map_err(|e| e.to_string())?;
        rows.collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())
    }

    pub fn load_lines(&self) -> Result<Vec<Line>, String> {
        let mut stmt = self
            .conn
            .prepare("SELECT source_id FROM lines ORDER BY source_id")
            .map_err(|e| e.to_string())?;
        let ids = stmt
            .query_map([], |r| r.get::<_, String>(0))
            .map_err(|e| e.to_string())?
            .collect::<Result<Vec<_>, _>>()
            .map_err(|e| e.to_string())?;
        let mut out = Vec::with_capacity(ids.len());
        for id in ids {
            let mut pts = self
                .conn
                .prepare("SELECT x, y FROM line_points WHERE line_id = ?1 ORDER BY seq")
                .map_err(|e| e.to_string())?;
            let points = pts
                .query_map(params![id], |r| Ok(RawPoint::gta6map(r.get(0)?, r.get(1)?)))
                .map_err(|e| e.to_string())?
                .collect::<Result<Vec<_>, _>>()
                .map_err(|e| e.to_string())?;
            out.push(Line {
                source_id: id,
                points,
            });
        }
        Ok(out)
    }

    /// All markers (summary fields + progress + favorite). Used to build the
    /// in-memory search index and map view models.
    pub fn load_markers(&self) -> Result<Vec<(Marker, ProgressState, bool)>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT m.source_id, m.category_id, m.group_slug, m.name_en, m.name_es,
                        m.description_en, m.description_es, m.detail_en, m.detail_es, m.extra_json,
                        m.x, m.y, m.evidence,
                        COALESCE(p.state, 'pending'),
                        CASE WHEN f.marker_id IS NULL THEN 0 ELSE 1 END
                 FROM markers m
                 LEFT JOIN progress p ON p.marker_id = m.source_id
                 LEFT JOIN favorites f ON f.marker_id = m.source_id",
            )
            .map_err(|e| e.to_string())?;
        let adapter = Gta6MapAdapter;
        let rows = stmt
            .query_map([], |r| {
                let extra_json: Option<String> = r.get(9)?;
                let raw = RawPoint::gta6map(r.get(10)?, r.get(11)?);
                Ok((
                    Marker {
                        source_id: r.get(0)?,
                        category_id: r.get(1)?,
                        group: r.get(2)?,
                        name_en: r.get(3)?,
                        name_es: r.get(4)?,
                        description_en: r.get(5)?,
                        description_es: r.get(6)?,
                        detail_en: r.get(7)?,
                        detail_es: r.get(8)?,
                        extra: extra_json.and_then(|s| serde_json::from_str(&s).ok()),
                        coord_canonical: adapter.to_canonical(&raw),
                        coord_original: raw,
                        evidence: Evidence::Community,
                    },
                    r.get::<_, String>(13)?,
                    r.get::<_, i64>(14)? != 0,
                ))
            })
            .map_err(|e| e.to_string())?;
        let mut out = Vec::new();
        for row in rows {
            let (marker, state_slug, fav) = row.map_err(|e| e.to_string())?;
            out.push((
                marker,
                ProgressState::from_slug(&state_slug).unwrap_or(ProgressState::Pending),
                fav,
            ));
        }
        Ok(out)
    }
}

fn group_slug(g: &CategoryGroup) -> &'static str {
    match g {
        CategoryGroup::Important => "important",
        CategoryGroup::Missions => "missions",
        CategoryGroup::Robberies => "robberies",
        CategoryGroup::Activities => "activities",
        CategoryGroup::Collectibles => "collectibles",
        CategoryGroup::Cards => "cards",
        CategoryGroup::Vehicles => "vehicles",
        CategoryGroup::Weapons => "weapons",
        CategoryGroup::Style => "style",
        CategoryGroup::FoodDrink => "food-drink",
        CategoryGroup::LocalPlaces => "local-places",
        CategoryGroup::Other => "other",
    }
}

fn family_slug(f: &VehicleFamily) -> &'static str {
    match f {
        VehicleFamily::Car => "car",
        VehicleFamily::Work => "work",
        VehicleFamily::Boat => "boat",
        VehicleFamily::Bike => "bike",
        VehicleFamily::Air => "air",
        VehicleFamily::Trailer => "trailer",
        VehicleFamily::Other => "other",
    }
}

fn evidence_slug(e: &Evidence) -> &'static str {
    match e {
        Evidence::Confirmed => "confirmed",
        Evidence::Approximate => "approximate",
        Evidence::Community => "community",
        Evidence::Unverified => "unverified",
        Evidence::Unknown => "unknown",
    }
}

// Silence unused warning for Transaction import used only in signatures via inference.
#[allow(unused)]
fn _tx_type(_: Transaction<'_>) {}
