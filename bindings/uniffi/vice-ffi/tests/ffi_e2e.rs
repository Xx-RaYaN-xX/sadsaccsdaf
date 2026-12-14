//! End-to-end smoke test of the FFI facade against the real dump.

use std::path::PathBuf;

use vice_ffi::ViceStore;

fn dump_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("data")
        .join("raw")
        .join("gta6map")
}

#[test]
fn ffi_end_to_end() {
    let dir = dump_dir();
    if !dir.join("markers.json").exists() {
        eprintln!("dump not present, skipping");
        return;
    }
    let store = ViceStore::open_in_memory().expect("open");

    let report = store
        .import_gta6map_dump(dir.display().to_string())
        .expect("import");
    assert_eq!(report.markers_imported, 5538);
    assert_eq!(report.categories_imported, 110);
    assert_eq!(report.vehicles_imported, 255);

    let counts = store.counts().expect("counts");
    assert_eq!(counts.markers, 5538);

    let cats = store.categories().expect("categories");
    assert_eq!(cats.len(), 110);
    assert!(cats.iter().any(|c| c.source_id == "cocaine-flamingo"));

    let hits = store.search("flamingo".into(), 300).expect("search");
    assert!(!hits.is_empty());

    let flamingos = store
        .markers_in_category("cocaine-flamingo".into())
        .expect("category markers");
    assert_eq!(flamingos.len(), 124, "dump has 124 cocaine flamingos");

    let id = flamingos[0].source_id.clone();
    let detail = store.marker_detail(id.clone()).expect("detail");
    assert_eq!(detail.summary.source_id, id);
    assert!(detail.category_name_en.contains("Flamingo"));

    let prev = store
        .set_progress(id.clone(), "found".into())
        .expect("set progress");
    assert_eq!(prev, "pending");
    assert_eq!(store.progress_state(id.clone()).expect("state"), "found");
    let hist = store.progress_history(id.clone()).expect("history");
    assert_eq!(hist.len(), 1);

    assert!(store.toggle_favorite(id.clone()).expect("fav"));
    let stats = store.stats().expect("stats");
    assert_eq!(stats.total, 5538);
    assert_eq!(stats.found, 1);
    assert_eq!(stats.favorites, 1);

    let vehicles = store.vehicles().expect("vehicles");
    assert_eq!(vehicles.len(), 255);
    assert!(vehicles
        .iter()
        .any(|v| v.source_id == "cavalcade-xl" && v.spawn_points.len() == 9));

    let lines = store.lines().expect("lines");
    assert_eq!(lines.len(), 48);

    let marker = store
        .add_custom_marker("Mi sitio".into(), -23540, -55330)
        .expect("cm");
    assert_eq!(marker.label, "Mi sitio");
    let note = store
        .add_note(Some(id.clone()), "comprobar marina".into())
        .expect("note");
    assert_eq!(note.marker_id.as_deref(), Some(id.as_str()));

    let markers = store.list_custom_markers().expect("list cm");
    assert_eq!(markers.len(), 1);
    assert_eq!(markers[0].label, "Mi sitio");
    let notes = store.list_notes().expect("list notes");
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].body, "comprobar marina");
}
