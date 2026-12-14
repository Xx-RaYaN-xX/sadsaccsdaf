# VICE LIFE — Arquitectura técnica

> Fase 0 · 2026-12-13 · Arquitectura seleccionada a partir de la auditoría de entorno, datos y licencias.

## 1. Visión general

```
┌────────────────────────────────────────────────────────────────────┐
│ apps/ios  (Swift 6 · SwiftUI · iOS 17+)                            │
│  UI · navegación · gestos · SF Symbols · CloudKit/iCloud Drive     │
│  render nativo: Core Graphics/Metal (2D) · RealityKit/Metal (3D)   │
└───────────────▲────────────────────────────────────────────────────┘
                │ UniFFI (bindings/uniffi) — tipos planos, async
┌───────────────┴────────────────────────────────────────────────────┐
│ crates/ (Rust, lógica de negocio)                                  │
│  vice-core     modelo de dominio, IDs, coords, validación          │
│  vice-data     import/normalización/dedup/procedencia              │
│  vice-search   índices y consultas de texto                        │
│  vice-spatial  índice espacial, clustering, viewport queries       │
│  vice-progress estados, historial, estadísticas                    │
│  vice-backup   export/import, manifiestos, integridad              │
└───────────────▲────────────────────────────────────────────────────┘
                │ SQL (rusqlite) / ficheros
┌───────────────┴────────────────────────────────────────────────────┐
│ SQLite (fuente de verdad) · assets de mapa empaquetados            │
│ CloudKit privado (opcional) · iCloud Drive (backups versionados)   │
└────────────────────────────────────────────────────────────────────┘
```

### Separación de responsabilidades (mandato del brief)

| Capa | Dueño | Contenido |
| --- | --- | --- |
| Lógica de negocio | **Rust** | normalización de datos, búsqueda, progreso, filtros, índices espaciales, validaciones, backup |
| Interfaz | **SwiftUI** | UI, navegación, gestos, accesibilidad, APIs iOS (CloudKit, iCloud Drive, archivos) |
| Render gráfico | **Nativo** | Core Graphics / Metal (2D), RealityKit / Metal (3D) — nunca WebView |

### Prohibiciones

React Native, Electron, WebView, web empaquetada, backend obligatorio, servicios externos obligatorios para ver el mapa. Sin dependencias innecesarias.

## 2. Estructura del proyecto

Nombre oficial del producto: **VICE LIFE** (la etiqueta "VICE ATLAS" del brief queda como nombre interno histórico; el directorio del repo es `vice-life/`).

```
vice-life/
├── apps/ios/                 app SwiftUI (Xcode project generado por CI/script)
├── crates/
│   ├── vice-core/            dominio: Place, Collectible, Mission, Coordinate…
│   ├── vice-data/            importers OG6M/GTADB/safe-codes → modelo normalizado
│   ├── vice-search/          FTS + prefijos + normalización de acentos
│   ├── vice-spatial/         R-tree/grid + clustering por viewport
│   ├── vice-progress/        estados Pending/Found/Completed/Skipped + historial
│   └── vice-backup/          JSON versionado + validación + resolución de conflictos
├── bindings/uniffi/          definición UDL / proc-macros → Swift bindings
├── data/
│   ├── raw/                  snapshots descargados (gitignored)
│   ├── normalized/           dataset normalizado versionado + capturas propias
│   ├── manifests/            hashes, versiones, coordenadas, manifiestos de import
│   └── licenses/             textos de licencia de terceros
├── docs/                     esta documentación
├── scripts/                  fetch-data, normalize, build-ipa, generate-bindings
└── .github/workflows/        ci.yml (Rust+docs) · release-ios.yml (macOS runner)
```

**Cambio respecto al brief:** directorio raíz `vice-life/` en lugar de `vice-atlas/` (nombre de producto oficial). Sin otras desviaciones estructurales.

## 3. Modelo de datos (vice-core)

Principios: IDs estables + `source`/`source_id` conservados; registros sin coordenadas consultables; campos de evidencia; extensibilidad por categoría.

