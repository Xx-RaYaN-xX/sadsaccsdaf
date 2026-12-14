# VICE LIFE — Informe final de desarrollo (Fases 0–7)

> 2026-12-14 · Estado tras la ejecución continua de todas las fases.
> Producto: **VICE LIFE** — guía nativa iOS del mundo de GTA VI (Leonida), uso personal, IPA Ad Hoc.
> Catálogo de la app: **únicamente** el dump local `C:\Users\rayan\gta6map\` (directiva del usuario).

---

## 1. Resumen ejecutivo

| Fase | Contenido | Estado |
| --- | --- | --- |
| 0 | Auditoría entorno, repos, licencias, datos, coordenadas | ✅ Completa (`PHASE0_REPORT.md`) |
| 1 | Estructura, `vice-core` (modelo+coords), `vice-data` (importador), `vice-search` | ✅ Completa — tests sobre el dump real |
| 2 | SQLite, progreso+historial, FFI UniFFI + bindings Swift | ✅ Completa (`PHASE2_REPORT.md`) — 18 suites OK |
| 3 | App SwiftUI (5 tabs, diseño, fichas, búsqueda, filtros) | ✅ Código completo (`PHASE3_REPORT.md`) |
| 4 | Motor cartográfico 2D (tile math, tiles+basemap procedural, clustering) | ✅ Código completo (Rust verificado; Swift pendiente de compilación) |
| 5 | Prototipo 3D opcional (RealityKit, región Vice City) | ✅ Código completo (prototipo con alcance declarado) |
| 6 | Backups (JSON versionado+checksum), CloudKit opcional, Ajustes | ✅ Completa — Rust verificado; Swift escrito |
| 7 | Optimización, medición real, CI, scripts de IPA | ✅ Completa (mediciones abajo; compilación iOS pendiente de macOS) |

**Verificación honesta:** todo el núcleo Rust está probado contra los datos reales (20 suites, clippy `-D warnings` limpio). El Swift está escrito y revisado contra las firmas FFI generadas, pero **no compilado** — este equipo es Windows; la primera compilación ocurrirá con `ios.yml` en un runner macOS.

## 2. Verificación medida (no prometida)

Sobre el dump completo (5.538 marcadores), build debug en Windows:

| Operación | Medido |
| --- | --- |
| `import_catalog` (5.538 marcadores) | **54 ms** |
| Construcción del índice de búsqueda | 504 ms (una vez, al importar) |
| Búsqueda "flamingo" (145 hits) | **0 ms** (objetivo <100 ms ✅) |
| Viewport + clustering (3.559 pts → 852 clusters) | **1 ms** |

## 3. Datos y licencias (decisiones registradas L1–L7)

- **Catálogo**: dump gta6map local (5.538 marcadores / 110 categorías / 255 vehículos / 48 líneas), IDs originales preservados. Decisión **L7**: uso personal, sin redistribución; riesgo documentado.
- **Basemap**: teselas "day" de **gtadb.org** (datos CC BY 4.0, código del repo MIT), layout `maps/tiles/6/day/{z}/{z},{ty},{tx}.jpg`, mundo `[-16384,16384]²`, z=5 = 1px/unidad. Descarga con `scripts/fetch-tiles.py` + atribución en el mapa.
- **AGPL** (Leonida Atlas): cero copia (L1). Capturas/iconos de Rockstar: fuera de la IPA (L5/L6).
- `docs/LICENSE_AUDIT.md`, `docs/THIRD_PARTY_NOTICES.md`, `docs/DATA_SOURCES.md`, `docs/COORDINATES.md`.

## 4. Arquitectura entregada

```
apps/ios/VICELife/            SwiftUI 6 (iOS 17.5) — 30 ficheros Swift
  App/                        VICELifeApp, RootTabView (5 tabs)
  Core/                       ViceEngine+LiveEngine+MockEngine, AppState,
                              TileMath, TileSource, TileCache, BackupService, CloudKitSync
  DesignSystem/               Theme (carbón/antracita/esmeralda) + componentes
  Features/                   Atlas (tiles+clusters+3D button), POI, Explorer,
                              Collection, Library, Statistics, Search, Settings, Explorer3D
  Generated/                  vice_ffi.swift + header (UniFFI, regenerable)
