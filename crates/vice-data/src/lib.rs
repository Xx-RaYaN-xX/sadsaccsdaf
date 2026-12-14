//! Dataset import, normalization, deduplication and provenance tracking.
//!
//! Fase 1: importer for the local gta6map dump (catalog of record).

pub mod gta6map;
pub mod store;

pub use gta6map::{import_catalog, Catalog, ImportReport};
pub use store::{CatalogCounts, ProgressStats, Store};

pub fn crate_identity() -> &'static str {
    "vice-data"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scaffold_is_wired() {
        assert_eq!(crate_identity(), "vice-data");
    }
}
