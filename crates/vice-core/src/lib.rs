//! Domain model, identifiers, coordinate adapters, validation and shared types for VICE LIFE.
//!
//! Fase 1: core types + `gta6map`-plane → canonical coordinate adapter.
//! The catalog of record is the local gta6map dump (see `docs/DATA_SOURCES.md`).

pub mod coord;
pub mod model;

pub use coord::{CanonicalPoint, CoordSpace, Gta6MapAdapter, RawPoint, CANONICAL_BOUNDS};
pub use model::{
    Category, CategoryGroup, Evidence, Line, Marker, ProgressState, Vehicle, VehicleFamily,
};

/// Identity of this crate at the UniFFI boundary.
pub fn crate_identity() -> &'static str {
    "vice-core"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scaffold_is_wired() {
        assert_eq!(crate_identity(), "vice-core");
    }
}
