# VICE LIFE — Informe Fase 2 (datos y progreso)

> 2026-12-14 · Todo verificado con `cargo test` en Windows contra el dump real.

## Entregado

### Persistencia SQLite (`vice-data::store`)

- Esquema v1 con `schema_migrations`, WAL, foreign keys ON.
- Tablas de catálogo: `categories`, `markers`, `vehicles`, `vehicle_spawns`, `lines`, `line_points`.
- Capa personal: `progress`, `progress_events` (historial), `favorites`, `custom_markers`, `personal_notes`, `app_meta`.
- `import_catalog` transaccional: reemplaza el catálogo preservando la capa personal.
- `set_progress` transaccional con evento de historial (`from_state`, `to_state`, `happened_at`).
- `progress_stats`: totales globales (sin coordenadas/progreso ficticios; no marcados = pending).

### Progreso (`vice-progress`)

- Estados `pending | found | completed | skipped` con slugs estables (`vice-core::ProgressState`).
- Rollups puros por categoría y grupo para la UI (`stats::rollup`).
- Regla de transición significativa.

### Puente UniFFI (`bindings/uniffi/vice-ffi`)

- 15 DTOs planos + `ViceStore` (objeto thread-safe) con: import, counts, categories, search, markers por categoría/grupo, detail, vehicles (con spawn points), lines, set_progress, history, stats, favorites, custom markers, notes.
- Bindings Swift generados (`apps/ios/VICELife/Generated/vice_ffi.swift` + header + modulemap) con `cargo run -p vice-bindgen`.
- **Bug encontrado y corregido por test**: deadlock en `stats()` por doble lock del mutex del store.

## Verificación (tests reales, no declaraciones)

| Suite | Resultado |
| --- | --- |
| `vice-data/tests/store_dump.rs` | 5/5 — catálogo completo (5.538/110/255/48), progreso+historial, stats, favoritos/notas, spawns (cavalcade-xl = 9) |
| `bindings/uniffi/vice-ffi/tests/ffi_e2e.rs` | 1/1 — flujo completo FFI sobre el dump: import → search "flamingo" → 124 marcadores de categoría → detail → progreso/history → stats → 255 vehículos → 48 líneas → nota/marcador personal |
| `vice-core`, `vice-progress`, `vice-search`, `vice-data` unitarias | todas OK |

## Problemas conocidos

- Búsqueda en SQLite (FTS5) pendiente; la búsqueda actual es el índice en memoria de `vice-search` (ya <100 ms sobre el dump completo). FTS5 queda para Fase 7 si se necesita con catálogos mayores.
- `load_vehicles` no adjunta spawn points (se consultan con `vehicle_spawns(id)`; el FFI ya los une).
- Las migraciones tienen solo v1; el mecanismo (`schema_migrations`) está listo para v2.

## Siguiente

Fase 3 (app SwiftUI, en curso en paralelo) → Fase 4 (motor de tiles).
