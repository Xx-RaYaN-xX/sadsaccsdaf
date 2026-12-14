//! SQLite store behavior over the real gta6map dump (skipped if dump absent).

use std::path::PathBuf;

use vice_core::ProgressState;
use vice_data::{import_catalog, Store};

fn dump_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("data")
        .join("raw")
        .join("gta6map")
}

fn load_store() -> Option<Store> {
    let dir = dump_dir();
    if !dir.join("markers.json").exists() {
        eprintln!("dump not present, skipping");
        return None;
    }
    let (catalog, _) = import_catalog(&dir).expect("import");
    let mut store = Store::open_in_memory().expect("db");
    store.import_catalog(&catalog).expect("persist");
    Some(store)
}

#[test]
fn persists_full_catalog() {
    let Some(store) = load_store() else { return };
    let c = store.counts().expect("counts");
    assert_eq!(c.markers, 5538);
    assert_eq!(c.categories, 110);
    assert_eq!(c.vehicles, 255);
    assert_eq!(c.lines, 48);
}

#[test]
fn progress_is_transactional_and_has_history() {
    let Some(mut store) = load_store() else {
        return;
    };
    let id = "wyz2btby";
    // unknown marker rejected
    assert!(store.set_progress("nope", ProgressState::Found).is_err());
    assert_eq!(store.progress_state(id).unwrap(), ProgressState::Pending);

    let prev = store.set_progress(id, ProgressState::Found).unwrap();
    assert_eq!(prev, ProgressState::Pending);
    let prev = store.set_progress(id, ProgressState::Completed).unwrap();
    assert_eq!(prev, ProgressState::Found);

    assert_eq!(store.progress_state(id).unwrap(), ProgressState::Completed);
    let hist = store.progress_history(id).unwrap();
    assert_eq!(hist.len(), 2);
    assert_eq!(hist[0].0, "pending");
    assert_eq!(hist[0].1, "found");
    assert_eq!(hist[1].0, "found");
    assert_eq!(hist[1].1, "completed");
}

#[test]
fn stats_track_global_counts() {
    let Some(mut store) = load_store() else {
        return;
    };
    let before = store.progress_stats().unwrap();
    assert_eq!(before.total, 5538);
    assert_eq!(before.pending, 5538);
    assert_eq!(before.found, 0);

    store
        .set_progress("wyz2btby", ProgressState::Found)
        .unwrap();
    store
        .set_progress("hpw0kvs5", ProgressState::Completed)
        .unwrap();
    store.toggle_favorite("hpw0kvs5").unwrap();

    let after = store.progress_stats().unwrap();
    assert_eq!(after.found, 1);
    assert_eq!(after.completed, 1);
    assert_eq!(after.pending, 5536);
    assert_eq!(after.favorites, 1);
}

#[test]
fn favorites_toggle_and_notes() {
    let Some(mut store) = load_store() else {
        return;
    };
    assert!(!store.is_favorite("wyz2btby").unwrap());
    assert!(store.toggle_favorite("wyz2btby").unwrap());
    assert!(store.is_favorite("wyz2btby").unwrap());
    assert!(!store.toggle_favorite("wyz2btby").unwrap());

    store
        .add_note("n1", Some("wyz2btby"), "check the marina")
        .unwrap();
    store
        .add_custom_marker("cm1", "My spot", -23540, -55330, "custom")
        .unwrap();
}

#[test]
fn vehicle_spawns_roundtrip() {
    let Some(store) = load_store() else { return };
    let spawns = store.vehicle_spawns("cavalcade-xl").unwrap();
    assert_eq!(
        spawns.len(),
        9,
        "cavalcade-xl has 9 spawn points in the dump"
    );
}