```
Place            id, source, source_id, name, description, category_id,
                 region_id, coordinate?, evidence, verification,
                 icon_key, metadata_json, real_world_ref?
Region           id, name, polygon?, center?
Category         id, group (collectibles|activities|crime|places|vehicles|
                 weapons|style|food|services|missions), kind_key, icon_key, color?
Coordinate       (ver docs/COORDINATES.md — original + canonical + transform + precision)
Evidence         enum: confirmed | approximate | community | unverified | unknown
Source           id, title, url, license, revision, retrieved_at
Progress         place_id, state (pending|found|completed|skipped), updated_at, note?
ProgressEvent    id, place_id, from_state, to_state, timestamp   (historial)
Favorite         place_id, created_at, collection_id?
Collection       id, name, created_at
CustomMarker     id, coordinate_canonical, label, icon_key, color?, created_at
PersonalNote     id, place_id?, body, created_at, updated_at, revision
Mission          id, chapter, order, title, synopsis, missable?, strangers?
Collectible      → Place + set_key (serie de cartas, etc.), index_in_set?
Activity         → Place + activity_kind
Vehicle          id, name, class, manufacturer, ratings{}, real_world_ref?, spawn_places[]
Weapon           id, name, class, stats{}, unique?, acquisition_note?
Property         → Place + property_kind (safehouse|garage|business)
BackupMetadata   id, created_at, schema_version, app_version, record_counts, checksum
```

Tabla de "cosas obtenibles" como el usuario las piensa:

| Qué es en el juego | Modelo | Ejemplo OG6M `kind` |
| --- | --- | --- |
| Coleccionables (flamencos, cartas, meteoritos…) | `Collectible` ⊂ `Place` | `flamingo`, `card`, `meteorite`, `scoop`, `magazine`, `streetart` |
| Misiones | `Mission` (catálogo) + `Place` de inicio si se conoce | `event`, `easteregg` |
| Robos/cajas fuertes | `Place` (grupo `crime`) | `safe`, `towatm`, `loot` |
| Actividades | `Activity` ⊂ `Place` | `stunt`, `bridge`, `waink`, `fishing`… |
| Vehículos | `Vehicle` + `Place` de aparición | `vehicle` |
| Armas | `Weapon` + `Place` de obtención | `weapon` |
| Propiedades | `Property` ⊂ `Place` | `safehouse` |
| Tiendas/servicios | `Place` grupo `services` | `shop`, `food`, `transport` |

*Fuera de alcance (directiva 2026-12-13): lugares "raros" o trivia de mapa sin utilidad de guía.*

## 4. Persistencia

- **SQLite** (`rusqlite`) = fuente de verdad. WAL, foreign keys ON, migraciones versionadas (`PRAGMA user_version` + tabla `schema_migrations`).
- Índices: `place(source_id)`, `place(category_id)`, `place(region_id)`, FTS5 para búsqueda, R-tree virtual (o tabla grid) para viewport.
- Transacciones para todo cambio de progreso; recuperación ante cierres inesperados (WAL + integridad check al arrancar).
- **Export/import**: JSON versionado (patrón probado por Leonida Atlas: cap de tamaño, validación antes de importar, merge atómico — reimplementado, no copiado).
- **iCloud Drive (A)**: copias versionadas de datos personales (progreso, favoritos, notas, marcadores), validación pre-restauración, anti-sobrescritura accidental (timestamp + checksum + confirmación).
- **CloudKit (B)**: opcional, private database; nunca bloquea la app; resolución de conflictos por `updated_at` + revisión de notas (LWW con historial).

## 5. Estrategia cartográfica 2D

### Evaluación (Fase 0)

| Opción | Pros | Contras | Veredicto |
| --- | --- | --- | --- |
| Core Graphics + `CATiledLayer` | maduro, tiles progresivas, bajo consumo, simple | CPU-bound en zoom muy rápido; sin shaders | **candidato base** |
| Metal (tiles + instancing) | 60+ FPS garantizado, control total, shaders de capas | más complejo | **candidato para capas de POI/markers** |
| MapLibre/Leaflet nativos | rápido de montar | dependencia pesada, estética web, licencia/complejidad innecesaria | descartado |

### Decisión

**Híbrido nativo:**

1. **Base del mapa:** pirámide de tiles raster (teselas gtadb "day" CC BY 4.0, reempaquetadas por `scripts/`) dibujadas en un `MTKView`/`CALayer` con carga progresiva por tile y LRU. Zoom continuo mediante escala de textura entre niveles (minification/mipmaps).
2. **Geometrías (carreteras, superficies, distritos) opcional:** capa vectorial en Metal con *staging* por viewport, usando `roads/surface/land/districts` de OG6M — permite estilo propio sin depender solo del raster.
3. **Capa de POI:** iconos/quads instanciados en Metal (o `MKOverlay`-like en Core Graphics si el volumen lo permite) con:
   - **clustering** por celda de viewport (grid + distancia) — rust `vice-spatial` calcula clusters, Swift dibuja;
   - hit-testing → ficha inferior (bottom sheet);
   - filtros por categoría/estado de progreso;
   - miniaturas opcionales (solo a zoom alto, cacheadas en disco).
