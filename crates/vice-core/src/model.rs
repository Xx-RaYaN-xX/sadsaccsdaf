//! Normalized domain types for VICE LIFE.
//!
//! Shape follows the gta6map dump (catalog of record) plus the personal-layer
//! types (progress, favorites, notes) that the app adds on top.

use crate::coord::{CanonicalPoint, RawPoint};

/// Evidence level of a record. Never invents data: the dump's community-derived
/// content is labelled `Community`; user-verified records become `Confirmed`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Evidence {
    Confirmed,
    Approximate,
    Community,
    Unverified,
    Unknown,
}

/// Progress states tracked per place.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProgressState {
    Pending,
    Found,
    Completed,
    Skipped,
}

impl ProgressState {
    pub fn as_slug(&self) -> &'static str {
        match self {
            Self::Pending => "pending",
            Self::Found => "found",
            Self::Completed => "completed",
            Self::Skipped => "skipped",
        }
    }

    pub fn from_slug(slug: &str) -> Option<Self> {
        match slug {
            "pending" => Some(Self::Pending),
            "found" => Some(Self::Found),
            "completed" => Some(Self::Completed),
            "skipped" => Some(Self::Skipped),
            _ => None,
        }
    }
}

/// High-level catalog groups (from `categories.json` `group`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CategoryGroup {
    Important,
    Missions,
    Robberies,
    Activities,
    Collectibles,
    Cards,
    Vehicles,
    Weapons,
    Style,
    FoodDrink,
    LocalPlaces,
    Other,
}

impl CategoryGroup {
    pub fn from_slug(slug: &str) -> Self {
        match slug {
            "important" => Self::Important,
            "missions" => Self::Missions,
            "robberies" => Self::Robberies,
            "activities" => Self::Activities,
            "collectibles" => Self::Collectibles,
            "cards" => Self::Cards,
            "vehicles" => Self::Vehicles,
            "weapons" => Self::Weapons,
            "style" => Self::Style,
            "food-drink" => Self::FoodDrink,
            "local-places" => Self::LocalPlaces,
            _ => Self::Other,
        }
    }
}

/// Vehicle families (from `vehicles.json` `family`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum VehicleFamily {
    Car,
    Work,
    Boat,
    Bike,
    Air,
    Trailer,
    Other,
}

impl VehicleFamily {
    pub fn from_slug(slug: &str) -> Self {
        match slug {
            "car" => Self::Car,
            "work" => Self::Work,
            "boat" => Self::Boat,
            "bike" => Self::Bike,
            "air" => Self::Air,
            "trailer" => Self::Trailer,
            _ => Self::Other,
        }
    }
}

/// A catalog category (`categories.json`).
#[derive(Debug, Clone, PartialEq)]
pub struct Category {
    /// Stable source id (e.g. `safehouse`).
    pub source_id: String,
    pub group: CategoryGroup,
    pub group_name_en: String,
    pub name_en: String,
    pub name_es: Option<String>,
    /// Icon path as published (e.g. `/images/map-gs-icon/safehouse.webp`).
    pub icon: String,
    pub min_zoom: Option<f64>,
    /// Whether the category participates in progress tracking.
    pub progress: bool,
    pub marker_count: usize,
}

/// A map place / obtainable item (`markers.json`).
#[derive(Debug, Clone, PartialEq)]
pub struct Marker {
    /// Stable source id (e.g. `wyd2btby`-style hash). Preserved forever.
    pub source_id: String,
    pub category_id: String,
    pub group: String,
    pub name_en: String,
    pub name_es: Option<String>,
    pub description_en: Option<String>,
    pub description_es: Option<String>,
    pub detail_en: Option<String>,
    pub detail_es: Option<String>,
    /// Free-form structured extras from the dump (facilities, security, loot…).
    pub extra: Option<serde_json::Value>,
    /// Original coordinate, verbatim.
    pub coord_original: RawPoint,
    /// Canonical coordinate derived via the documented transform.
    pub coord_canonical: CanonicalPoint,
    pub evidence: Evidence,
}

/// A vehicle model (`vehicles.json`).
#[derive(Debug, Clone, PartialEq)]
pub struct Vehicle {
    /// Stable source key (e.g. `cavalcade-xl`).
    pub source_id: String,
    pub name_en: String,
    pub name_es: Option<String>,
    pub family: VehicleFamily,
    /// Upstream page slug.
    pub page: String,
    pub standout_count: usize,
    /// Spawn points in original coordinates.
    pub spawn_points: Vec<RawPoint>,
    pub spawn_points_canonical: Vec<CanonicalPoint>,
    pub evidence: Evidence,
}

/// A map polyline (`lines.json`).
#[derive(Debug, Clone, PartialEq)]
pub struct Line {
    pub source_id: String,
    pub points: Vec<RawPoint>,
}

/// Total records in a category — used to show "n of m" progress.
pub fn progress_total(category: &Category) -> usize {
    category.marker_count
}
