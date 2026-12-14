#!/usr/bin/env python3
"""Descarga la pirámide de tiles 'day' de gtadb.org para el basemap de VICE LIFE.

Fuente: rolux/gtadb.org, carpeta maps/tiles/6/<variante>/ (datos CC BY 4.0).
Layout verificado contra maps/tiles.py del repo: cada tile es
  maps/tiles/6/<variante>/<z>/<z>,<ty>,<tx>.jpg
con (z, ty, tx) en el nombre (ty crece hacia el sur). La pirámide es Densa
sólo donde hay contenido: muchos tiles del grid no existen (se omiten).

Uso:
  python3 scripts/fetch-tiles.py                # variante 'day', z=0..5
  python3 scripts/fetch-tiles.py --dry-run      # sólo enumera
  python3 scripts/fetch-tiles.py --variant aiwe,1 --levels 4 5

Salida: data/raw/gta6map-tiles/<variante>/<z>/<z>,<ty>,<tx>.jpg
Para empaquetar en la app: ver docs/IOS_BUILD.md ("Basemap tiles").
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

# Revisión fija de rolux/gtadb.org (2026-12-13, "update map data").
PINNED_REV = "d9a123218243bbad5d963015d9d6d5a231fe5761"
REPO = "rolux/gtadb.org"
API = f"https://api.github.com/repos/{REPO}"
RAW = f"https://raw.githubusercontent.com/{REPO}/{PINNED_REV}/maps/tiles/6"

ATTRIBUTION = (
    "Atribución: tiles de mapa base © gtadb.org, datos CC BY 4.0. "
    "Incluye este crédito en la app (MapAttribution.gtadbTileCredit)."
)


def api_json(url: str):
    request = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json",
                                                   "User-Agent": "vice-life-fetch-tiles"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def level_files(variant: str, z: int) -> list[str]:
    """Nombres de archivo existentes en un nivel, vía el árbol git del repo."""
    contents = api_json(f"{API}/contents/maps/tiles/6/{urllib.parse.quote(variant)}?ref={PINNED_REV}")
    level_sha = None
    for entry in contents:
        if entry.get("name") == str(z) and entry.get("type") == "dir":
            level_sha = entry["sha"]
            break
    if level_sha is None:
        return []
    tree = api_json(f"{API}/git/trees/{level_sha}")
    if tree.get("truncated"):
        print(f"aviso: árbol truncado en z={z}; se descargará el listado parcial", file=sys.stderr)
    prefix = f"{z},"
    return sorted(
        entry["path"] for entry in tree.get("tree", [])
        if entry.get("type") == "blob" and entry["path"].startswith(prefix)
    )


def download(url: str, dest: Path, dry_run: bool) -> bool:
    if dry_run:
        print(f"GET {url} -> {dest}")
        return True
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.exists():
        return True
    request = urllib.request.Request(url, headers={"User-Agent": "vice-life-fetch-tiles"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            dest.write_bytes(response.read())
        return True
    except urllib.error.HTTPError as error:
        print(f"aviso: {error.code} en {url}", file=sys.stderr)
        return False


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--variant", default="day",
                        help="variante gtadb (por defecto: day — el basemap diario completo; "
                             "otras vistas: aiwe,1 | dupzor,51 | dupzor,51,aiwe,1,martipk,5,rickrick,3)")
    parser.add_argument("--levels", nargs="*", type=int, default=list(range(6)),
                        help="niveles z a descargar (por defecto: 0 1 2 3 4 5)")
    parser.add_argument("--out", default="data/raw/gta6map-tiles",
                        help="carpeta de salida (por defecto: data/raw/gta6map-tiles)")
    parser.add_argument("--dry-run", action="store_true",
                        help="enumera las URLs sin descargar")
    args = parser.parse_args()

    out_root = Path(args.out) / args.variant
    total = 0
    for z in args.levels:
        names = level_files(args.variant, z)
        print(f"z={z}: {len(names)} tiles en la variante '{args.variant}'")
        for name in names:
            url = f"{RAW}/{urllib.parse.quote(args.variant)}/{z}/{urllib.parse.quote(name)}"
            dest = out_root / str(z) / name
            if download(url, dest, args.dry_run):
                total += 1

    print(f"tiles procesados: {total}")
    print(ATTRIBUTION)
    return 0


if __name__ == "__main__":
    sys.exit(main())
