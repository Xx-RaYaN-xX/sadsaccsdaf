# VICE LIFE — Auditoría de licencias

> Fase 0 · 2026-12-13 · Todos los extremos se han verificado leyendo los ficheros citados de los repositorios clonados o las páginas de crédito/ToS indicadas.
> Principio rector: **separar fuentes, atribuciones y obligaciones**. Una licencia de datos nunca implica derechos sobre gráficos, imágenes o reconstrucciones 3D. Nada de AGPL entra en el código de VICE LIFE.

## Matriz resumen

| Componente | Licencia | ¿Reusable en VICE LIFE (app privada, IPA propia)? | Condiciones |
| --- | --- | --- | --- |
| Open GTA 6 Map — datos, teselas, material original | **CC BY 4.0** | **Sí** | Atribución, enlace a licencia, indicar cambios. Ver texto del repo (`fbritoferreira/gta6/LICENSE`). |
| Open GTA 6 Map — capturas `screenshots/*.jpg` | Presumiblemente CC BY 4.0 ("data… and other original material") | Sí, con reserva | **Verificación pendiente** (pregunta abierta). Si duda → excluir, usar capturas propias. |
| Open GTA 6 Map — iconos fallback `icons/*.svg` y glifos de `scripts/make-pins.ts` | **ISC** (Lucide) | Sí | Mantener `icons/LICENSE`. |
| GTADB (`rolux/gtadb.org`) — datos y teselas | **CC BY 4.0** | Sí | Atribución `gtadb.org` and contributors. Anclar revisión. |
| GTADB — código | **MIT** | Sí (si se copia) | Conservar copyright notice. No copiamos código: reimplantamos. |
| GTA6SafeCode (`mossepoch/gta6-safe-codes`) — `safes.json` | **CC BY 4.0** | Sí | Atribución GTA6SafeCode / gta6safecode.com. Sin endoso. |
| Leonida Atlas (`lmdatech/gta6-leonida-atlas`) — código | **AGPL-3.0-only** | **NO se copia** | AGPL obligaría a publicar el código fuente de la app (incluido servicio de red). Solo uso como referencia conceptual. Reimplementación limpia. |
| Leonida Atlas — datos derivados de GTADB | CC BY 4.0 | Sí vía fuente aguas arriba | Preferimos importar de GTADB directamente. |
| Leonida Atlas — texturas Poly Haven (3D) | CC0-1.0 | Sí | Irrelevantes para Fase 0; si se usan en Fase 5, mantener manifest de origen. |
| gta6map.io — base de datos de marcadores | **Sin licencia de reutilización** (ToS 2026-12-13) | **NO se copia** | Solo referencia de taxonomía/cobertura. Sin scraping de su DB. |
| gta6map.io — teselas | CC BY 4.0 (originarias de gtadb.org) | Sí vía fuente aguas arriba | Usamos las teselas de GTADB, no las suyas. |
| gta6map.io — iconos Phosphor / Material Symbols / game-icons.net | MIT / Apache-2.0 / CC BY 3.0 | Sí | Solo si se incorporan esos sets; preferimos SF Symbols + iconos propios. |
| Iconos tipo chincheta que imitan el mapa del juego (gta6map.io) | **Rockstar IP** | **NO** | Diseñaremos iconos propios. |
| MapLibre GL JS (Open GTA 6 Map), Leaflet (Leonida Atlas), OpenLayers (gta6map.io) | BSD-2 / BSD-2 / BSD-2 | N/A | No se usan: el render es nativo (Metal/CoreGraphics). |
| Nombres, marcas, mapas y arte de GTA VI / Rockstar / Take-Two | Rockstar / Take-Two IP | **NO se redistribuyen** | App fan no oficial, uso personal. Sin imágenes oficiales. Disclaimer obligatorio. |
| SF Symbols / tipografías del sistema Apple | Licencia de SDK Apple | Sí en iOS | Uso según HIG/SDK. |

## Detalle por fuente

### 1. Open GTA 6 Map (`fbritoferreira/gta6`) — CC BY 4.0

Texto verificado en `LICENSE`:

> "The data, tiles and other original material in this repository are licensed under the Creative Commons Attribution 4.0 International License (CC BY 4.0) […] Suggested credit: "Map data from Open GTA 6 Map (fbritoferreira), CC BY 4.0" with a link to this repository."

Salvedades del propio LICENSE:

- Los iconos fallback (`icons/*.svg`) y glifos de pines (`scripts/make-pins.ts`) son de **Lucide (ISC)**.
- **"This license does not cover material owned by others. Grand Theft Auto, its names and logos, the game's map art and in-game screenshots belong to Rockstar Games and Take-Two Interactive and are not licensed here."**

