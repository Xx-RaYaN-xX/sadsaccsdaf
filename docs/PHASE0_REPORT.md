# VICE LIFE — Informe técnico Fase 0

> Auditoría técnica · 2026-12-13 · Producto: **VICE LIFE** (brief "VICE ATLAS", nombre oficial VICE LIFE)
> Alcance de contenido: **solo cosas obtenibles en el juego**, cobertura equivalente a gta6map.io/es (directiva del usuario durante la ejecución).

---

## 1. Arquitectura seleccionada

- **Swift 6 + SwiftUI** para UI e integración iOS (CloudKit, iCloud Drive, archivos).
- **Rust** para toda la lógica de negocio: modelo de dominio, normalización, búsqueda, filtros, índices espaciales, progreso y backup — puente **UniFFI**.
- **SQLite** (rusqlite) como fuente de verdad única: migraciones, transacciones, índices, FTS5, recuperación ante cierres.
- **Render nativo**: mapa 2D híbrido (tiles raster progresivas + capas Metal/Core Graphics); 3D opcional con RealityKit o Metal tras prototipo.
- **Sin** React Native, Electron, WebView, backend obligatorio ni servicios externos para ver el mapa.
- Detalle completo: `docs/ARCHITECTURE.md`.

## 2. Repositorios y sitios auditados

| Fuente | Qué es | Resultado |
| --- | --- | --- |
| `lmdatech/gta6-leonida-atlas` | Atlas web de Leonida (Vite/TS), 5,862 lugares, 3D Three.js, local-first | **AGPL-3.0 código** — referencia de diseño únicamente; datos GTADB CC BY 4.0 disponibles aguas arriba |
| `fbritoferreira/gta6` ("Open GTA 6 Map") | Mapa web de Leonida: teselas + 8,792 localizaciones + 1,021 places + geometrías | **FUENTE PRINCIPAL** — CC BY 4.0 con permiso explícito de reutilización |
| `opengtamap.org` / `map.gtadb.org` | Web GTADB (Map GTA) | Fuente de teselas "day" y landmarks (5,742) — CC BY 4.0; revisión anclada `7c64dae…` |
| `gta6map.io/es` | Guía/mapa comercial de GTA VI (post-lanzamiento) | **Referencia de cobertura** de la guía; sin licencia de datos — no se copia su DB |
| `mossepoch/gta6-safe-codes` | Códigos de cajas fuertes | CC BY 4.0 — complemento de categoría `safe` |