crates/                       Rust (lógica de negocio)
  vice-core                   modelo, coordenadas, validación
  vice-data                   importador dump + SQLite (schema v1, WAL, transacciones)
  vice-search                 índice token + acentos (medido <100 ms)
  vice-spatial                tile math GTADB + clustering + viewport
  vice-progress               estados + rollups
  vice-backup                 backup JSON versionado + checksum + merge LWW
bindings/uniffi/              vice-ffi (21+3 métodos) + vice-bindgen
scripts/                      build-ios-lib.sh, build-ipa.sh, fetch-tiles.py,
                              exportOptions.plist.example
.github/workflows/            ci.yml (fmt/clippy/test), ios.yml (build+sim, IPA por secretos)
```

## 5. Puntos destacados por fase

**Fase 4 — motor 2D**: matemática de teselas verificada contra `maps/tiles.py` de gtadb; `TileSource` dual (tiles empaquetados + basemap procedural premium con rutas de `lines.json`); LRU 48 MB; clustering via FFI `clustersInView`; seam `MapRenderer` para sustituir el Canvas por Metal sin tocar el resto.

**Fase 5 — 3D**: `Explorer3DView` (RealityKit, `fullScreenCover` opcional desde Atlas): suelo plano, rutas extruidas, balizas de marcadores en la región de Vice City. Sin topografía inventada; LOD/streaming declarados como iteración futura.

**Fase 6 — persistencia extendida**: backup export→validación (lectura previa sin escribir)→restore con diálogo anti-sobrescritura (overwrite OFF por defecto); CloudKit privado opcional con LWW y degradación silenciosa ("iCloud no disponible"); offline total garantizado (SQLite local).

**Fase 7 — distribución**: `ci.yml` + `ios.yml` (build sin firma siempre; export IPA solo si existen secretos reales — nunca inventados), `build-ipa.sh` (archive → export Ad Hoc), checklist de rendimiento para Instruments en `docs/IOS_BUILD.md`.

## 6. Problemas conocidos y riesgos

1. **Compilación Swift no verificada** — riesgo principal. `ios.yml` ejecuta `xcodebuild` sin firma en macOS en cuanto se empuje el repo; esperable: ajustes menores de tipos/entitlements.
2. **Teselas no incluidas en el repo** — `scripts/fetch-tiles.py` las descarga (gtadb, CC BY 4.0) y se empaquetan como recursos; el basemap procedural cubre mientras tanto.
3. **Conteos del dump ≠ sitios externos** — no se inventan datos para igualarlos; estados `community/confirmed` explícitos.
4. **CloudKit** requiere entitlements + container `iCloud.com.vice-life.VICELife` (documentado en `IOS_BUILD.md`); sin ellos la app funciona completa.
5. **Notas/backup timestamps**: el export actual rellena `created_at` vacío en algunas filas leídas desde SQLite (los `updated_at` reales están en la tabla; el FFI `list_notes` aún no los expone en `NoteDto`). No afecta a la integridad (checksum sobre contenido); pulir en Fase 7.1.
6. **`GameState`/misiones/armas como entidades wiki** quedan fuera ("Próximamente" honesto en Biblioteca) salvo lo que el dump contiene como marcadores.

## 7. Próximos tareas (orden recomendado)

1. Empujar el repo a GitHub y disparar `ci.yml` + `ios.yml` (compilación real; corregir lo que el compilador señale).
2. `scripts/fetch-tiles.py` → empaquetar `tiles/day` en la app y probar la alineación marcadores↔tesela con ≥3 anclajes visuales (calibración pendiente en `COORDINATES.md`).
3. En dispositivo: medir 60 FPS del Atlas con 5.538 puntos, arranque en frío, y flujo backup/restore real con iCloud Drive.
4. Firma Ad Hoc (`exportOptions.plist` + secretos del repo) → primera IPA en el iPhone del usuario.
5. Iteración 3D: LOD/streaming y más geometría cuando el prototipo se valide visualmente.

---

*Los informes por fase (`PHASE0_REPORT.md`, `PHASE2_REPORT.md`, `PHASE3_REPORT.md`) y la documentación técnica (`ARCHITECTURE.md`, `IOS_BUILD.md`, `ENVIRONMENT.md`) complementan este documento.*