**Implicación crítica:** las *capturas de pantalla del juego* que acompañan a algunas localizaciones pertenecen a Rockstar y **no quedan cubiertas por el CC BY 4.0 del repo**. Decisión: **no empaquetar esas capturas en la IPA** salvo confirmación/expediente de uso propio sin redistribución que el usuario decida bajo su responsabilidad; el plan por defecto es usarlas solo como referencia local durante el desarrollo y mostrar en la app iconografía propia + descripción. (Consulta abierta #2 en DATA_SOURCES.md.)

Obligaciones CC BY 4.0 que asumimos:
1. Crédito visible en la app (Ajustes → Acerca de / créditos de datos).
2. Enlace a la licencia y al repositorio.
3. Indicar si se realizaron cambios (normalización, filtros, traducciones, recorte de categorías).
4. No sugerir endoso del licenciante.

### 2. GTADB (`rolux/gtadb.org`) — datos CC BY 4.0 / código MIT

Verificado vía `THIRD_PARTY_LICENSES.md` de Leonida Atlas (declaración de tercero sobre la fuente) y créditos de gta6map.io ("GTA VI Map Tiles by gtadb.org and contributors, licensed under CC BY 4.0"). Revisión de landmarks anclada: `7c64dae0f7ca1a7487b4ef0655b0efafbc2b98c1`.

- Datos y teselas: CC BY 4.0 → atribución `gtadb.org` and contributors.
- Código GTADB: MIT → irrelevante si no copiamos código (reimplantamos algoritmos propios en Rust/Swift).

### 3. GTA6SafeCode (`mossepoch/gta6-safe-codes`) — CC BY 4.0

Verificado vía `THIRD_PARTY_LICENSES.md` de Leonida Atlas: snapshot `safes.json` sin modificar, posiciones aproximadas, atribución GTA6SafeCode. Asumimos la misma obligación de atribución si incorporamos códigos.

### 4. Leonida Atlas (`lmdatech/gta6-leonida-atlas`) — AGPL-3.0-only

`LICENSE` = GNU AGPL v3; `NOTICE` = "version 3 only". **Análisis de obligaciones AGPL:**

- Copiar, modificar o derivar su código haría que VICE LIFE estuviera sujeta a AGPL: habría que publicar el código fuente completo de la aplicación (§5, §13 — incluye el "servicio de red" si lo hubiera) bajo AGPL al distribuir la IPA.
- VICE LIFE es una app privada distribuida como IPA firmada; el usuario **no quiere** someter su código a AGPL ni publicarlo.
- **Decisión: no copiar, pegar ni portar código de Leonida Atlas.** Se usa exclusivamente como referencia de diseño (esquemas de datos, patrón de adaptador de coordenadas, manejo de "uncertain/unpositioned", flujo de backup). Toda implementación se escribe desde cero en Rust/Swift.
- Riesgo residual: similitud funcional inevitable (no es protegible) vs. similitud textual (evitar). Regla para el equipo: quien lea código AGPL para referencia no debe escribir el módulo equivalente copiando estructura literal; documentar decisión por módulo.

### 5. GTA6MAP.IO — sin licencia de datos

`/es/terms-of-service` (actualizado 2026-12-13) y `/es/credit` verificados:

- Sin licencia CC ni permiso de extracción de su base de datos; sin API pública detectada (endpoints probados → 404).
- Contenido de usuarios enviado al sitio queda licenciado al sitio ("free, permanent, worldwide permission").
- **Decisión: referencia de taxonomía/cobertura exclusivamente.** No scraping, no copia de marcadores, no hotlinking de sus assets.

### 6. Propiedad intelectal de Rockstar / Take-Two

- Nombre del producto: **VICE LIFE** (no usa marcas de GTA/VICE CITY como nombre de producto — "Vice" como referencia estética, disclaimer de fan project en la app).
- Sin arte oficial, logos, mapas oficiales ni capturas redistribuidas.
- Disclaimer obligatorio: proyecto fan no oficial, no afiliado a Rockstar Games ni Take-Two Interactive.

## Cumplimiento para la IPA privada

La distribución es **Ad Hoc a un dispositivo propio** (Apple Developer propio). Incluso en distribución privada:

1. Se incluye `THIRD_PARTY_NOTICES.md` en el repo y una vista de créditos en la app (obligación CC BY).
2. No se incluyen credenciales, claves ni certificados en el repo (secretos en GitHub Actions).
3. Si en el futuro se publicara la app en App Store, reevaluar: visibilidad pública aumenta el escrutinio de atribución y de la salvedad de capturas de Rockstar.

## Decisiones registradas

| # | Decisión | Fecha | Motivo |
| --- | --- | --- | --- |
| L1 | No copiar código AGPL (Leonida Atlas) | 2026-12-13 | Evitar contaminación AGPL de la app |
| L2 | Dataset primario = Open GTA 6 Map (CC BY 4.0) | 2026-12-13 | Licencia permisiva + alcance "obtenible" + IDs estables |
| L3 | Teselas base = gtadb.org "day" (CC BY 4.0) | 2026-12-13 | Misma base que usan Open GTA 6 Map y gta6map.io; atribución clara |
| L4 | gta6map.io = solo cobertura; sin copia de datos | 2026-12-13 | Sin licencia de datos / sin API |
| L5 | Iconos de pines propios (SF Symbols + SVG propios) | 2026-12-13 | Los iconos del juego son Rockstar IP; los pines de gta6map.io los imitan |
| L6 | Capturas del juego de terceros fuera de la IPA por defecto | 2026-12-13 | Salvedad del LICENSE de Open GTA 6 Map: screenshots = Rockstar IP |
| L7 | Dump local `C:\Users\rayan\gta6map\` = fuente única del catálogo de la app (directiva del usuario 2026-12-14) | 2026-12-14 | El usuario aporta y posee la copia local; uso personal, IPA Ad Hoc a dispositivo propio, **sin redistribución ni publicación**. gta6map.io no licencia su base de datos: riesgo residual aceptado y documentado. Si algún día se publicara la app, el catálogo debe reemplazarse por fuentes CC BY 4.0 (Open GTA 6 Map / GTADB) o negociar permiso. Atribución a gta6map.io incluida en THIRD_PARTY_NOTICES como cortesía. |
