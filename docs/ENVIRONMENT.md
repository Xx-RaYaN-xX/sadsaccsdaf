# VICE LIFE — Entorno de desarrollo y compilación

> Fase 0 · 2026-12-13 · Verificado con comandos reales en esta máquina.

## 1. Entorno local verificado

| Herramienta | Versión / estado | Notas |
| --- | --- | --- |
| SO | Windows 11 (NT 10.0.26300) | Sin macOS |
| rustc / cargo | 1.100.1 | toolchain estable |
| rustup | 1.29.3 | target instalado: `x86_64-pc-windows-msvc` |
| Targets iOS (rustup) | listados: `aarch64-apple-ios`, `aarch64-apple-ios-sim`, `aarch64-apple-ios-macabi`, `x86_64-apple-ios`, `x86_64-apple-ios-macabi` | **No instalados** y de todos modos **no enlazables en Windows** (requieren SDK/linker de Xcode) |
| Git | 2.52.0.windows.1 | |
| Python | 3.13.11 | scripts de datos |
| Node.js | v26.12.1 | utilidades puntuales |
| clang / cmake / ninja / lipo / codesign / swift / xcodebuild | **ausentes** | |

### Limitaciones documentadas (no se simula nada)

1. **No se puede compilar ni probar iOS localmente.** No existe toolchain Apple. Cualquier "build de iOS" en esta máquina sería falso; no se hará.
2. **No se puede generar ni validar una IPA localmente.** La firma Ad Hoc requiere macOS + certificados.
3. Lo que **sí** es 100% ejecutable aquí: Rust (`cargo test` de todos los crates), scripts de importación/normalización de datos, validación de esquemas SQLite, generación de bindings UniFFI como artefacto (la generación de Swift se ejecuta igualmente en CI macOS), tests de lógica de progreso/búsqueda/espacial.

### Verificación realizada hoy

- `cargo test --workspace` en `vice-life/` → **6/6 tests unitarios OK** (scaffolds de los 6 crates).
- Clones de auditoría: `C:\Users\rayan\research\repos\{gta6-leonida-atlas,fbritoferreira-gta6}`.

## 2. Compilación remota — GitHub Actions (macOS)

Preparado para `.github/workflows/` (se completa en Fase 1/7):

### `ci.yml` (multiplataforma, en cada push)

- `cargo fmt --check`, `cargo clippy`, `cargo test --workspace` en `ubuntu-latest` y/o `windows-latest`.
- Validación de `data/manifests` (hashes de datasets).
- Sin secretos.

### `release-ios.yml` (runner `macos-14` o superior)

1. Checkout + cache de `~/.cargo`, `~/Library/Caches`.
2. `rustup target add aarch64-apple-ios`.
3. `cargo build --release -p vice-core …` con `--target aarch64-apple-ios` (staticlib).
4. `uniffi-bindgen generate` → Swift bindings.
5. `xcodebuild` del proyecto en `apps/ios` (scheme Release).
6. Export Ad Hoc con perfil instalado desde secretos.
7. Subida del `.ipa` como artifact de la run.

### Secretos requeridos (GitHub Secrets — **nunca en el repo**)

| Secreto | Contenido |
| --- | --- |
| `APPSTORE_DIST_CERT_P12_BASE64` | certificado de distribución (p12, base64) |
| `APPSTORE_DIST_CERT_PASSWORD` | contraseña del p12 |
| `ADHOC_MOBILEPROVISION_BASE64` | perfil Ad Hoc (base64) |
| `KEYCHAIN_PASSWORD` | contraseña temporal del keychain de CI (aleatoria) |
| `TEAM_ID` | ID del equipo Apple Developer |

**No se inventan credenciales.** El usuario (titular de la membresía Apple Developer) generará el certificado y el perfil Ad Hoc en developer.apple.com y los cargará como secretos. Procedimiento detallado se documentará en `docs/RELEASE.md` al abrir Fase 7 (o al configurar CI en Fase 1).

### Alternativa

Xcode Cloud, si se prefiere gestionar desde App Store Connect; misma estructura de fases.

## 3. Política de datos locales

- `data/raw/` = descargas de terceros, **gitignored** (re-fetchables vía `scripts/fetch-data`).
- `data/normalized/` = dataset normalizado versionado (sí en git, con atribuciones).
- `data/manifests/` = hashes SHA-256, revisiones ancladas (GTADB `7c64dae…`, safe-codes `bd1ba66…`), manifiesto de coordenadas.
- Ninguna clave privada, p12, provisioning profile o `.env` en el repo (ver `.gitignore`).
