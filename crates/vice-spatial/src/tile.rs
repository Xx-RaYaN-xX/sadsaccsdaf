//! Tile pyramid math for the GTADB "day" basemap.
//!
//! Verified against `maps/tiles.py` in rolux/gtadb.org (CC BY 4.0 data; this is
//! re-implemented math, not copied code):
//! - The map plane is the square `[-16384, 16384]²` in `gta6map-plane` units
//!   (gtadb-ingame; the same space as the marker catalog).
//! - 7 levels, z = 0..6, tile size 256 px.
//! - Tiles per side at level z: `n = 2^(z + 2)` (z=0 → 4×4 tiles = whole map
//!   in 1024×1024 px; z=5 → exactly 1 px per map unit).
//! - Units per tile side: `2^(13 - z)`.
//! - File naming (from the gtadb repo): `{z}/{z},{ty},{tx}.png` where `tx` is
//!   the column and `ty` the row **from the top** (image order).
//!
//! World rect of tile (z, tx, ty):
//!   x_min = WORLD_MIN + tx · u
//!   y_max = WORLD_MAX − ty · u        (y grows north; ty grows south)
//!   u     = 2^(13 − z)

/// Min/max world units of the tile plane (inclusive bounds used for clamping).
pub const WORLD_MIN: f64 = -16384.0;
pub const WORLD_MAX: f64 = 16384.0;

/// Tile edge in pixels (gtadb tiles are 256 px).
pub const TILE_SIZE: u32 = 256;

/// Maximum zoom level of the pyramid (z = 6 covers 0.5 units/px).
pub const MAX_ZOOM: u8 = 6;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct TileId {
    pub z: u8,
    pub tx: u32,
    pub ty: u32,
}

impl TileId {
    /// Path fragment matching the gtadb folder layout: `{z}/{z},{ty},{tx}`.
    pub fn file_stem(&self) -> String {
        format!("{},{},{}", self.z, self.ty, self.tx)
    }
}

/// Stateless tile math over the gta6map-plane.
#[derive(Debug, Default, Clone, Copy)]
pub struct TileMath;

impl TileMath {
    /// Map units covered by one tile edge at level `z`.
    pub fn units_per_tile(z: u8) -> f64 {
        (1u64 << (13 - z.min(13) as u64)) as f64
    }

    /// Tiles per side at level `z` (4 at z=0 … 128 at z=5, 256 at z=6).
    pub fn tiles_per_side(z: u8) -> u32 {
        1u32 << (z as u32 + 2)
    }

    /// World rect `(x_min, y_min, x_max, y_max)` covered by a tile.
    pub fn tile_rect(&self, id: TileId) -> (f64, f64, f64, f64) {
        let u = Self::units_per_tile(id.z);
        let x_min = WORLD_MIN + f64::from(id.tx) * u;
        let y_max = WORLD_MAX - f64::from(id.ty) * u;
        (x_min, y_max - u, x_min + u, y_max)
    }

    /// The tile containing a world point at level `z`.
    pub fn tile_for_point(&self, z: u8, x: f64, y: f64) -> TileId {
        let u = Self::units_per_tile(z);
        let n = Self::tiles_per_side(z);
        let tx = (((x - WORLD_MIN) / u).floor() as i64).clamp(0, i64::from(n) - 1);
        let ty = (((WORLD_MAX - y) / u).floor() as i64).clamp(0, i64::from(n) - 1);
        TileId {
            z,
            tx: tx as u32,
            ty: ty as u32,
        }
    }

    /// All tiles covering the world rect at level `z` (row-major, clipped to pyramid).
    pub fn tiles_covering(
        &self,
        z: u8,
        x_min: f64,
        y_min: f64,
        x_max: f64,
        y_max: f64,
    ) -> Vec<TileId> {
        let u = Self::units_per_tile(z);
        let n = i64::from(Self::tiles_per_side(z));
        let clamp = |v: i64| v.clamp(0, n - 1);
        let tx0 = clamp(((x_min - WORLD_MIN) / u).floor() as i64);
        let tx1 = clamp(((x_max - WORLD_MIN) / u).floor() as i64);
        // ty grows toward south: larger world y → smaller ty.
        let ty0 = clamp(((WORLD_MAX - y_max) / u).floor() as i64);
        let ty1 = clamp(((WORLD_MAX - y_min) / u).floor() as i64);
        let mut out = Vec::new();
        for ty in ty0..=ty1 {
            for tx in tx0..=tx1 {
                out.push(TileId {
                    z,
                    tx: tx as u32,
                    ty: ty as u32,
                });
            }
        }
        out
    }

    /// Best zoom level for a viewport width in world units and pixel width,
    /// clamped to the pyramid. Picks the level whose units/px best fits.
    pub fn zoom_for_span(&self, world_span: f64, pixels: f64) -> u8 {
        let target_mpp = (world_span / pixels.max(1.0)).max(1e-9);
        // mpp(z) = 32768 / (tiles_per_side(z) * 256) = 2^(5 - z)
        let z = (5.0 - target_mpp.log2()).round();
        (z.clamp(0.0, f64::from(MAX_ZOOM))) as u8
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn level_geometry_matches_source_script() {
        // z=0: 4 tiles/side, 8192 units each, whole map = 1024 px.
        assert_eq!(TileMath::tiles_per_side(0), 4);
        assert_eq!(TileMath::units_per_tile(0), 8192.0);
        // z=5: 128 tiles/side, 256 units each → 1 px per unit.
        assert_eq!(TileMath::tiles_per_side(5), 128);
        assert_eq!(TileMath::units_per_tile(5), 256.0);
    }

    #[test]
    fn tile_rect_roundtrip() {
        let t = TileMath;
        let id = TileId {
            z: 5,
            tx: 82,
            ty: 70,
        };
        let (x0, y0, x1, y1) = t.tile_rect(id);
        assert!(x1 > x0 && y1 > y0);
        let center = ((x0 + x1) / 2.0, (y0 + y1) / 2.0);
        let back = t.tile_for_point(5, center.0, center.1);
        assert_eq!(back, id);
    }

    #[test]
    fn file_stem_layout() {
        assert_eq!(
            TileId {
                z: 5,
                tx: 12,
                ty: 70
            }
            .file_stem(),
            "5,70,12"
        );
    }

    #[test]
    fn covering_is_contiguous_and_clamped() {
        let t = TileMath;
        let tiles = t.tiles_covering(5, -1000.0, -1000.0, 1000.0, 1000.0);
        assert!(!tiles.is_empty());
        // 2000 units / 256 units-per-tile → 8..9 tiles per side.
        assert!(
            tiles.len() >= 64 && tiles.len() <= 100,
            "got {}",
            tiles.len()
        );
        for id in &tiles {
            assert!(id.tx < 128 && id.ty < 128);
        }
        // Far-out-of-plane rect clamps instead of panicking.
        let clamped = t.tiles_covering(6, -1e9, -1e9, 1e9, 1e9);
        assert_eq!(clamped.len() as u32, TileMath::tiles_per_side(6).pow(2));
    }

    #[test]
    fn zoom_selection_is_clamped() {
        let t = TileMath;
        assert_eq!(
            t.zoom_for_span(32768.0, 1024.0),
            0,
            "whole map on screen → z0"
        );
        assert_eq!(t.zoom_for_span(256.0, 512.0), 6, "0.5 units/px → z6");
        assert_eq!(t.zoom_for_span(1.0e9, 100.0), 0);
        assert_eq!(t.zoom_for_span(1.0, 100.0), 6);
    }
}
