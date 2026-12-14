# VICE LIFE iOS — guía de build (Fase 3)

La app iOS (`apps/ios`) es SwiftUI puro sobre el core Rust (`bindings/uniffi/vice-ffi`),
conectado mediante UniFFI. **No usa SwiftPM ni dependencias de terceros.**

> Este documento describe el proceso de compilación en macOS. La app no se compila
> en Windows; el código Swift se escribe a ciegas y se verifica en CI macOS.

## Distribución oficial: IPA SIN firmar + firma en el dispositivo (Flujo preferido)

La app se distribuye como **IPA sin firmar**. El usuario la firma en su propio
dispositivo con **Feather** (o cualquier herramienta de firma) e instala.
No se necesita cuenta de Apple, certificados, perfiles ni secretos de CI.

1. **Generar la IPA** (dos vías equivalentes):
   - GitHub Actions: *Actions → ios → Run workflow* → descargar artifact
     `VICELife-unsigned` (`VICELife-unsigned.ipa`). Runner `macos-latest`.
   - Local en Mac: `bash scripts/build-ipa.sh dist/` → `dist/VICELife-unsigned.ipa`.
2. **Firmar con Feather** en el iPhone/iPad: importar la IPA → firmar con el
   certificado que ya se tenga en el dispositivo → instalar.

La IPA se empaqueta como `Payload/VICELife.app` zip (`CODE_SIGNING_ALLOWED=NO`).
La firma Ad Hoc mediante Apple Developer **no** es necesaria para este flujo
(las secciones de firmado con certificados quedan como referencia opcional).

## Requisitos

- macOS con Xcode 16+ (Swift 6, iOS 17.5 SDK)
- Rust estable (`rustup`) con el target `aarch64-apple-ios`:
  `rustup target add aarch64-apple-ios`
- XcodeGen: `brew install xcodegen`
- Dump gta6map presente en `data/raw/gta6map/`

## 1. Compilar el core Rust y regenerar bindings

```bash
bash scripts/build-ios-lib.sh                 # aarch64-apple-ios (device)
bash scripts/build-ios-lib.sh aarch64-apple-ios-sim   # simulador Apple Silicon
```

El script:

1. `cargo build --release -p vice-ffi --target <triplet>`
2. copia `libvice_ffi.a` a `apps/ios/libs/`
3. `cargo run -p vice-bindgen -- generate --library <lib> --language swift --out-dir apps/ios/VICELife/Generated`

Los bindings generados (`vice_ffi.swift`, `vice_ffiFFI.h`, `vice_ffiFFI.modulemap`)
ya están commiteados; re-ejecuta el script solo si cambia la superficie FFI.

## 2. Generar el proyecto Xcode

```bash
cd apps/ios
xcodegen generate
```

## 3. Compilar

```bash
# Simulador, sin firma (ad-hoc / sin signing):
xcodebuild -project VICELife.xcodeproj -scheme VICELife \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build

# Dispositivo con firma ad-hoc (desarrollo local, sin cuentas):
xcodebuild -project VICELife.xcodeproj -scheme VICELife \
  -destination 'generic/platform=iOS' \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO build
```

Para distribución real, configura un equipo y perfil en Xcode o en tus secretos de
CI. **No** se incluyen credenciales en el repositorio.

## Recursos: dump gta6map

La app importa el catálogo en el primer arranque desde
`Bundle.main.resourceURL/data/gta6map`. Ese contenido lo copia una build phase
(`Copiar dump gta6map a recursos` en `project.yml`) desde `data/raw/gta6map`.

En CI basta con que `data/raw/gta6map` exista antes de `xcodebuild`; si falta, la
app arranca con catálogo vacío y muestra su estado vacío honesto (sin inventar
datos).

## Estructura

```
apps/ios/
  project.yml            # spec XcodeGen
  libs/libvice_ffi.a     # static lib (gitignored hasta que corra cargo)
  VICELife/
    App/                 # entry point, tabs, bootstrap
    Core/                # ViceEngine (protocolo), LiveEngine, MockEngine, AppState
    DesignSystem/        # Theme + componentes reutilizables
    Features/            # Atlas, POI, Explorer, Collection, Library, Statistics, Search
    Generated/           # bindings UniFFI (no editar a mano)
```

## Fase 4

El Atlas usa un `MapRenderer` (protocolo) con implementación `CanvasMapRenderer`
(2D, Canvas). El motor Metal por tiles reemplazará esa implementación sin tocar
la feature: ver `Features/Atlas/MapRenderer.swift`.

## Basemap tiles

Fuente: **gtadb.org** (repo `rolux/gtadb.org`, revision fijada en `scripts/fetch-tiles.py`), datos **CC BY 4.0**. La app muestra el credito en el Atlas (`MapAttribution.gtadbTileCredit`): "Mapa base: gtadb.org (CC BY 4.0)". Cualquier distribucion debe conservar esa atribucion.

### Descargar

```bash
python3 scripts/fetch-tiles.py             # variante day, niveles z=0..5
python3 scripts/fetch-tiles.py --dry-run   # enumera sin descargar
```

Escribe `data/raw/gta6map-tiles/day/{z}/{z},{ty},{tx}.jpg` (nombres con orden (z, ty, tx); en el repo los tiles son **.jpg**). La piramide es dispersa: solo existen tiles sobre el contenido del mapa.

### Empaquetar en la app

`BundledTileSource` busca cada tile como `tiles/day/{z}/{z},{ty},{tx}.webp` (acepta tambien `.jpg`/`.png`) en el bundle, subcarpeta `tiles/`. Copia los tiles al bundle con una carpeta `tiles/` en la raiz de recursos (por ejemplo ampliando el post-build de `project.yml` con un `cp -R` desde `data/raw/gta6map-tiles/day` a `${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/tiles/day`, igual que el dump gta6map). Opcionalmente transcodifica a `.webp` (p. ej. `cwebp`) para reducir el tamano del bundle.

Sin tiles empaquetados, el mapa usa el basemap procedural (`ProceduralBasemapSource`: mar, reticula y rutas del catalogo), por lo que la app funciona igualmente con el bundle vacio.
