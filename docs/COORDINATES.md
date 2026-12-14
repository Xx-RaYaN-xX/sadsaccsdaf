# VICE LIFE — Sistemas de coordenadas y adaptador cartográfico

> Fase 0 · 2026-12-13 · Hechos verificados sobre los datasets; el adaptador se implementa en Fase 1 (`vice-core` / `vice-spatial`).

## Regla de oro

**Leonida no usa coordenadas geográficas convencionales.** No existe lat/lon del mundo real para el
mundo del juego (los `realWorldLatLon` de GTADB son *análogos del mundo real* de los edificios, no
posiciones del juego). No se proyecta nada a WGS84 ni se inventan transformaciones geográficas.

Cada registro conserva:

| Campo | Descripción |
| --- | --- |
| `source` | Dataset de origen (`open-gta6-map`, `gtadb`, …) |
| `source_id` | ID original inmutable (p. ej. `clothing-001`, `L1`) |
| `coord_original` | Tupla tal cual viene del dataset (números crudos) |
| `coord_space` | Nombre del sistema de origen (`og6m-map-units`, `gtadb-ingame`, …) |
| `coord_canonical` | Posición en el espacio canónico VICE LIFE (derivada) |
| `coord_transform` | ID + parámetros de la transformación aplicada (afín 2D documentada) |
| `coord_precision` | `exact` / `approximate` / `unknown` + radio de error si se conoce |
| `coord_source_note` | Fuente/evidencia de la posición (ej. "community reconstruction") |

Ninguna transformación es destructiva: el original siempre se puede recuperar.

## Sistemas de origen verificados

### A. `gta6map-plane` — dump local gta6map (**espacio de trabajo de la app**)

