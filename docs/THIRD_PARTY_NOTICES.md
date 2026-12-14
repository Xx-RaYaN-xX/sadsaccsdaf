# VICE LIFE — Third-party notices

Este fichero reproduce las atribuciones exigidas por las licencias de los materiales de terceros
utilizados en VICE LIFE. Debe acompañar a la distribución (IPA) y mostrarse en la aplicación
(Ajustes → Acerca de → Créditos de datos).

---

## Product disclaimer

VICE LIFE is an independent, unofficial fan project. It is not affiliated with, endorsed by, or
sponsored by Rockstar Games or Take-Two Interactive. Grand Theft Auto, GTA, Grand Theft Auto VI,
GTA VI and all related names, logos, and artwork are trademarks and copyrights of Rockstar Games
and Take-Two Interactive. No official Rockstar imagery is redistributed with this application.

---

## Map tiles and community map data — gtadb.org

GTA VI map tiles and community reconstruction data by **gtadb.org and contributors**,
licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

- Source: https://github.com/rolux/gtadb.org
- Map: https://map.gtadb.org
- Base tile set used: "day" (in-game style map without icons or labels)
- Pinned landmark catalogue revision: `7c64dae0f7ca1a7487b4ef0655b0efafbc2b98c1`

Changes made by VICE LIFE: coordinates are re-projected into VICE LIFE's canonical map space;
tiles are repackaged into the application's tile pyramid; community records are filtered to
in-game obtainable content and re-labelled with VICE LIFE verification states.

---

## Collectibles, activities and service locations — Open GTA 6 Map

Map data (collectibles, activities, services, named places and related metadata) from
**Open GTA 6 Map (fbritoferreira)**, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

- Source: https://github.com/fbritoferreira/gta6
- Suggested credit: "Map data from Open GTA 6 Map (fbritoferreira), CC BY 4.0"

Changes made by VICE LIFE: records are normalized into VICE LIFE's data model, deduplicated,
re-categorized and annotated with provenance and verification status; original identifiers are
preserved. In-game screenshots shipped with the upstream repository are **not** redistributed
with this application (see LICENSE_AUDIT.md, decision L6).

Fallback icons upstream are from [Lucide](https://lucide.dev) (ISC License); VICE LIFE uses its
own icon set and SF Symbols instead.

---

## Safe and door codes — GTA6SafeCode

Safe, door and computer codes from **GTA6SafeCode**
([gta6safecode.com](https://gta6safecode.com/) · [mossepoch/gta6-safe-codes](https://github.com/mossepoch/gta6-safe-codes)),
licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Positions are approximate, as stated by the maintainer. No endorsement is implied.

Changes made by VICE LIFE: codes are associated with VICE LIFE safe records and hidden in the
interface until explicitly revealed by the user.

---

## Software components

VICE LIFE's map and 3D rendering are implemented natively (Core Graphics / Metal / RealityKit)
and do not embed the following libraries; they are listed only where relevant to data provenance:

| Component | License | Used by (upstream) |
| --- | --- | --- |
| MapLibre GL JS | BSD-2-Clause | Open GTA 6 Map (not embedded here) |
| Leaflet | BSD-2-Clause | Leonida Atlas (not embedded here) |
| OpenLayers | BSD-2-Clause | GTA6MAP.IO (not embedded here) |

Future runtime dependencies of VICE LIFE (SwiftPM / crates.io) will be listed here with their
SPDX identifiers before the first IPA is produced.

---

## Design references

- SF Symbols — Apple, used under the Apple SDK license terms.
- Category icons in VICE LIFE are original vector artwork or SF Symbols. Icons that reproduce
  Rockstar's in-game map pins are intentionally not used.
- The information architecture (category coverage) of VICE LIFE was compared against
  [GTA6MAP.IO](https://gta6map.io) as a coverage reference. No data was copied from that site;
  its map-marker database is not licensed for reuse.

---

## Full license texts

- CC BY 4.0: https://creativecommons.org/licenses/by/4.0/legalcode
- ISC (Lucide): https://lucide.dev/license
- MIT / BSD-2-Clause texts will be vendored in this directory as dependencies are added.
