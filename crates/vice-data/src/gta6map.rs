//! Importer for the local gta6map dump (`data/raw/gta6map/`).
//!
//! Source schema (verified against the dump, 2026-12-14):
//!
//! ```text
//! markers.json     [{id, name_en, name_es, category, group, x, y,
//!                     description_en, description_es, detail_en, detail_es, extra}]
//! categories.json  [{id, group, group_name_en, name_en, name_es, icon,
//!                     min_zoom, progress, marker_count}]
//! vehicles.json    [{key, name_en, name_es, family, page, standout_count,
//!                     spawn_points: [[x, y], …]}]
//! lines.json       {id: [[x, y], …], …}
//! ```
//!
//! The import is pure and non-destructive: original coordinates are preserved
//! verbatim and canonical coordinates are derived via the documented adapter.

use std::collections::HashMap;
use std::fs;
use std::path::Path;

use serde::Deserialize;
use vice_core::{
    CanonicalPoint, Category, CategoryGroup, Evidence, Gta6MapAdapter, Line, Marker, RawPoint,
    Vehicle, VehicleFamily,
};

#[derive(Debug, Deserialize)]
struct RawMarker {
    id: String,
    name_en: Option<String>,
    name_es: Option<String>,
    category: String,
    group: Option<String>,
    x: f64,
    y: f64,
    description_en: Option<String>,
    description_es: Option<String>,
    detail_en: Option<String>,
    detail_es: Option<String>,
    extra: Option<serde_json::Value>,
}

#[derive(Debug, Deserialize)]
struct RawCategory {
    id: String,
    group: String,
    group_name_en: Option<String>,
    name_en: String,
    name_es: Option<String>,
    icon: Option<String>,
    min_zoom: Option<f64>,
    progress: Option<bool>,
    marker_count: Option<usize>,
}

#[derive(Debug, Deserialize)]
struct RawVehicle {
    key: String,
    name_en: Option<String>,
    name_es: Option<String>,
    family: Option<String>,
    page: Option<String>,
    standout_count: Option<usize>,
    spawn_points: Option<Vec<[f64; 2]>>,
}

/// Normalized catalog produced from the dump.
#[derive(Debug, Default)]
pub struct Catalog {
    pub categories: Vec<Category>,
    pub markers: Vec<Marker>,
    pub vehicles: Vec<Vehicle>,
    pub lines: Vec<Line>,
}

/// Import-time validation report. Counts here are facts about the data, not claims.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ImportReport {
    pub markers_total: usize,
    pub markers_imported: usize,
    pub markers_without_name: usize,
    pub markers_out_of_plane: usize,
    pub categories_total: usize,
    pub categories_imported: usize,
    pub unknown_category_refs: Vec<String>,
    pub vehicles_total: usize,
    pub vehicles_imported: usize,
    pub spawn_points_total: usize,
    pub spawn_points_out_of_plane: usize,
    pub lines_total: usize,
    pub duplicate_marker_ids: usize,
}

/// Read `dir` (the `gta6map` dump data folder) and build the normalized catalog.
pub fn import_catalog(dir: &Path) -> Result<(Catalog, ImportReport), String> {
    let adapter = Gta6MapAdapter;
    let mut report = ImportReport::default();

    let raw_markers: Vec<RawMarker> = read_json(&dir.join("markers.json"))?;
    let raw_categories: Vec<RawCategory> = read_json(&dir.join("categories.json"))?;
    let raw_vehicles: Vec<RawVehicle> = read_json(&dir.join("vehicles.json"))?;
    let raw_lines: HashMap<String, Vec<[f64; 2]>> = read_json(&dir.join("lines.json"))?;

    report.markers_total = raw_markers.len();
    report.categories_total = raw_categories.len();
    report.vehicles_total = raw_vehicles.len();
    report.lines_total = raw_lines.len();

    // Categories first — markers reference them by id.
    let mut category_ids = std::collections::HashSet::new();
    let mut catalog = Catalog::default();
    for rc in raw_categories {
        category_ids.insert(rc.id.clone());
        catalog.categories.push(Category {
            source_id: rc.id,
            group: CategoryGroup::from_slug(&rc.group),
            group_name_en: rc.group_name_en.unwrap_or_default(),
            name_en: rc.name_en,
            name_es: rc.name_es,
            icon: rc.icon.unwrap_or_default(),
            min_zoom: rc.min_zoom,
            progress: rc.progress.unwrap_or(false),
            marker_count: rc.marker_count.unwrap_or(0),
        });
    }
    report.categories_imported = catalog.categories.len();

    let mut seen_marker_ids = std::collections::HashSet::new();
    for rm in raw_markers {
        if !seen_marker_ids.insert(rm.id.clone()) {
            report.duplicate_marker_ids += 1;
            continue;
        }
        if rm.name_en.is_none() && rm.name_es.is_none() {
            report.markers_without_name += 1;
        }
        if !category_ids.contains(&rm.category) {
            report.unknown_category_refs.push(rm.category.clone());
        }
        let raw = RawPoint::gta6map(rm.x, rm.y);
        if !adapter.is_valid(&raw) {
            report.markers_out_of_plane += 1;
            continue;
        }
        catalog.markers.push(Marker {
            source_id: rm.id,
            category_id: rm.category,
            group: rm.group.unwrap_or_default(),
            name_en: rm.name_en.unwrap_or_default(),
            name_es: rm.name_es,
            description_en: rm.description_en,
            description_es: rm.description_es,
            detail_en: rm.detail_en,
            detail_es: rm.detail_es,
            extra: rm.extra,
            coord_original: raw,
            coord_canonical: adapter.to_canonical(&raw),
            evidence: Evidence::Community,
        });
    }
    report.markers_imported = catalog.markers.len();

    for rv in raw_vehicles {
        let mut points = Vec::new();
        let mut points_canonical: Vec<CanonicalPoint> = Vec::new();
        for [x, y] in rv.spawn_points.unwrap_or_default() {
            report.spawn_points_total += 1;
            let raw = RawPoint::gta6map(x, y);
            if !adapter.is_valid(&raw) {
                report.spawn_points_out_of_plane += 1;
                continue;
            }
            points_canonical.push(adapter.to_canonical(&raw));
            points.push(raw);
        }
        catalog.vehicles.push(Vehicle {
            source_id: rv.key,
            name_en: rv.name_en.unwrap_or_default(),
            name_es: rv.name_es,
            family: VehicleFamily::from_slug(rv.family.as_deref().unwrap_or("")),
            page: rv.page.unwrap_or_default(),
            standout_count: rv.standout_count.unwrap_or(0),
            spawn_points: points,
            spawn_points_canonical: points_canonical,
            evidence: Evidence::Community,
        });
    }
    report.vehicles_imported = catalog.vehicles.len();

    for (id, pts) in raw_lines {
        catalog.lines.push(Line {
            source_id: id,
            points: pts
                .into_iter()
                .map(|[x, y]| RawPoint::gta6map(x, y))
                .collect(),
        });
    }
    catalog.lines.sort_by(|a, b| a.source_id.cmp(&b.source_id));

    Ok((catalog, report))
}

