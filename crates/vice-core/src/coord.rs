//! Coordinate spaces and the VICE LIFE canonical adapter.
//!
//! Leonida has no real-world lat/lon. Source datasets use planar map spaces.
//! Every point keeps its original values; canonical values are derived and labelled
//! with the transform id that produced them (see `docs/COORDINATES.md`).

use std::fmt;

/// Named coordinate spaces seen in source data.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum CoordSpace {
    /// Plane of the local gta6map dump (x east+, y north+), extents
    /// x ∈ [−9708, 2790], y ∈ [−8316, 9414]. Numerically equivalent to the
    /// `gtadb-ingame` community reconstruction space (calibration pending visual check).
    Gta6MapPlane,
}

impl fmt::Display for CoordSpace {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            CoordSpace::Gta6MapPlane => write!(f, "gta6map-plane"),
        }
    }
}

/// A raw source point, preserved verbatim.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct RawPoint {
    pub x: f64,
    pub y: f64,
    pub space: CoordSpace,
}

impl RawPoint {
    pub fn gta6map(x: f64, y: f64) -> Self {
        Self {
            x,
            y,
            space: CoordSpace::Gta6MapPlane,
        }
    }

    pub fn is_finite(&self) -> bool {
        self.x.is_finite() && self.y.is_finite()
    }
}

/// Canonical VICE LIFE point: integer decimetres, east+/north+.
/// Integer grid keeps spatial indexes and IDs stable across refactors.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct CanonicalPoint {
    pub east_dm: i64,
    pub north_dm: i64,
}

impl CanonicalPoint {
    pub fn to_raw_gta6map(&self) -> RawPoint {
        RawPoint::gta6map(self.east_dm as f64 / 10.0, self.north_dm as f64 / 10.0)
    }
}

/// Id of the transform applied; recorded per point for provenance.
pub const TRANSFORM_GTA6MAP_TO_CANONICAL_V1: &str = "gta6map->canonical@v1";

/// Declared bounds of the gta6map map plane in raw units.
///
/// Observed content: markers x ∈ [−9708, 2790] / y ∈ [−8316, 9414];
/// vehicle spawn points x ∈ [−9409, 2624] / y ∈ [−7424, 9429];
/// lines x ∈ [−8801, 1187] / y ∈ [−6164, 8346].
/// The declared plane is padded to cover the full GTADB basemap snapshot and
/// future content without renormalizing.
pub const GTA6MAP_PLANE_BOUNDS: ((f64, f64), (f64, f64)) =
    ((-12000.0, 5000.0), (-11000.0, 11000.0));

/// Canonical bounds in decimetres (same plane, ×10).
pub const CANONICAL_BOUNDS: ((i64, i64), (i64, i64)) = ((-120000, 50000), (-110000, 110000));

/// Adapter `gta6map-plane → vice-canonical`.
///
/// Transform `gta6map->canonical@v1`:
///   east_dm  = round(x × 10)
///   north_dm = round(y × 10)
/// (orientation already east+/north+ in the source plane).
#[derive(Debug, Default, Clone, Copy)]
pub struct Gta6MapAdapter;

impl Gta6MapAdapter {
    pub fn to_canonical(&self, raw: &RawPoint) -> CanonicalPoint {
        debug_assert_eq!(raw.space, CoordSpace::Gta6MapPlane);
        CanonicalPoint {
            east_dm: (raw.x * 10.0).round() as i64,
            north_dm: (raw.y * 10.0).round() as i64,
        }
    }

    /// Valid raw point: finite and inside the known map plane.
    pub fn is_valid(&self, raw: &RawPoint) -> bool {
        raw.is_finite()
            && raw.x >= GTA6MAP_PLANE_BOUNDS.0 .0
            && raw.x <= GTA6MAP_PLANE_BOUNDS.0 .1
            && raw.y >= GTA6MAP_PLANE_BOUNDS.1 .0
            && raw.y <= GTA6MAP_PLANE_BOUNDS.1 .1
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_gta6map_canonical() {
        let adapter = Gta6MapAdapter;
        for (x, y) in [
            (0.0, 0.0),
            (-9708.0, 9414.0),
            (1363.0, 2247.0),
            (-235.4, -553.3),
        ] {
            let raw = RawPoint::gta6map(x, y);
            let c = adapter.to_canonical(&raw);
            let back = c.to_raw_gta6map();
            assert!(
                (back.x - x).abs() < 0.05 && (back.y - y).abs() < 0.05,
                "roundtrip {x},{y}"
            );
        }
    }

    #[test]
    fn canonical_bounds_contain_observed_content() {
        let adapter = Gta6MapAdapter;
        // Worst-case observed content: markers + spawn points.
        for raw in [
            RawPoint::gta6map(-9708.0, -8316.0),
            RawPoint::gta6map(2790.0, 9429.0),
            RawPoint::gta6map(1363.0, 2247.0),
        ] {
            let c = adapter.to_canonical(&raw);
            assert!(c.east_dm >= CANONICAL_BOUNDS.0 .0 && c.east_dm <= CANONICAL_BOUNDS.0 .1);
            assert!(c.north_dm >= CANONICAL_BOUNDS.1 .0 && c.north_dm <= CANONICAL_BOUNDS.1 .1);
            assert!(adapter.is_valid(&raw));
        }
    }

    #[test]
    fn rejects_non_finite_and_out_of_plane() {
        let adapter = Gta6MapAdapter;
        assert!(!adapter.is_valid(&RawPoint::gta6map(f64::NAN, 0.0)));
        assert!(!adapter.is_valid(&RawPoint::gta6map(0.0, f64::INFINITY)));
        assert!(!adapter.is_valid(&RawPoint::gta6map(99_999.0, 0.0)));
        assert!(adapter.is_valid(&RawPoint::gta6map(-2354.0, -5533.0)));
    }
}
