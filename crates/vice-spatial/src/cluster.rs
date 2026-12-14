//! Viewport clustering: merges points that would overlap on screen so the map
//! stays readable and fast at low zoom. Pure functions — the renderer decides
//! pixel sizes; we work in world units.

use vice_core::CanonicalPoint;

/// One input point (canonical decimetres) with an opaque id.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ClusterPoint {
    pub id: u64,
    pub position: CanonicalPoint,
}

/// A cluster or a standalone point.
#[derive(Debug, Clone, PartialEq)]
pub struct Cluster {
    /// Representative point (first member, stable).
    pub representative: CanonicalPoint,
    pub representative_id: u64,
    pub members: Vec<u64>,
}

impl Cluster {
    pub fn len(&self) -> usize {
        self.members.len()
    }

    pub fn is_empty(&self) -> bool {
        self.members.is_empty()
    }

    pub fn is_singular(&self) -> bool {
        self.members.len() == 1
    }
}

/// Grid clustering in canonical decimetres.
///
/// `cell_dm` is the cluster cell edge in decimetres (i.e. how close points are
/// merged in world units × 10). Deterministic: cells are scanned in (x, y)
/// order; members keep input order.
pub fn cluster_points(points: &[ClusterPoint], cell_dm: i64) -> Vec<Cluster> {
    let cell = cell_dm.max(1);
    use std::collections::BTreeMap;
    let mut cells: BTreeMap<(i64, i64), Vec<usize>> = BTreeMap::new();
    for (i, p) in points.iter().enumerate() {
        let key = (
            p.position.east_dm.div_euclid(cell),
            p.position.north_dm.div_euclid(cell),
        );
        cells.entry(key).or_default().push(i);
    }
    cells
        .into_values()
        .map(|idxs| {
            let first = &points[idxs[0]];
            Cluster {
                representative: first.position,
                representative_id: first.id,
                members: idxs.iter().map(|&i| points[i].id).collect(),
            }
        })
        .collect()
}

/// Simple axis-aligned viewport filter on canonical points.
pub fn in_viewport(
    points: &[ClusterPoint],
    east_min: i64,
    north_min: i64,
    east_max: i64,
    north_max: i64,
) -> Vec<ClusterPoint> {
    points
        .iter()
        .copied()
        .filter(|p| {
            p.position.east_dm >= east_min
                && p.position.east_dm <= east_max
                && p.position.north_dm >= north_min
                && p.position.north_dm <= north_max
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pt(id: u64, east: i64, north: i64) -> ClusterPoint {
        ClusterPoint {
            id,
            position: CanonicalPoint {
                east_dm: east,
                north_dm: north,
            },
        }
    }

    #[test]
    fn merges_by_cell_and_keeps_singletons() {
        let pts = vec![pt(1, 0, 0), pt(2, 10, 10), pt(3, 5000, 5000)];
        let clusters = cluster_points(&pts, 100);
        assert_eq!(clusters.len(), 2);
        let big = clusters.iter().find(|c| c.len() == 2).unwrap();
        assert_eq!(big.members, vec![1, 2]);
        assert!(clusters
            .iter()
            .any(|c| c.is_singular() && c.representative_id == 3));
    }

    #[test]
    fn deterministic_order() {
        let pts: Vec<_> = (0..100u64)
            .map(|i| pt(i, ((i * 37) % 1000) as i64, ((i * 61) % 1000) as i64))
            .collect();
        let a = cluster_points(&pts, 250);
        let b = cluster_points(&pts, 250);
        assert_eq!(a, b);
        assert_eq!(
            a.iter().map(|c| c.len()).sum::<usize>(),
            100,
            "no points lost"
        );
    }

    #[test]
    fn viewport_filter() {
        let pts = vec![pt(1, 0, 0), pt(2, 1000, 1000), pt(3, -5000, -5000)];
        let vis = in_viewport(&pts, -100, -100, 1100, 1100);
        assert_eq!(vis.len(), 2);
    }
}