4. **Sin cargar todo en memoria:** tiles y listados de viewport se solicitan a `vice-spatial`/`vice-data` por bounding box + zoom; LRU de tiles (~32–64 MB) y liberación de recursos fuera de pantalla.

Objetivos de rendimiento (a medir, no a declarar): arranque <1 s, 60 FPS sostenidos, búsqueda <100 ms, sin consultas pesadas en main thread.

## 6. Estrategia 3D

- **Opcional y aislada**: no afecta al rendimiento del 2D (módulo cargado bajo demanda, recursos liberados al salir).
- **Prototipo primero** (región representativa, p. ej. Vice City) antes de portar nada masivo.
- **Tecnología:** RealityKit si el prototipo de conversión de geometrías/tiles lo permite; Metal directo como fallback de control (escena propia estilo "bloques + heightmap + texturas").
- **No** se convierte automáticamente una escena Three.js a RealityKit. Leonida Atlas reconstruye el mundo con geometría generada (footprints "pixel geometry only", carreteras extruidas, iluminación custom en Three.js). Para VICE LIFE, Fase 5 definirá un formato propio de tiles 3D (heightmap + footprints + meshes seleccionados) derivado de los datos CC BY 4.0 (OG6M/GTADB), no de código AGPL.
- LOD, culling y streaming: por tile 3D, con distancia de cámara; memoria acotada.

## 7. Búsqueda y rendimiento

- `vice-search`: FTS5 (SQLite) + normalización (minúsculas, sin acentos) + tolerancia a 1 error tipográfico (patrón de UX de OG6M, reimplementado).
- Objetivo <100 ms sobre catálogo completo; pruebas con `criterion` en Rust.
- Todo trabajo pesado en hilos de fondo (Swift concurrency ↔ UniFFI async); UI nunca bloqueada.

## 8. Toolchain y distribución

- **Desarrollo local:** Windows (Rust, datos, tests). **Compilación iOS:** GitHub Actions runner macOS (no hay Mac local — ver docs/ENVIRONMENT.md).
- UniFFI: `uniffi` + `uniffi-bindgen` para generar Swift; artefacto `libvice_core.a` (staticlib, `aarch64-apple-ios`) + módulo Swift.
- IPA Ad Hoc: firma con certificado Apple Developer propio + perfil Ad Hoc; secretos en GitHub Secrets (nunca en repo).

## 9. Riesgos técnicos

| Riesgo | Impacto | Mitigación |
| --- | --- | --- |
| Mezcla accidental de espacios de coordenadas OG6M vs GTADB | POIs mal posicionados | Adaptador con `coord_space` obligatorio; prohibición de mezclar sin calibración (COORDINATES.md); tests de extent |
| Conteos OG6M ≠ gta6map.io | Guía incompleta respecto al objetivo | Fase 2: matriz de cobertura por categoría; relleno con verificación en juego; sin inventar datos |
| Capturas de Rockstar en datos upstream | Problema IP en la IPA | Decisión L6: fuera de la IPA; iconografía propia |
| AGPL de Leonida Atlas | Contaminación de licencia | Decisión L1: cero copia; reimplantación; revisión de similitud textual |
| Cross-compile Rust→iOS imposible en Windows | Fase de build bloqueada localmente | CI macOS desde Fase 1; bindings generados en CI |
| Uniffi + Swift 6 concurrency | fricción de bindings | Capa de bindings delgada, tipos planos, async explícito; spike en Fase 1 |
| SQLite + CloudKit conflictos | pérdida de notas/progreso | LWW + historial + backups versionados; sync opcional |
| Teselas "day" alineadas a `gtadb-ingame` y datos en `og6m-map-units` | base y POIs desalineados | Calibración por anclajes (Fase 2) o basemap derivado de geometrías OG6M |

## 10. Fases (plan de trabajo)

| Fase | Entregable |
| --- | --- |
| **0 (esta)** | Auditoría, licencias, datos, coords, arquitectura, estructura, docs |
| 1 | Toolchain Rust+UniFFI, `vice-core` con modelo y adaptador de coordenadas, primer CI |
| 2 | SQLite, importadores OG6M/GTADB/safe-codes, búsqueda, progreso transaccional |
| 3 | App SwiftUI: navegación (Atlas/Explorer/Collection/Library/Statistics), diseño, fichas |
| 4 | Motor cartográfico 2D (tiles + capas + clustering + filtros) |
| 5 | Prototipo 3D de región representativa |
| 6 | CloudKit, backups iCloud Drive, offline completo |
| 7 | Optimización, tests, métricas reales, IPA Ad Hoc |