- **Tipo:** plano cartesiano en unidades del mapa de gta6map.io. **No** lat/lon, **no** EPSG.
- **Ejes:** `x` crece hacia el este; `y` crece hacia el **norte** (convención gtadb-ingame; ancla: Jason's House en los Cayos → y negativa).
- **Extent del contenido (verificado sobre el dump 2026-12-14):**
  - markers (5.538): x ∈ [−9708, 2790], y ∈ [−8316, 9414]
  - spawn_points de vehículos (5.797 pts): x ∈ [−9409, 2624], y ∈ [−7424, 9429]
  - lines (48): x ∈ [−8801, 1187], y ∈ [−6164, 8346]
- **Plano declarado** (`GTA6MAP_PLANE_BOUNDS` en `vice-core`): x ∈ [−12000, 5000], y ∈ [−11000, 11000] (margen sobre todo el contenido + basemap GTADB).
- **Campos:** `x`, `y` (f64) en cada marcador; `spawn_points: [[x,y]…]` en vehículos; arrays de puntos en `lines.json`.
- Implementación: `crates/vice-core/src/coord.rs` (`CoordSpace::Gta6MapPlane`, `Gta6MapAdapter`).

### B. `gtadb-ingame` — GTADB / Map GTA (basemap)

- **Tipo:** plano cartesiano "in-game" de la reconstrucción comunitaria. **No** lat/lon.
- **Extent observado (landmarks.json @ rev 7c64dae):** x ∈ [−9832.10, 3147.43], y ∈ [−8325.01, 9076.34] (5,648 de 5,742 registros posicionados; 94 sin coordenadas).
- **Convención de ejes:** según el módulo `leonida-coordinates.ts` de Leonida Atlas (que consume este dataset), `y` GTADB equivale al "north" canónico y el mundo 3D invierte el eje Z (`z = north × −2`); el mapa SVG usa `y = world.z`. En pantalla, el norte del juego apunta hacia arriba. *Verificación de signo pendiente con anclajes comunes (Fase 2).*
- **Segundo juego de coordenadas "pixel":** 2,785 landmarks llevan además `pixelCoords` (x ∈ [49, 4508], y ∈ [51, 2612]) — posición sobre una imagen de mapa concreta. **No usar** como espacio de trabajo; solo como evidencia.
- **Campos posicionales (array):** `[inGameAddress, inGameCoordinates[x,y]|[], pixelCoords|[], realWorldAddress, realWorldLatLon|[], pixelCoords2|[], tags[], idHash, timestamps[]]`.
- **Escala:** Leonida Atlas calibra `1 unidad GTADB ≈ 2 metros de mundo` (`WORLD_METRES_PER_GTADB_UNIT = 2`), declarado como "rounded community-data calibration; not an official measurement". Nosotros lo adoptamos como **aproximación rotulada**, nunca como medida oficial.

### C. Relación entre A y B

`gta6map-plane` y `gtadb-ingame` son **numéricamente el mismo plano** (extents coincidentes dentro del ~2–4 %; el dump de gta6map se dibuja sobre las teselas "day" de gtadb.org). **Transformación: identidad** (`T_gta6map→gtadb = I`), con calibración visual pendiente en Fase 4 (comprobar alineación marcadores↔tesela con ≥3 anclajes).

Históricamente se detectó un tercer espacio (`og6m-map-units`, Open GTA 6 Map: x ∈ [177, 631], y ∈ [218, 774], eje y hacia el sur) **incompatible** con el anterior — anclaje "Vice Regal": (556, 424) vs (1409, 2803). Ese dataset queda **fuera del catálogo de la app** (directiva 2026-12-14: solo el dump gta6map); se documenta por si se usara en el futuro como capa auxiliar, en cuyo caso exigiría calibración por anclajes (≥3 comunes verificados).

## Espacio canónico VICE LIFE: `vice-canonical`

Propuesta (se fija en Fase 1 tras calibración):

- Unidades: **decímetros del mapa de juego** (enteros `i64` para índices estables) — elegir escala 1:1 con `og6m-map-units × 100` como derivación inmediata.
- Ejes: `east` (+E), `north` (+N, hacia el norte del juego) — derivado de `og6m-map-units` con inversión de Y (`north = (y_max − y) × k`).
- Origen: esquina NO del extent de contenido, documentado en `data/manifests/coordinates.json`.
- Cada `coord_transform` se registra como matriz afín 2D `[a b tx; c d ty]` + id (`og6m→canonical@v1`).

```
og6m (x, y)  ──T_og6m──►  vice-canonical (east, north)
gtadb (x, y) ──T_gtadb─►  vice-canonical (east, north)   [tras calibración por anclajes]
```

## Transformaciones concretas conocidas (referencia, reimplementadas en Rust)

Del análisis de Leonida Atlas (solo matemática, sin copiar código):

```
gtadbToCanonical(p)  = { east: p.x, north: p.y }
canonicalToWorld(p)  = { x: p.east × 2, z: p.north × −2 }     // Three.js (Y hacia arriba, Z hacia el sur)
worldToMap(p)        = { x: p.x, y: p.z }                     // mapa 2D (Y hacia abajo)
Leaflet CRS.Simple   = raw (lat=y, lng=x) sin proyección
```

VICE LIFE usará su propia factorización (`og6m→canonical→screen`, `gtadb→canonical`), con tests de round-trip.

## Reglas de renderizado (Fase 4)

1. El motor 2D trabaja en `vice-canonical` y proyecta a píxeles de pantalla con una transformación de cámara (escala + traslación) — zoom continuo, sin redondeos prematuros.
2. Las teselas gtadb "day" se alinean al extent de `gtadb-ingame`; si se combinan con datos `og6m-map-units`, **la calibración T_gtadb debe existir primero**. Alternativa de Fase 4: rasterizar/carproyectar nuestro propio basemap derivado de geometrías `og6m` (roads/surface/land), lo que evita el problema de mezclar espacios.
3. Registros sin coordenadas: visibles en listas/buscar, **fuera** del pipeline de dibujo (flag `has_position=false`).
4. Precisión en fichas: mostrar badge `approximate` / `community` / `unverified` y nunca redibujar un punto como "exacto".

## Tests obligatorios (Fase 1/2)

- Round-trip `original → canonical → original` con error 0 para ids de cada fuente.
- Contención en extent: todo punto normalizado cae dentro de los bounds declarados.
- Unidad de distancia: `gtadbDistance × 2 ≈ worldDistance` (se tolera el redondeo declarado).
- Estabilidad de IDs: actualización de dataset no altera `coord_original` de registros existentes salvo cambio justificado con nota.
