# VICE LIFE — Fuentes de datos

> Fase 0/1 · Actualizado 2026-12-14
> **Fuente única del catálogo de la app (directiva del usuario):** dump local `C:\Users\rayan\gta6map\`
> ("esta informacion y solo esta informacion… es la correcta para los elementos de la app").
> Contenido = todo lo del dump (5.538 marcadores, 110 categorías, 255 vehículos). Sin inventar datos.

## 0. Fuente de verdad del catálogo — dump gta6map local

| Ruta | Contenido | Esquema |
| --- | --- | --- |
| `data/markers.json` | **5.538 marcadores** | `{id, name_en, name_es, category, group, x, y, description_en, description_es, detail_en, detail_es, extra}` — todos con coordenadas |
| `data/categories.json` | **110 categorías** | `{id, group, group_name_en, name_en, name_es, icon, min_zoom, progress, marker_count}` |
| `data/vehicles.json` | **255 vehículos** | `{key, name_en, name_es, family, page, standout_count, spawn_points[[x,y]…]}` |
| `data/lines.json` | 48 polilíneas | rutas de vuelo / líneas del mapa |
| `data/item-images.json` | 258 items | `{id: {src, w, h}}` |
| `images/` | 143 iconos/imagenes webp | iconos de categoría, radio, vehículos, armas |
| `data/markers.csv` | mismos marcadores en CSV (`;`) | uso auxiliar |
| `data/*.json` (hash) + `js/` | bloques crudos por idioma y chunks originales | material de extracción |
| `gta6map-es.html`, `resumen.md`, `extract.mjs`, `consolidate.mjs` | página y scripts de extracción | documentación del dump |

**Estadísticas verificadas:**

- Marcadores por grupo: collectibles 1.498 · vehicles 915 · activities 771 · robberies 631 · food-drink 546 · cards 485 · missions 316 · weapons 142 · style 131 · local-places 77 · important 26.
- Top categorías: atm 348, meteorite 300, bus-stop 287, yellow-loot-box 273, standout-vehicle 272, random-event 246, scoop-container 214, under-the-bridge 202, street-food 163, bar 157, safe 143…
- `extra` presente en 435 marcadores (p. ej. facilidades de tiendas, seguridad/botín de atracos).
- Localización: `name_es` en 5.012/5.538, `description_es` en 4.373/5.538, `detail` en 1.830.
- 71 de 110 categorías con `progress: true` (seguimiento de progreso).
- Vehículos: car 144, work 40, boat 30, bike 23, air 13, trailer 5; todos con `spawn_points`.
- Coordenadas `x,y` = plano del mapa de gta6map.io (no lat/lng). Extent: x ∈ [−9708, 2790], y ∈ [−8316, 9414] — **compatible con el espacio `gtadb-ingame`** (extent GTADB x ∈ [−9832, 3147], y ∈ [−8325, 9076]; teselas base de gtadb.org, ver `docs/COORDINATES.md`).

**Procedencia y licencia:** gta6map.io no publica licencia de datos (ToS 2026-12-13). El usuario aporta esta copia local para uso personal (IPA Ad Hoc, sin redistribución) — decisión **L7** en `docs/LICENSE_AUDIT.md`. Atribución de cortesía en la app.

**Uso en la app:** se importan **todos** los registros del dump como elementos de la app (el dump define el alcance). Los IDs (`id`, `category`, `key`) se conservan como `source_id` para que favoritos/progreso sobrevivan a actualizaciones.

## Principios

1. No inventar información del juego. Todo dato se etiqueta como `confirmed` / `approximate` / `community` / `unverified` / `unknown`.
2. Los identificadores originales de cada dataset se conservan (`source` + `source_id`) para que favoritos y progreso sobrevivan a actualizaciones.
3. Los registros sin coordenadas son consultables pero **no** se dibujan en el mapa.
4. Cada fuente se importa, normaliza y atribuye por separado. Nunca se mezclan licencias en un mismo blob sin trazabilidad.

## Fuentes primarias (datos reutilizables)

### 1. Open GTA 6 Map — `fbritoferreira/gta6` — **FUENTE PRINCIPAL**

| Campo | Valor |
| --- | --- |
| Repositorio | https://github.com/fbritoferreira/gta6 |
| Web / demo | https://fbritoferreira.github.io/gta6/ |
| Licencia datos | **CC BY 4.0** (LICENSE del repo: "data, tiles and other original material") |
| Permiso explícito | README: *"you can use it in your own map, app or tool"* |
| Atribución sugerida | `Map data from Open GTA 6 Map (fbritoferreira), CC BY 4.0` + enlace al repo |
| Contenido | Teselas de mapa, coleccionables, actividades, servicios, lugares con análogo real y capturas |
| Snapshot auditado | clon local `research/repos/fbritoferreira-gta6` (2026-12-13) |

**Datasets en `public/data/`:**

| Archivo | Registros / forma | Contenido |
| --- | --- | --- |
| `locations.json` | 8,792 objetos | Puntos de interés "obtenibles": loot, eventos, vehículos, cartas, tiendas, comida, transporte, contenedores SCOOP, armas, meteoritos, cajas fuertes, paquetes, easter eggs, puentes, revistas, stunts, WAiNK, flamencos, cajeros, arte urbano… |
| `places.json` | 1,021 objetos | Edificios/servicios nombrados (hoteles, transporte, tiendas, ocio, naturaleza, casas seguras) con análogo real |
| `roads.json` | GeoJSON, 6,337 LineString | Red viaria (`kind`: street, minor, …) |
| `surface.json` | GeoJSON, 3,496 features | Superficies (agua/tierra/urbanizado) |
| `land.json` | 762 anillos | Contorno de tierra |
| `districts.json` | 10 distritos | Polígonos `rings` + centroide |
| `categories.json` | 5 grupos, N `kinds` | Taxonomía: Collectibles, Activities, Crime, Places, Other |
| `labels.json` | etiquetas | Nombres de regiones/áreas con posición |
| `routes.json` | 25 | Referencias de rutas (ej. `I-297`) |
| `removed.json` | — | Registros retirados (control de calidad) |

**Esquema de `locations.json` (muestra real):**

```json
{
  "id": "clothing-001",
  "kind": "shop",
  "x": 501.5,
  "y": 456.8,
  "name": "Stock 305",
  "type": "Clothes shop",
  "description": "A streetwear store in Stockyard…",
  "screenshot": "screenshots/clothing-001.jpg",
  "area": "Vice City",
  "region": "vice",
  "confidence": "community",
  "source_urls": [],
  "edition": "ultimate"
}
```

- `id` estable y conservable (p. ej. `clothing-001`, `L1`).
- `confidence`: `community` (4,105) / ausente (5,701) / `unverified` (6) / `press` (1).
- `region`: `vice`, `keys`, `gellhorn`, `hamlet`, `ambrosia`, `capri`, `watson`, `kalaga`, `grassrivers`, …
- Coordenadas planas `x,y` (ver `docs/COORDINATES.md`). Sin geometrías GeoJSON en `locations.json`; la geometría (carreteras, superficies) está separada.
- Teselas: 17,986 archivos en `public/tiles/{day,night}` + `tiles-low`. Índice completo de artefactos en `assets.json`.

**Por qué es la fuente principal:** cubre exactamente el alcance pedido (contenido obtenible: coleccionables, cartas, armas, vehículos, cajas fuertes, actividades, robos/cajeros, tiendas), con IDs estables, descripciones, capturas y licencia permisiva. Sus `kinds` (flamingo 124, streetart 112, meteorite 327, scoop 370, card 599…) coinciden en gran medida con las categorías de gta6map.io.

**Advertencias:** los conteos difieren de gta6map.io (p. ej. meteoritos 327 vs 300; contenedores SCOOP 370 vs 214) — los datasets comunitarios no son idénticos. Trataremos cada registro con su `confidence` y actualizaremos por verificación en juego, sin fabricar datos para igualar cifras ajenas.

### 2. GTADB / Map GTA — `rolux/gtadb.org` — **teselas + referencias cruzadas**

| Campo | Valor |
| --- | --- |
| Repositorio | https://github.com/rolux/gtadb.org |
| Mapa | https://map.gtadb.org |
| Licencia datos | **CC BY 4.0** (verificado en THIRD_PARTY_LICENSES.md de Leonida Atlas y en créditos de gta6map.io) |
| Licencia código GTADB | **MIT** (solo si se copia código directamente de gtadb.org) |
| Revisión anclada (landmarks) | `7c64dae0f7ca1a7487b4ef0655b0efafbc2b98c1` |
| Revisión anclada (basemap Yanis v16) | `7c3f8c295d64254e6b6d269b77c6f84fc4339f9c` (referencia de Leonida Atlas) |

**`map/data/6/landmarks.json` (revisión auditada):** 5,742 landmarks en esquema posicional (array):

```
[inGameAddress, inGameCoordinates[x,y] | [], pixelCoords[x,y] | [],
 realWorldAddress, realWorldLatLon[lat,lon] | [], pixelCoords2 | [],
 tags[], idHash, timestamps[]]
```

- 5,648 con `inGameCoordinates`; **94 sin coordenadas** (consultables, no mapables).
- Tags: `l4`, `enterable`, `residential`, `unconfirmed`, `retail`, `transportation`, `demolished`, `natural`, `industrial`, `hotel`, `leisure`, …
- Teselas "day" (mapa estilo juego sin iconos ni etiquetas) publicadas en el repo: **esta es la base cartográfica que usaremos** (misma que confirman Open GTA 6 Map y gta6map.io).

**Uso previsto:** teselas base del mapa 2D + verificación cruzada de lugares. No es la fuente principal del catálogo "obtenible" (está orientado a landmarks/edificios).

### 3. GTA6SafeCode — `mossepoch/gta6-safe-codes` — **códigos de cajas fuertes**

| Campo | Valor |
| --- | --- |
| Repositorio | https://github.com/mossepoch/gta6-safe-codes |
| Web | https://gta6safecode.com/ |
| Licencia datos | **CC BY 4.0** |
| Revisión anclada (referencia) | `bd1ba668f6121cc80c21e3388ed0d100105ed584` |
| Contenido | `data/safes.json` — códigos de cajas fuertes y puertas; posiciones aproximadas |

**Uso previsto:** complemento de la categoría `safe` (143 cajas fuertes en gta6map.io / 326 `safe` en Open GTA 6 Map). Los códigos se ocultan tras interacción explícita del usuario (patrón ya usado por Leonida Atlas).

## Fuente de referencia de cobertura (NO es fuente de datos)

### 4. GTA6MAP.IO

| Campo | Valor |
| --- | --- |
| Web | https://gta6map.io/es |
| Licencia de su base de datos de marcadores | **Sin licencia de reutilización** — sin API pública; ToS (2026-12-13) sin permiso de copia de datos |
| Rol para VICE LIFE | **Referencia de taxonomía y cobertura** (qué categorías y conteos debe cubrir la guía) |
| Software del visor | OpenLayers (BSD-2-Clause) — no se usa en VICE LIFE |
| Iconos | Phosphor (MIT), Material Symbols (Apache-2.0), game-icons.net (CC BY 3.0) |
| Iconos tipo "chincheta" | Reproducen iconos del mapa del juego — **propiedad de Rockstar; no copiar** |

**Decisión documentada:** gta6map.io define el *qué* debe contener la guía (catálogo de categorías y conteos objetivo), pero **no se copia ni se scrapea su base de datos**. El catálogo se construye desde las fuentes CC BY 4.0 (Open GTA 6 Map, GTADB, GTA6SafeCode) y se contrasta con gta6map.io para detectar huecos de cobertura, que se rellenan con verificación en juego y notas del usuario.

**Taxonomía de cobertura objetivo (gta6map.io/es, dic-2026):**

| Grupo | Categorías (conteos de referencia) |
| --- | --- |
| Importante | Pisos francos (5), Garajes (21) |
| Misiones | 109 principales (5 capítulos) + 63 Strangers and Freaks + eventos aleatorios (130) + easter eggs (70) |
| Robos | Robos relámpago (35), cajeros (348), préstamos (7), bancos (22), grandes bancos (8), operaciones ilegales (40), laboratorios (20), peristas (14), cajas fuertes (143) |
| Actividades | Pesca (35), animales únicos (9) y raros (40), golf (5), baloncesto (100), billar (17), carreras (53), campos de tiro (15), recreativas (31), carreras de drones (42), gimnasios (11), discotecas (5), meditación (11), saltos acrobáticos (130), vuelos bajo puentes (202), vuelos a cuchillo (40), saltos BASE (25) |
| Coleccionables | WAiNK (108), Peewees (4), Anticisterna (15), libros (7), revistas/cómics (27), playlists (7), murales (5), meteoritos (300), flamencos (124), arte urbano Ahol (112), doblones (103), tesoros Kenton (41), submarinos (33), relojes (35), cajas amarillas (273), SCOOP (214), revistas de estilo (45) |
| Cartas | 18 series (~480 total) |
| Vehículos | Destacados (265), encargos (Randy 10, Moses 7, Wyman 15), talleres (14), Pay 'n' Spray (19), gasolineras (57), lavaderos (6), cargadores (126), paradas bus (287), tren (31), ferri (2), aeropuertos (10), helipuertos (56), alquiler (3) |
| Armas | Únicas (115), Ammu-Nation (24) |
| Estilo | Ropa (67), calzado (17), peluquería (18), tatuajes (11), electrónica (18) |
| Comida/bebida | Minisúpers (72), comida rápida (34), cafeterías (106), licorerías (14), bares (157), comida callejera (163) |
| Wiki | Vehículos con estadísticas, armas con estadísticas, radio (21 emisoras, 742 canciones), personajes, regiones, animales |

## Fuentes auditadas y descartadas / limitadas

| Fuente | Motivo |
| --- | --- |
| `lmdatech/gta6-leonida-atlas` | Código **AGPL-3.0-only**: no se copia ni se porta código. Sus datos derivados de GTADB son CC BY 4.0 pero la fuente aguas arriba (GTADB) es preferible. Útil como referencia de arquitectura (esquemas, adapter de coordenadas, gestión de incertidumbre). |
| Imágenes oficiales de Rockstar | Prohibidas sin autorización. Las capturas que usemos serán propias o de fuentes CC BY (Open GTA 6 Map incluye `screenshot` por localización bajo CC BY 4.0, con la salvedad de que sean capturas del juego — ver LICENSE_AUDIT.md). |

## Estados de verificación de datos (modelo)

| Estado | Significado |
| --- | --- |
| `confirmed` | Verificado en juego (por el usuario) o por fuente de alta confianza con evidencia |
| `approximate` | Posición/dato aproximado de reconstrucción comunitaria |
| `community` | Aportación comunitaria sin verificación independiente |
| `unverified` | Marcado como no verificado por la propia fuente |
| `unknown` | Se desconoce; no se inventa |

## Pipeline de datos previsto (Fase 2)

```
data/raw/          snapshots descargados (gitignored; scripts/fetch-data.*)
      │  validación de hash + licencia
      ▼
vice-data (Rust)   normalización → modelo Place/Collectible/Mission/…
      │  deduplicación por (source, source_id) + anclajes espaciales
      ▼
data/normalized/   dataset versionado (commit) + manifiesto con atribuciones
      │
      ▼
SQLite (app)       importación transaccional con migraciones
```

## Preguntas abiertas

1. Los conteos de Open GTA 6 Map ≠ gta6map.io. ¿Priorizamos cobertura de gta6map.io con datos verificados en juego sobre el dataset CC BY? (Default: sí, con `confidence` explícita y sin inventar posiciones.)
2. Capturas de Open GTA 6 Map: confirmar que las `screenshots/*.jpg` están cubiertas por el CC BY 4.0 del repo (el LICENSE habla de "data, tiles and other original material"); si hubiera duda, se excluyen y se usan capturas propias.
3. ¿Incluimos la sección wiki de radio/personajes? (Fuera del alcance "obtenible" estricto; opcional en Fase 3+.)
