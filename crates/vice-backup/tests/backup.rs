//! Backup build/validate/merge behavior.

use vice_backup::{
    build_backup, checksum_of, plan_restore, validate_backup, BackupOptions, CustomMarkerRecord,
    FavoriteRecord, NoteRecord, ProgressRecord,
};

fn sample() -> (
    Vec<ProgressRecord>,
    Vec<FavoriteRecord>,
    Vec<NoteRecord>,
    Vec<CustomMarkerRecord>,
) {
    (
        vec![ProgressRecord {
            marker_id: "wyz2btby".into(),
            state: "found".into(),
            updated_at: "unix:1".into(),
        }],
        vec![FavoriteRecord {
            marker_id: "wyz2btby".into(),
            created_at: "unix:1".into(),
        }],
        vec![NoteRecord {
            id: "n1".into(),
            marker_id: Some("wyz2btby".into()),
            body: "detrás del letrero".into(),
            revision: 1,
            created_at: "unix:1".into(),
            updated_at: "unix:1".into(),
        }],
        vec![CustomMarkerRecord {
            id: "cm1".into(),
            label: "Mi sitio".into(),
            east_dm: -23540,
            north_dm: -55330,
            created_at: "unix:1".into(),
        }],
    )
}

#[test]
fn roundtrip_build_validate_serialize() {
    let (p, f, n, c) = sample();
    let doc = build_backup(p, f, n, c, "0.1.0");
    let json = serde_json::to_string_pretty(&doc).unwrap();
    let report = validate_backup(&json).expect("valid");
    assert_eq!(report.progress, 1);
    assert_eq!(report.notes, 1);
    assert_eq!(report.custom_markers, 1);
}

#[test]
fn rejects_corrupted_documents() {
    let (p, f, n, c) = sample();
    let doc = build_backup(p, f, n, c, "0.1.0");
    let mut tampered = doc.clone();
    tampered.notes[0].body = "editado".into();
    let json = serde_json::to_string(&tampered).unwrap();
    let err = validate_backup(&json).unwrap_err();
    assert!(err.contains("checksum"), "got: {err}");

    assert!(validate_backup("{not json").is_err());

    let mut future = doc.clone();
    future.schema_version = 99;
    future.checksum.sha_like = checksum_of(&future);
    assert!(validate_backup(&serde_json::to_string(&future).unwrap())
        .unwrap_err()
        .contains("esquema"));
}

#[test]
fn accepts_unsigned_documents_for_sync_merges() {
    let (p, f, n, c) = sample();
    let mut doc = build_backup(p, f, n, c, "sync");
    doc.checksum.sha_like = String::new();
    let json = serde_json::to_string(&doc).unwrap();
    let report = validate_backup(&json).expect("unsigned document accepted");
    assert_eq!(report.notes, 1);
}

#[test]
fn restore_plan_is_additive_and_respects_options() {
    let (p, f, n, c) = sample();
    let doc = build_backup(p, f, n, c, "0.1.0");

    // Empty local store: everything is an add.
    let plan = plan_restore(&doc, &[], &[], &[], &[], BackupOptions::default());
    assert_eq!(plan.progress_writes, 1);
    assert_eq!(plan.favorites_added, 1);
    assert_eq!(plan.notes_added, 1);
    assert_eq!(plan.custom_markers_added, 1);

    // Local already has the same rows: nothing to do.
    let local_p = vec![ProgressRecord {
        marker_id: "wyz2btby".into(),
        state: "completed".into(),
        updated_at: "unix:2".into(),
    }];
    let plan2 = plan_restore(
        &doc,
        &local_p,
        &doc.favorites,
        &doc.notes,
        &doc.custom_markers,
        BackupOptions::default(),
    );
    assert_eq!(
        plan2.progress_writes, 0,
        "completed no se pisa sin overwrite"
    );
    assert_eq!(plan2.notes_updated, 0, "nueva nota local es más reciente");

    // Overwrite mode writes the differing progress row.
    let plan3 = plan_restore(
        &doc,
        &local_p,
        &[],
        &[],
        &[],
        BackupOptions {
            overwrite_progress: true,
        },
    );
    assert_eq!(plan3.progress_writes, 1);
}
