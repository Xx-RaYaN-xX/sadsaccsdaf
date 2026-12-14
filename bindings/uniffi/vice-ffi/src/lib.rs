//! UniFFI bridge between the Rust core and the Swift app.
//!
//! Contract for `apps/ios` (Fase 3). Everything crossing the boundary is a plain
//! record (no borrowed types). All methods are synchronous; Swift wraps them in
//! its own concurrency off the main actor.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use vice_core::{CategoryGroup, ProgressState};
use vice_data::{import_catalog, Store};
use vice_progress::rollup;
use vice_search::SearchIndex;
use vice_spatial::{cluster_points, in_viewport, ClusterPoint};

// ---------- errors ----------

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum ViceError {
    #[error("io: {message}")]
    Io { message: String },
    #[error("data: {message}")]
    Data { message: String },
    #[error("unknown marker {marker_id}")]
    UnknownMarker { marker_id: String },
}

impl From<String> for ViceError {
    fn from(message: String) -> Self {
        ViceError::Data { message }
    }
}

// ---------- DTO records ----------

#[derive(Debug, Clone, uniffi::Record)]
pub struct CatalogCountsDto {
    pub categories: i64,
    pub markers: i64,
    pub vehicles: i64,
    pub lines: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct ImportReportDto {
    pub markers_imported: i64,
    pub categories_imported: i64,
    pub vehicles_imported: i64,
    pub lines_imported: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct CategoryDto {
    pub source_id: String,
    pub group: String,
    pub group_name_en: String,
    pub name_en: String,
    pub name_es: Option<String>,
    pub icon: String,
    pub progress_enabled: bool,
    pub marker_count: i64,
    pub found_count: i64,
    pub completed_count: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct MarkerSummary {
    pub source_id: String,
    pub category_id: String,
    pub group: String,
    pub name_en: String,
    pub name_es: Option<String>,
    pub x: f64,
    pub y: f64,
    pub east_dm: i64,
    pub north_dm: i64,
    pub progress_state: String,
    pub is_favorite: bool,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct MarkerDetail {
    pub summary: MarkerSummary,
    pub category_name_en: String,
    pub category_name_es: Option<String>,
    pub category_icon: String,
    pub description_en: Option<String>,
    pub description_es: Option<String>,
    pub detail_en: Option<String>,
    pub detail_es: Option<String>,
    pub extra_json: Option<String>,
    pub evidence: String,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct SpawnPointDto {
    pub x: f64,
    pub y: f64,
    pub east_dm: i64,
    pub north_dm: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct VehicleDto {
    pub source_id: String,
    pub name_en: String,
    pub name_es: Option<String>,
    pub family: String,
    pub page: String,
    pub standout_count: i64,
    pub spawn_points: Vec<SpawnPointDto>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct LineDto {
    pub source_id: String,
    pub points: Vec<SpawnPointDto>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct StatsDto {
    pub total: i64,
    pub pending: i64,
    pub found: i64,
    pub completed: i64,
    pub skipped: i64,
    pub favorites: i64,
    pub per_category: Vec<CategoryProgressDto>,
    pub per_group: Vec<GroupProgressDto>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct CategoryProgressDto {
    pub category_id: String,
    pub name_en: String,
    pub total: i64,
    pub found: i64,
    pub completed: i64,
    pub skipped: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct GroupProgressDto {
    pub group: String,
    pub total: i64,
    pub done: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct ProgressEventDto {
    pub from_state: String,
    pub to_state: String,
    pub happened_at: String,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct CustomMarkerDto {
    pub id: String,
    pub label: String,
    pub east_dm: i64,
    pub north_dm: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct NoteDto {
    pub id: String,
    pub marker_id: Option<String>,
    pub body: String,
    pub created_at: String,
    pub updated_at: String,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct BackupReportDto {
    pub progress: i64,
    pub favorites: i64,
    pub notes: i64,
    pub custom_markers: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct ClusterDto {
    pub representative_id: String,
    pub east_dm: i64,
    pub north_dm: i64,
    pub member_ids: Vec<String>,
}

// ---------- store handle ----------

#[derive(uniffi::Object)]
pub struct ViceStore {
    store: Mutex<Store>,
    search: Mutex<SearchIndex>,
    categories: Mutex<BTreeMap<String, CategoryDto>>,
}

#[uniffi::export]
impl ViceStore {
    /// Open (creating if needed) the SQLite database at `db_path`.
    #[uniffi::constructor]
    pub fn open(db_path: String) -> Result<Arc<Self>, ViceError> {
        let store =
            Store::open(&PathBuf::from(&db_path)).map_err(|m| ViceError::Io { message: m })?;
        Ok(Arc::new(Self {
            store: Mutex::new(store),
            search: Mutex::new(SearchIndex::default()),
            categories: Mutex::new(BTreeMap::new()),
        }))
    }

    /// In-memory database — tests and previews only.
    #[uniffi::constructor]
    pub fn open_in_memory() -> Result<Arc<Self>, ViceError> {
        let store = Store::open_in_memory().map_err(|m| ViceError::Io { message: m })?;
        Ok(Arc::new(Self {
            store: Mutex::new(store),
            search: Mutex::new(SearchIndex::default()),
            categories: Mutex::new(BTreeMap::new()),
        }))
    }

    /// Import the gta6map dump from `dir` and rebuild in-memory indexes.
    pub fn import_gta6map_dump(&self, dir: String) -> Result<ImportReportDto, ViceError> {
        let (catalog, _report) = import_catalog(&PathBuf::from(&dir)).map_err(ViceError::from)?;
        let dto = ImportReportDto {
            markers_imported: catalog.markers.len() as i64,
            categories_imported: catalog.categories.len() as i64,
            vehicles_imported: catalog.vehicles.len() as i64,
            lines_imported: catalog.lines.len() as i64,
        };
        let mut store = self.store.lock().unwrap();
        store.import_catalog(&catalog).map_err(ViceError::from)?;
        drop(store);

        let rows = self.load_marker_rows()?;
        let index = SearchIndex::build(
            &rows.iter().map(|(m, _, _)| m.clone()).collect::<Vec<_>>(),
            &{
                let s = self.store.lock().unwrap();
                s.load_categories().map_err(ViceError::from)?
            },
        );
        *self.search.lock().unwrap() = index;
        self.rebuild_category_cache()?;
        Ok(dto)
    }

    pub fn counts(&self) -> Result<CatalogCountsDto, ViceError> {
        let c = self
            .store
            .lock()
            .unwrap()
            .counts()
            .map_err(ViceError::from)?;
        Ok(CatalogCountsDto {
            categories: c.categories,
            markers: c.markers,
            vehicles: c.vehicles,
            lines: c.lines,
        })
    }

    pub fn categories(&self) -> Result<Vec<CategoryDto>, ViceError> {
        let cache = self.categories.lock().unwrap();
        Ok(cache.values().cloned().collect())
    }

    pub fn search(&self, query: String, limit: u32) -> Result<Vec<MarkerSummary>, ViceError> {
        let rows = self.load_marker_rows()?;
        let index = self.search.lock().unwrap();
        let hits = index.search(&query, limit as usize);
        let by_id: BTreeMap<&str, &(vice_core::Marker, ProgressState, bool)> =
            rows.iter().map(|r| (r.0.source_id.as_str(), r)).collect();
        Ok(hits
            .iter()
            .filter_map(|h| by_id.get(h.source_id.as_str()).map(|r| summarize(r)))
            .collect())
    }

    pub fn markers_in_category(
        &self,
        category_id: String,
    ) -> Result<Vec<MarkerSummary>, ViceError> {
        let rows = self.load_marker_rows()?;
        Ok(rows
            .iter()
            .filter(|r| r.0.category_id == category_id)
            .map(summarize)
            .collect())
    }

    pub fn markers_in_group(&self, group: String) -> Result<Vec<MarkerSummary>, ViceError> {
        let rows = self.load_marker_rows()?;
        Ok(rows
            .iter()
            .filter(|r| r.0.group == group)
            .map(summarize)
            .collect())
    }

    pub fn marker_detail(&self, marker_id: String) -> Result<MarkerDetail, ViceError> {
        let rows = self.load_marker_rows()?;
        let row = rows
            .iter()
            .find(|r| r.0.source_id == marker_id)
            .ok_or_else(|| ViceError::UnknownMarker {
                marker_id: marker_id.clone(),
            })?;
        let summary = summarize(row);
        let cat = self
            .categories
            .lock()
            .unwrap()
            .get(&row.0.category_id)
            .cloned();
        Ok(MarkerDetail {
            category_name_en: cat.as_ref().map(|c| c.name_en.clone()).unwrap_or_default(),
            category_name_es: cat.as_ref().and_then(|c| c.name_es.clone()),
            category_icon: cat.as_ref().map(|c| c.icon.clone()).unwrap_or_default(),
            description_en: row.0.description_en.clone(),
            description_es: row.0.description_es.clone(),
            detail_en: row.0.detail_en.clone(),
            detail_es: row.0.detail_es.clone(),
            extra_json: row
                .0
                .extra
                .as_ref()
                .map(|v| serde_json::to_string(v).unwrap_or_default()),
            evidence: "community".to_string(),
            summary,
        })
    }

    pub fn vehicles(&self) -> Result<Vec<VehicleDto>, ViceError> {
        let s = self.store.lock().unwrap();
        let vs = s.load_vehicles().map_err(ViceError::from)?;
        let adapter = vice_core::Gta6MapAdapter;
        let mut out = Vec::with_capacity(vs.len());
        for v in vs {
            let spawn_points = s
                .vehicle_spawns(&v.source_id)
                .map_err(ViceError::from)?
                .iter()
                .map(|p| {
                    let c = adapter.to_canonical(p);
                    SpawnPointDto {
                        x: p.x,
                        y: p.y,
                        east_dm: c.east_dm,
                        north_dm: c.north_dm,
                    }
                })
                .collect();
            out.push(VehicleDto {
                source_id: v.source_id,
                name_en: v.name_en,
                name_es: v.name_es,
                family: family_slug(&v.family).to_string(),
                page: v.page,
                standout_count: v.standout_count as i64,
                spawn_points,
            });
        }
        Ok(out)
    }

    pub fn lines(&self) -> Result<Vec<LineDto>, ViceError> {
        let s = self.store.lock().unwrap();
        let ls = s.load_lines().map_err(ViceError::from)?;
        Ok(ls
            .into_iter()
            .map(|l| LineDto {
                source_id: l.source_id,
                points: l
                    .points
                    .iter()
                    .map(|p| {
                        let c = vice_core::Gta6MapAdapter.to_canonical(p);
                        SpawnPointDto {
                            x: p.x,
                            y: p.y,
                            east_dm: c.east_dm,
                            north_dm: c.north_dm,
                        }
                    })
                    .collect(),
            })
            .collect())
    }

    pub fn set_progress(&self, marker_id: String, state: String) -> Result<String, ViceError> {
        let state = ProgressState::from_slug(&state).ok_or_else(|| ViceError::Data {
            message: format!("bad state {state}"),
        })?;
        let mut s = self.store.lock().unwrap();
        let prev = s.set_progress(&marker_id, state).map_err(ViceError::from)?;
        Ok(prev.as_slug().to_string())
    }

    pub fn progress_state(&self, marker_id: String) -> Result<String, ViceError> {
        let s = self.store.lock().unwrap();
        let st = s.progress_state(&marker_id).map_err(ViceError::from)?;
        Ok(st.as_slug().to_string())
    }

    pub fn progress_history(&self, marker_id: String) -> Result<Vec<ProgressEventDto>, ViceError> {
        let s = self.store.lock().unwrap();
        let rows = s.progress_history(&marker_id).map_err(ViceError::from)?;
        Ok(rows
            .into_iter()
            .map(|(from_state, to_state, happened_at)| ProgressEventDto {
                from_state,
                to_state,
                happened_at,
            })
            .collect())
    }

    pub fn stats(&self) -> Result<StatsDto, ViceError> {
        let rows = self.load_marker_rows()?;
        let ps = self
            .store
            .lock()
            .unwrap()
            .progress_stats()
            .map_err(ViceError::from)?;
        let roll = rollup(rows.iter().map(|r| {
            (
                r.0.category_id.as_str(),
                r.0.category_id.as_str(),
                r.0.group.as_str(),
                r.1,
            )
        }));
        Ok(StatsDto {
            total: ps.total,
            pending: ps.pending,
            found: ps.found,
            completed: ps.completed,
            skipped: ps.skipped,
            favorites: ps.favorites,
            per_category: roll
                .per_category
                .into_iter()
                .map(|c| CategoryProgressDto {
                    category_id: c.category_id,
                    name_en: c.name_en,
                    total: c.total as i64,
                    found: c.found as i64,
                    completed: c.completed as i64,
                    skipped: c.skipped as i64,
                })
                .collect(),
            per_group: roll
                .per_group
                .into_iter()
                .map(|g| GroupProgressDto {
                    group: g.group,
                    total: g.total as i64,
                    done: g.done as i64,
                })
                .collect(),
        })
    }

    pub fn toggle_favorite(&self, marker_id: String) -> Result<bool, ViceError> {
        let mut s = self.store.lock().unwrap();
        s.toggle_favorite(&marker_id).map_err(ViceError::from)
    }

    pub fn is_favorite(&self, marker_id: String) -> Result<bool, ViceError> {
        let s = self.store.lock().unwrap();
        s.is_favorite(&marker_id).map_err(ViceError::from)
    }

    pub fn add_custom_marker(
        &self,
        label: String,
        east_dm: i64,
        north_dm: i64,
    ) -> Result<CustomMarkerDto, ViceError> {
        let id = format!("cm-{}-{}", east_dm, north_dm);
        let mut s = self.store.lock().unwrap();
        s.add_custom_marker(&id, &label, east_dm, north_dm, "custom")
            .map_err(ViceError::from)?;
        Ok(CustomMarkerDto {
            id,
            label,
            east_dm,
            north_dm,
        })
    }

    pub fn add_note(&self, marker_id: Option<String>, body: String) -> Result<NoteDto, ViceError> {
        let ts = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_millis())
            .unwrap_or(0);
        let id = format!("note-{ts}");
        let stamp = format!("unix:{ts}");
        let mut s = self.store.lock().unwrap();
        s.add_note(&id, marker_id.as_deref(), &body)
            .map_err(ViceError::from)?;
        Ok(NoteDto {
            id,
            marker_id,
            body,
            created_at: stamp.clone(),
            updated_at: stamp,
        })
    }

    pub fn list_notes(&self) -> Result<Vec<NoteDto>, ViceError> {
        let s = self.store.lock().unwrap();
        Ok(s.list_notes()
            .map_err(ViceError::from)?
            .into_iter()
            .map(|(id, marker_id, body, created_at, updated_at)| NoteDto {
                id,
                marker_id,
                body,
                created_at,
                updated_at,
            })
            .collect())
    }

    pub fn list_custom_markers(&self) -> Result<Vec<CustomMarkerDto>, ViceError> {
        let s = self.store.lock().unwrap();
        Ok(s.list_custom_markers()
            .map_err(ViceError::from)?
            .into_iter()
            .map(|(id, label, east_dm, north_dm)| CustomMarkerDto {
                id,
                label,
                east_dm,
                north_dm,
            })
            .collect())
    }

    /// Serialize the personal layer as a versioned, checksummed JSON document.
    pub fn export_backup(&self, app_version: String) -> Result<String, ViceError> {
        let s = self.store.lock().unwrap();
        let progress = s
            .list_progress()
            .map_err(ViceError::from)?
            .into_iter()
            .map(
                |(marker_id, state, updated_at)| vice_backup::ProgressRecord {
                    marker_id,
                    state,
                    updated_at,
                },
            )
            .collect();
        let favorites = s
            .list_favorites()
            .map_err(ViceError::from)?
            .into_iter()
            .map(|(marker_id, created_at)| vice_backup::FavoriteRecord {
                marker_id,
                created_at,
            })
            .collect();
        let notes = s
            .list_notes()
            .map_err(ViceError::from)?
            .into_iter()
            .map(|(id, marker_id, body, created_at, updated_at)| vice_backup::NoteRecord {
                id,
                marker_id,
                body,
                revision: 1,
                created_at,
                updated_at,
            })
            .collect();
        let custom_markers = s
            .list_custom_markers()
            .map_err(ViceError::from)?
            .into_iter()
            .map(
                |(id, label, east_dm, north_dm)| vice_backup::CustomMarkerRecord {
                    id,
                    label,
                    east_dm,
                    north_dm,
                    created_at: String::new(),
                },
            )
            .collect();
        let doc =
            vice_backup::build_backup(progress, favorites, notes, custom_markers, &app_version);
        serde_json::to_string_pretty(&doc).map_err(|e| ViceError::Data {
            message: e.to_string(),
        })
    }

    /// Validate then merge a backup document into the store.
    /// `overwrite_progress` controls whether backup progress states replace local ones.
    pub fn import_backup(
        &self,
        json: String,
        overwrite_progress: bool,
    ) -> Result<BackupReportDto, ViceError> {
        let _validated =
            vice_backup::validate_backup(&json).map_err(|message| ViceError::Data { message })?;
        let doc: vice_backup::BackupDocument =
            serde_json::from_str(&json).map_err(|e| ViceError::Data {
                message: e.to_string(),
            })?;
        let mut s = self.store.lock().unwrap();

        let local_progress = s.list_progress().map_err(ViceError::from)?;
        let local_favs = s.list_favorites().map_err(ViceError::from)?;
        let local_notes = s.list_notes().map_err(ViceError::from)?;
        let local_cms = s.list_custom_markers().map_err(ViceError::from)?;
        let plan = vice_backup::plan_restore(
            &doc,
            &local_progress
                .iter()
                .map(
                    |(marker_id, state, updated_at)| vice_backup::ProgressRecord {
                        marker_id: marker_id.clone(),
                        state: state.clone(),
                        updated_at: updated_at.clone(),
                    },
                )
                .collect::<Vec<_>>(),
            &local_favs
                .iter()
                .map(|(marker_id, created_at)| vice_backup::FavoriteRecord {
                    marker_id: marker_id.clone(),
                    created_at: created_at.clone(),
                })
                .collect::<Vec<_>>(),
            &local_notes
                .iter()
                .map(
                    |(id, marker_id, body, created_at, updated_at)| vice_backup::NoteRecord {
                        id: id.clone(),
                        marker_id: marker_id.clone(),
                        body: body.clone(),
                        revision: 1,
                        created_at: created_at.clone(),
                        updated_at: updated_at.clone(),
                    },
                )
                .collect::<Vec<_>>(),
            &local_cms
                .iter()
                .map(
                    |(id, label, east_dm, north_dm)| vice_backup::CustomMarkerRecord {
                        id: id.clone(),
                        label: label.clone(),
                        east_dm: *east_dm,
                        north_dm: *north_dm,
                        created_at: String::new(),
                    },
                )
                .collect::<Vec<_>>(),
            vice_backup::BackupOptions { overwrite_progress },
        );

        for rec in &doc.progress {
            let local_state = s.progress_state(&rec.marker_id).map_err(ViceError::from)?;
            let incoming = ProgressState::from_slug(&rec.state).unwrap_or(ProgressState::Pending);
            let should_write = (overwrite_progress && local_state != incoming)
                || (!overwrite_progress
                    && local_state == ProgressState::Pending
                    && incoming != ProgressState::Pending);
            if should_write {
                s.set_progress(&rec.marker_id, incoming)
                    .map_err(ViceError::from)?;
            }
        }
        for fav in &doc.favorites {
            s.restore_favorite(&fav.marker_id, &fav.created_at)
                .map_err(ViceError::from)?;
        }
        for note in &doc.notes {
            s.restore_note(
                &note.id,
                note.marker_id.as_deref(),
                &note.body,
                i64::from(note.revision),
                &note.created_at,
                &note.updated_at,
            )
            .map_err(ViceError::from)?;
        }
        let existing_cms: std::collections::HashSet<String> =
            local_cms.iter().map(|(id, _, _, _)| id.clone()).collect();
        for cm in &doc.custom_markers {
            if existing_cms.contains(&cm.id) {
                continue;
            }
            s.add_custom_marker(&cm.id, &cm.label, cm.east_dm, cm.north_dm, "custom")
                .map_err(ViceError::from)?;
        }
        Ok(BackupReportDto {
            progress: plan.progress_writes as i64,
            favorites: plan.favorites_added as i64,
            notes: (plan.notes_added + plan.notes_updated) as i64,
            custom_markers: plan.custom_markers_added as i64,
        })
    }

    /// Grid-cluster the markers inside a canonical (decimetre) viewport.
    pub fn clusters_in_view(
        &self,
        east_min: i64,
        north_min: i64,
        east_max: i64,
        north_max: i64,
        cell_dm: i64,
    ) -> Result<Vec<ClusterDto>, ViceError> {
        let rows = self.load_marker_rows()?;
        let points: Vec<(ClusterPoint, String)> = rows
            .iter()
            .enumerate()
            .map(|(i, (m, _, _))| {
                (
                    ClusterPoint {
                        id: i as u64,
                        position: m.coord_canonical,
                    },
                    m.source_id.clone(),
                )
            })
            .collect();
        let visible: Vec<ClusterPoint> = in_viewport(
            &points.iter().map(|(p, _)| *p).collect::<Vec<_>>(),
            east_min,
            north_min,
            east_max,
            north_max,
        );
        Ok(cluster_points(&visible, cell_dm)
            .into_iter()
            .map(|c| {
                let rep = &points[c.representative_id as usize].1;
                ClusterDto {
                    representative_id: rep.clone(),
                    east_dm: c.representative.east_dm,
                    north_dm: c.representative.north_dm,
                    member_ids: c
                        .members
                        .iter()
                        .map(|&i| points[i as usize].1.clone())
                        .collect(),
                }
            })
            .collect())
    }
}

impl ViceStore {
    fn load_marker_rows(&self) -> Result<Vec<(vice_core::Marker, ProgressState, bool)>, ViceError> {
        self.store
            .lock()
            .unwrap()
            .load_markers()
            .map_err(ViceError::from)
    }

    fn rebuild_category_cache(&self) -> Result<(), ViceError> {
        let s = self.store.lock().unwrap();
        let cats = s.load_categories().map_err(ViceError::from)?;
        let rows = s.load_markers().map_err(ViceError::from)?;
        drop(s);
        let mut per_cat_found: BTreeMap<String, (i64, i64)> = BTreeMap::new();
        for (m, state, _) in &rows {
            let e = per_cat_found.entry(m.category_id.clone()).or_default();
            if *state != ProgressState::Pending {
                e.0 += 1;
            }
            if *state == ProgressState::Completed {
                e.1 += 1;
            }
        }
        let mut cache = self.categories.lock().unwrap();
        cache.clear();
        for c in cats {
            let (found, completed) = per_cat_found.get(&c.source_id).copied().unwrap_or_default();
            cache.insert(
                c.source_id.clone(),
                CategoryDto {
                    source_id: c.source_id,
                    group: group_slug(&c.group).to_string(),
                    group_name_en: c.group_name_en,
                    name_en: c.name_en,
                    name_es: c.name_es,
                    icon: c.icon,
                    progress_enabled: c.progress,
                    marker_count: c.marker_count as i64,
                    found_count: found,
                    completed_count: completed,
                },
            );
        }
        Ok(())
    }
}

fn summarize(row: &(vice_core::Marker, ProgressState, bool)) -> MarkerSummary {
    let (m, state, fav) = row;
    MarkerSummary {
        source_id: m.source_id.clone(),
        category_id: m.category_id.clone(),
        group: m.group.clone(),
        name_en: m.name_en.clone(),
        name_es: m.name_es.clone(),
        x: m.coord_original.x,
        y: m.coord_original.y,
        east_dm: m.coord_canonical.east_dm,
        north_dm: m.coord_canonical.north_dm,
        progress_state: state.as_slug().to_string(),
        is_favorite: *fav,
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

fn family_slug(f: &vice_core::VehicleFamily) -> &'static str {
    match f {
        vice_core::VehicleFamily::Car => "car",
        vice_core::VehicleFamily::Work => "work",
        vice_core::VehicleFamily::Boat => "boat",
        vice_core::VehicleFamily::Bike => "bike",
        vice_core::VehicleFamily::Air => "air",
        vice_core::VehicleFamily::Trailer => "trailer",
        vice_core::VehicleFamily::Other => "other",
    }
}

uniffi::setup_scaffolding!();