Clones locales de auditoría: `C:\Users\rayan\research\repos\`. Detalle: `docs/DATA_SOURCES.md`.

## 3. Licencias (resumen)

| Material | Licencia | Uso en VICE LIFE |
| --- | --- | --- |
| Datos/teselas Open GTA 6 Map | CC BY 4.0 | ✅ con atribución y aviso de cambios |
| Datos/teselas GTADB | CC BY 4.0 | ✅ con atribución (`gtadb.org` and contributors) |
| Códigos GTA6SafeCode | CC BY 4.0 | ✅ con atribución |
| Código Leonida Atlas | **AGPL-3.0-only** | ❌ cero copia (reimplantación limpia) |
| DB de marcadores gta6map.io | sin licencia de datos | ❌ solo taxonomía/cobertura |
| Capturas de pantalla del juego (upstream) | Rockstar IP (excluida del CC BY upstream) | ❌ fuera de la IPA (decisión L6) |
| Iconos tipo chincheta del mapa del juego | Rockstar IP | ❌ iconos propios + SF Symbols |

Auditoría completa y decisiones L1–L6: `docs/LICENSE_AUDIT.md` · Atribuciones de la app: `docs/THIRD_PARTY_NOTICES.md`.

## 4. Fuentes de datos y catálogo objetivo

- **Primaria:** Open GTA 6 Map — `locations.json` (8,792: coleccionables, cartas, armas, vehículos, cajas fuertes, robos/cajeros, actividades, tiendas…) + `places.json`, `roads/surface/land/districts` y 17,986 teselas. IDs estables (`clothing-001`, `L1`…), `confidence` y `region`.
- **Secundaria:** GTADB landmarks (5,742; 94 sin coordenadas) para cruce y teselas base "day".
- **Complemento:** GTA6SafeCode (códigos de cajas fuertes).
- **Cobertura objetivo (gta6map.io):** pisos francos, garajes, misiones (109+63), robos, actividades, coleccionables (incl. 18 series de cartas), vehículos, armas, estilo, comida/bebida. Matriz en `docs/DATA_SOURCES.md`.
- **Honestidad de datos:** las fuentes comunitarias discrepan entre sí (p. ej. meteoritos 327 vs 300). No se fabricarán datos para igualar cifras; cada registro lleva estado `confirmed/approximate/community/unverified/unknown`.
- **Fuera de alcance:** ubicaciones raras/trivia de mapa, y wiki (radio/personajes) salvo decisión futura.

## 5. Estrategia cartográfica 2D

- **Híbrido nativo:** pirámide de tiles raster (teselas gtadb "day", CC BY 4.0, reempaquetadas) con carga progresiva y LRU (~32–64 MB) + capa de geometrías vectoriales (OG6M roads/surface) + capa de POI con **clustering por viewport** calculado en Rust (`vice-spatial`) e instancing en Metal.
- Zoom continuo, panning fluido, capas independientes, filtros, fichas inferiores, miniaturas opcionales a zoom alto.
- **Adaptador de coordenadas obligatorio** (ver §7): cada punto conserva su original, espacio de origen, transformación y precisión.
- Se descarta MapLibre/Leaflet (web, dependencias pesadas). Evaluación y decisiones: `docs/ARCHITECTURE.md` §5.

## 6. Estrategia 3D

- Modo **opcional**, cargado bajo demanda, sin penalizar el 2D.
- **Prototipo pequeño primero** (una región representativa) antes de comprometer tecnología.
- RealityKit si la conversión de geometrías/tiles lo permite; Metal como fallback. **Sin** conversión automática de escenas Three.js.
- Los datos 3D se derivarán de fuentes CC BY 4.0 (geometrías OG6M/GTADB: footprints, carreteras, heightmaps), no de código AGPL de Leonida Atlas.

## 7. Coordenadas (hallazgo crítico)

- Leonida **no** usa lat/lon. Dos espacios planos **incompatibles** detectados:
  - `og6m-map-units`: x ∈ [177, 631], y ∈ [218, 774] (convención imagen, y hacia el sur).
  - `gtadb-ingame`: x ∈ [−9832, 3147], y ∈ [−8325, 9076].
- Anclaje "Vice Regal Hotel": (1409.4, 2803.2) vs (556, 424.4) → **sin transformación simple**; se requiere calibración por anclajes comunes.
- Diseñado adaptador con `source/source_id/coord_original/coord_space/coord_canonical/coord_transform/coord_precision` + espacio canónico `vice-canonical`. Registros sin coordenadas: consultables, nunca dibujados. Especificación: `docs/COORDINATES.md`.

## 8. Estructura del proyecto

Creada y verificada en `C:\Users\rayan\vice-life\`:

```
vice-life/
├── apps/ios/ · crates/{vice-core,vice-data,vice-search,vice-spatial,vice-progress,vice-backup}/
├── bindings/uniffi/ · data/{raw,normalized,manifests,licenses}/
├── docs/ · scripts/ · .github/workflows/
├── Cargo.toml (workspace) · .gitignore
```

- **Cambio documentado:** raíz `vice-life/` (nombre oficial) en vez de `vice-atlas/`.
- **Verificación:** `cargo test --workspace` → 6/6 tests OK en Windows.

## 9. Dependencias

| Área | Dependencias previstas | Licencia | Estado |
| --- | --- | --- | --- |
| Rust | `rusqlite` (bundled), `serde`, `uniffi`, `thiserror`, FTS5 (vía SQLite) | MIT/Apache-2.0/MPL | a añadir en Fase 1 — se minimizará la lista |
| Swift | SwiftUI, CloudKit, FileProvider/iCloud Drive, (RealityKit en Fase 5) | Apple SDK | — |
| Datos | Open GTA 6 Map, GTADB, GTA6SafeCode | CC BY 4.0 | auditadas |
| Sin | MapLibre, Leaflet, OpenLayers, RN, Electron | — | descartadas |

Ninguna dependencia añadida aún en los crates (scaffolds sin deps externas). `docs/THIRD_PARTY_NOTICES.md` se actualizará con cada SPDX añadido antes de la primera IPA.

## 10. Riesgos técnicos

1. **Desalineación de espacios de coordenadas** (OG6M vs GTADB) → mitigado con adaptador + prohibición de mezcla sin calibrar + tests de extent.
2. **Cobertura incompleta vs gta6map.io** → matriz de cobertura por categoría (Fase 2); relleno con verificación en juego; sin inventar datos.
3. **IP de Rockstar en capturas/iconos** → fuera de la IPA (L6); iconografía propia; disclaimer de fan project.
4. **Contaminación AGPL** → L1: sin copia de código de Leonida Atlas; control de similitud textual.
5. **Sin Mac local** → compilación iOS/firma solo en CI macOS; nada simulado (ver `docs/ENVIRONMENT.md`).
6. **UniFFI + Swift 6 concurrency** → spike en Fase 1; bindings delgados.
7. **Conflictos de sincronización (CloudKit)** → LWW + historial + backups versionados; sync opcional que nunca bloquea.

## 11. Problemas conocidos (Fase 0)

- Pendiente de verificar si las capturas `screenshots/*.jpg` de Open GTA 6 Map están íntegramente cubiertas por su CC BY 4.0 (la salvedad del LICENSE excluye "in-game screenshots" de Rockstar). Por defecto: no empaquetar.
- Pendiente calibrar `T_gtadb→canonical` con ≥3 anclajes comunes verificados (programado Fase 2).
- `gta6map.io` no expone API pública; la comparación de cobertura será manual/asistida, sin scraping de su base de datos.
- Los agentes de investigación web en paralelo se cancelaron por interrupción del usuario; la auditoría se completó inline con verificaciones directas (clones, GitHub raw, fetch de ToS/créditos). Puede haber detalles menores de 3D de Leonida Atlas no exhaustivamente catalogados — irrelevante para Fase 0 dado que no se usará su código ni sus assets 3D.

## 12. Próximas tareas (Fase 1)

1. `vice-core`: tipos de dominio + adaptador de coordenadas con tests de round-trip.
2. `vice-data`: importador de Open GTA 6 Map (`locations/places/roads/…`) → modelo normalizado + manifiesto de procedencia.
3. Primer pipeline SQLite (esquema + migración 0001) y `vice-search` con FTS5.
4. `bindings/uniffi`: spike de bindings Swift generados desde los crates.
5. `ci.yml` real (fmt/clippy/test) + `scripts/fetch-data` con hashes verificables.
6. Comienzo de Fase 3 solo después de que los datos normalizados sean consultables desde Rust.

---

*Fin del informe Fase 0.*
