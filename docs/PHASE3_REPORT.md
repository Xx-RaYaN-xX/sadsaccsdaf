# VICE LIFE — Informe Fase 3 (app SwiftUI)

> 2026-12-14 · Código escrito; **sin compilación en esta máquina (Windows)** — la compilación iOS ocurre en CI macOS. Nada se declara "funcionando" sin verificación; lo verificado en Rust está en `PHASE2_REPORT.md`.

## Entregado (`apps/ios/`)

| Área | Ficheros | Contenido |
| --- | --- | --- |
| Infra | `project.yml` (XcodeGen), `scripts/build-ios-lib.sh`, `docs/IOS_BUILD.md` | Target `VICELife` iOS 17.5, Swift 6 strict concurrency, enlaza `libs/libvice_ffi.a`, modulemap UniFFI, post-build copia `data/raw/gta6map` al bundle |
| App | `App/VICELifeApp.swift`, `App/RootTabView.swift` | Arranque: abre SQLite, importa dump si DB vacía. 5 tabs: Atlas / Explorador / Colección / Biblioteca / Estadísticas (SF Symbols) |
| Core | `ViceEngine.swift`, `LiveEngine`, `MockEngine`, `AppState.swift`, `CatalogNames.swift` | Protocolo de motor async + implementación FFI (llamadas fuera del main actor) + mock sintético para previews. Nombres ES→EN |
| Diseño | `Theme.swift`, `Components.swift` | Negro carbón `#0B0D10`, antracita `#161A1D`, esmeralda `#10B981`, SF Pro, `CategoryBadge`, `ProgressPill`, `SearchBar`, `EmptyStateView`, bottom sheets `ultraThinMaterial` |
| Atlas | `AtlasView`, `MapCamera`, `MapRenderer` | Mapa 2D con `Canvas` + gestos pan/pinch, culling por viewport, clustering-lite, filtros por grupo, tap → ficha POI. **`MapRenderer` protocol = punto de intercambio para el motor Metal de Fase 4** |
| POI | `POIDetailSheet.swift` | Nombre, categoría, descripción/detalle ES, `extra_json` decodificado, 4 estados de progreso, favorito, notas, evidencia, coordenadas |
| Explorador | `ExplorerView.swift` | Grupos → categorías (progreso found/total) → lista con búsqueda |
| Colección | `CollectionView.swift` | Favoritos + marcadores personalizados + notas, **con lectura persistente desde FFI** |
| Biblioteca | `LibraryView.swift` | Vehículos por familia con spawn points; armas/misiones "Próximamente" (sin datos inventados) |
| Estadísticas | `StatisticsView.swift` | Anillo global, barras por grupo, lista por categoría |
| Búsqueda | `SearchView.swift` | Búsqueda completa, recientes, badges de categoría |

## Conexión de datos

UI → `AppState.engine` (`any ViceEngine`) → `LiveEngine` → `ViceStore` (UniFFI) → Rust (`vice-data` SQLite + `vice-search` + `vice-progress`).

Primer arranque: si la DB está vacía, `importGta6mapDump` desde `Bundle.main/data/gta6map`.

## Cierre de hueco detectado en Fase 2

La API FFI solo tenía `addNote`/`addCustomMarker` sin lectura. **Añadidos `listNotes()` y `listCustomMarkers()`** a `vice-data::store`, `vice-ffi` y bindings Swift regenerados; Colección ahora lee de la base de datos persistente (verificado por test FFI).

## Verificación honesta

| Hecho | Estado |
| --- | --- |
| Rust (FFI, SQLite, búsqueda, progreso) | **Verificado por tests** (18 suites OK) |
| Bindings Swift generados desde la cdylib | **Verificado** (generación real con `vice-bindgen`) |
| Compilación Swift / linking / UI / 60 FPS | **No verificado** (sin macOS) — pendiente de `ios.yml` en CI |
| Gestos, rendimiento del Canvas con 5.538 puntos | No verificado — medir en Fase 4/7 en dispositivo |

## Siguiente

Fase 4 (motor cartográfico con tiles gtadb "day" + Metal), ejecutar `ios.yml` en macOS para la primera compilación real, y ajustar lo que el compilador/Xcode señale.