fn read_json<T: serde::de::DeserializeOwned>(path: &Path) -> Result<T, String> {
    let text = fs::read_to_string(path).map_err(|e| format!("read {}: {e}", path.display()))?;
    serde_json::from_str(&text).map_err(|e| format!("parse {}: {e}", path.display()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::path::PathBuf;

    fn dump_dir() -> PathBuf {
        // crates/vice-data -> workspace root -> data/raw/gta6map
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("data")
            .join("raw")
            .join("gta6map")
    }

    #[test]
    fn imports_full_dump_with_expected_counts() {
        let dir = dump_dir();
        if !dir.join("markers.json").exists() {
            eprintln!("dump not present at {}, skipping", dir.display());
            return;
        }
        let (catalog, report) = import_catalog(&dir).expect("import");
        assert_eq!(report.markers_total, 5538, "dump marker count");
        assert_eq!(report.categories_total, 110, "dump category count");
        assert_eq!(report.vehicles_total, 255, "dump vehicle count");
        assert_eq!(report.lines_total, 48, "dump line count");
        assert_eq!(
            report.markers_imported,
            report.markers_total - report.markers_out_of_plane
        );
        assert_eq!(report.duplicate_marker_ids, 0);
        assert_eq!(
            report.markers_out_of_plane, 0,
            "all markers should be in-plane"
        );
        assert_eq!(report.categories_imported, 110);
        assert_eq!(catalog.markers.len(), 5538);
        assert_eq!(catalog.vehicles.len(), 255);
        assert!(report.spawn_points_total > 0);
        assert_eq!(
            report.spawn_points_out_of_plane, 0,
            "all spawn points in dump are in-plane"
        );
    }

    #[test]
    fn preserves_source_ids_and_coordinates() {
        let dir = dump_dir();
        if !dir.join("markers.json").exists() {
            return;
        }
        let (catalog, _) = import_catalog(&dir).expect("import");
        let flamingo = catalog
            .markers
            .iter()
            .find(|m| m.category_id == "cocaine-flamingo")
            .expect("a flamingo exists");
        // Original coordinate preserved verbatim alongside canonical.
        let c = flamingo.coord_canonical;
        let back = c.to_raw_gta6map();
        assert!((back.x - flamingo.coord_original.x).abs() < 0.05);
        assert!((back.y - flamingo.coord_original.y).abs() < 0.05);
        assert!(!flamingo.source_id.is_empty());
    }

    #[test]
    fn categories_cover_marker_references() {
        let dir = dump_dir();
        if !dir.join("markers.json").exists() {
            return;
        }
        let (catalog, report) = import_catalog(&dir).expect("import");
        assert!(
            report.unknown_category_refs.is_empty(),
            "markers reference only known categories: {:?}",
            &report.unknown_category_refs[..report.unknown_category_refs.len().min(5)]
        );
        let progress_categories = catalog.categories.iter().filter(|c| c.progress).count();
        assert_eq!(progress_categories, 71, "progress-enabled categories");
    }
}
