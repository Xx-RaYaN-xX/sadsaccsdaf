//! Backup document schema (serde) — plain JSON, versioned.

use serde::{Deserialize, Serialize};

pub const BACKUP_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Checksum {
    pub sha_like: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProgressRecord {
    pub marker_id: String,
    pub state: String,
    pub updated_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FavoriteRecord {
    pub marker_id: String,
    pub created_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct NoteRecord {
    pub id: String,
    pub marker_id: Option<String>,
    pub body: String,
    pub revision: u32,
    pub created_at: String,
    pub updated_at: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CustomMarkerRecord {
    pub id: String,
    pub label: String,
    pub east_dm: i64,
    pub north_dm: i64,
    pub created_at: String,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct BackupReport {
    pub progress: usize,
    pub favorites: usize,
    pub notes: usize,
    pub custom_markers: usize,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BackupDocument {
    pub schema_version: u32,
    pub app_version: String,
    pub created_at: String,
    pub counts: BackupReport,
    pub progress: Vec<ProgressRecord>,
    pub favorites: Vec<FavoriteRecord>,
    pub notes: Vec<NoteRecord>,
    pub custom_markers: Vec<CustomMarkerRecord>,
    pub checksum: Checksum,
}
