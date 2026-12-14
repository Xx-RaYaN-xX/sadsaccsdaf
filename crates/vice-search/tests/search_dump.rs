//! Search behavior over the real gta6map dump (skipped if the dump is absent).

use std::path::PathBuf;
use std::time::Instant;

use vice_data::import_catalog;
use vice_search::SearchIndex;

fn dump_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("data")
        .join("raw")
        .join("gta6map")
}

#[test]
fn search_over_full_dump_is_fast_and_relevant() {
    let dir = dump_dir();
    if !dir.join("markers.json").exists() {
        eprintln!("dump not present, skipping");
        return;
    }
    let (catalog, report) = import_catalog(&dir).expect("import");
    let index = SearchIndex::build(&catalog.markers, &catalog.categories);
    assert_eq!(index.len(), report.markers_imported);

    let t0 = Instant::now();
    let hits = index.search("flamingo", 500);
    let elapsed = t0.elapsed();
    assert!(
        !hits.is_empty(),
        "'flamingo' should match cocaine flamingos"
    );
    assert!(
        elapsed.as_millis() < 100,
        "search took {} ms (target < 100 ms)",
        elapsed.as_millis()
    );

    // Spanish query with accents must match after normalization.
    let es = index.search("peluqueria", 50);
    assert!(
        !es.is_empty(),
        "'peluqueria' should match Spanish names/categories"
    );

    // Category slug searchable.
    let atm = index.search("atm", 500);
    assert!(
        atm.len() >= 100,
        "atm markers exist in dump, got {}",
        atm.len()
    );

    // Blank query returns nothing.
    assert!(index.search("", 10).is_empty());
}
