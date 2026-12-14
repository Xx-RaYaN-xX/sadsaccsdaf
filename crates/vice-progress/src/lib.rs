//! Progress states, history rules, statistics and rollups.
//!
//! Pure domain logic: no I/O. Persistence is transactional in `vice-data::store`;
//! this crate computes the aggregations the UI shows (global, per category,
//! per group) and validates state transitions.

pub mod stats;

pub use stats::{rollup, CategoryProgress, GroupProgress, ProgressRollup};

use vice_core::ProgressState;

pub fn crate_identity() -> &'static str {
    "vice-progress"
}

/// A state change is only meaningful when it changes something.
pub fn is_meaningful_transition(from: ProgressState, to: ProgressState) -> bool {
    from != to
}

#[cfg(test)]
mod tests {
    use super::*;
    use vice_core::ProgressState::*;

    #[test]
    fn scaffold_is_wired() {
        assert_eq!(crate_identity(), "vice-progress");
    }

    #[test]
    fn transition_rules() {
        assert!(is_meaningful_transition(Pending, Found));
        assert!(!is_meaningful_transition(Found, Found));
        assert!(is_meaningful_transition(Found, Completed));
    }

    #[test]
    fn slugs_roundtrip() {
        for s in [Pending, Found, Completed, Skipped] {
            assert_eq!(ProgressState::from_slug(s.as_slug()), Some(s));
        }
        assert_eq!(ProgressState::from_slug("nope"), None);
    }
}
