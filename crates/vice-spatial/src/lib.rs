//! Spatial indexes, tile math, clustering and viewport queries for the map engine.

pub mod cluster;
pub mod tile;

pub use cluster::{cluster_points, in_viewport, Cluster, ClusterPoint};
pub use tile::{TileId, TileMath, TILE_SIZE, WORLD_MAX, WORLD_MIN};

pub fn crate_identity() -> &'static str {
    "vice-spatial"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scaffold_is_wired() {
        assert_eq!(crate_identity(), "vice-spatial");
    }
}
