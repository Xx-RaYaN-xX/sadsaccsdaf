//! Text search over the VICE LIFE catalog.
//!
//! Fase 1: in-memory token index over marker names/descriptions/categories with
//! accent-insensitive normalization and substring fallback. Target: < 100 ms
//! over the full dump (measured in tests, not claimed).

pub mod index;

pub use index::{normalize, SearchHit, SearchIndex};

pub fn crate_identity() -> &'static str {
    "vice-search"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scaffold_is_wired() {
        assert_eq!(crate_identity(), "vice-search");
    }
}
