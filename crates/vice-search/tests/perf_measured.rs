//! Measured performance of core paths over the real dump.
//! These tests PRINT timings (they are measurements, not claims); they assert
//! only the generous engineering targets from the brief.

use std::path::PathBuf;
use std::time::Instant;

use vice_data::import_catalog;
use vice_search::SearchIndex;
use vice_spatial::{cluster_points, in_viewport, ClusterPoint};

fn dump_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("data")
        .join("raw")
        .join("gta6map")
}

#[test]
fn measured_import_search_cluster_targets() {
    let dir = dump_dir();
    if !dir.join("markers.json").exists() {
        eprintln!("dump not present, skipping");
        return;
    }

    let t0 = Instant::now();
    let (catalog, _) = import_catalog(&dir).expect("import");
    let import_ms = t0.elapsed().as_millis();
    println!(
        "MEASURED import_catalog: {import_ms} ms for {} markers",
        catalog.markers.len()
    );

    let t1 = Instant::now();
    let index = SearchIndex::build(&catalog.markers, &catalog.categories);
    let build_ms = t1.elapsed().as_millis();
    println!("MEASURED search index build: {build_ms} ms");

    let t2 = Instant::now();
    let hits = index.search("flamingo", 300);
    let search_ms = t2.elapsed().as_millis();
    println!(
        "MEASURED search 'flamingo': {search_ms} ms ({} hits)",
        hits.len()
    );

    let points: Vec<ClusterPoint> = catalog
        .markers
        .iter()
        .enumerate()
        .map(|(i, m)| ClusterPoint {
            id: i as u64,
            position: m.coord_canonical,
        })
        .collect();

    let t3 = Instant::now();
    let visible = in_viewport(&points, -50000, -50000, 50000, 50000);
    let clusters = cluster_points(&visible, 2000);
    let cluster_ms = t3.elapsed().as_millis();
    println!(
        "MEASURED viewport+cluster ({} visible → {} clusters): {cluster_ms} ms",
        visible.len(),
        clusters.len()
    );

    // Engineering targets (brief): search < 100 ms. Generous import/cluster bounds.
    assert!(
        search_ms < 100,
        "search over catalog target violated: {search_ms} ms"
    );
    assert!(
        cluster_ms < 100,
        "cluster pass target violated: {cluster_ms} ms"
    );
    assert!(
        import_ms < 30_000,
        "import pathologically slow: {import_ms} ms"
    );
}
