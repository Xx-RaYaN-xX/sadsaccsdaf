import SwiftUI
import UniformTypeIdentifiers

// MARK: - SettingsView

/// Premium dark settings sheet (Spanish). Sections: backup, iCloud sync
/// (optional), data, about. Reachable from a gear button on Estadísticas.
struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var backupService = BackupService()
    @State private var syncService = CloudKitSyncService()

    // Backup state
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var exportURL: URL?
    @State private var validationSummary: BackupValidationSummary?
    @State private var restoreURL: URL?
    @State private var overwriteProgress = false
    @State private var showRestoreConfirmation = false
    @State private var showRestoreResult = false
    @State private var restoreReport: BackupReportDto?
    @State private var backupError: String?

    // Data state
    @State private var stats: StatsDto?
    @State private var showReimportConfirmation = false
    @State private var reimportResult: String?
    @State private var dataError: String?

    @AppStorage("vice-life.lastBackupExport") private var lastBackupExport: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.xl) {
                    backupSection
                    syncSection
                    dataSection
                    aboutSection
                }
                .padding(Spacing.lg)
            }
            .background(Theme.background)
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .task {
                await loadData()
                await syncService.refreshStatus()
            }
            .fileExporter(
                isPresented: $isExporting,
                document: exportURL.map { BackupFile(url: $0) },
                contentType: .json,
                defaultFilename: "vice-life-backup"
            ) { result in
                if case .success = result {
                    lastBackupExport = "unix:\(Int(Date().timeIntervalSince1970))"
                }
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.json]
            ) { result in
                switch result {
                case .success(let url):
                    Task { await validateAndPrompt(url: url) }
                case .failure(let error):
                    backupError = error.localizedDescription
                }
            }
            .alert("Restaurar copia de seguridad", isPresented: $showRestoreConfirmation) {
                Button("Cancelar", role: .cancel) {}
                Button("Restaurar") {
                    Task { await performRestore() }
                }
            } message: {
                if let summary = validationSummary {
                    Text("""
                    La copia contiene \(summary.totalRecords) registros:
                    \(summary.progressCount) progreso, \(summary.favoriteCount) favoritos, \
                    \(summary.noteCount) notas, \(summary.customMarkerCount) marcadores propios.

                    Versión de la copia: \(summary.appVersion)

                    \(overwriteProgress ? "Se sobrescribirá el progreso existente." : "El progreso existente se conservará (solo se rellenan los pendientes).")
                    """)
                } else {
                    Text("¿Restaurar esta copia de seguridad?")
                }
            }
            .alert("Resultado de la restauración", isPresented: $showRestoreResult) {
                Button("Aceptar") {}
            } message: {
                if let report = restoreReport {
                    Text("""
                    Progreso: \(report.progress) registros
                    Favoritos: \(report.favorites)
                    Notas: \(report.notes)
                    Marcadores propios: \(report.customMarkers)
                    """)
                }
            }
            .alert("Reimportar catálogo", isPresented: $showReimportConfirmation) {
                Button("Cancelar", role: .cancel) {}
                Button("Reimportar", role: .destructive) {
                    Task { await performReimport() }
                }
            } message: {
                Text("Se reimportará el catálogo completo desde el dump incluido. Tus favoritos, notas y progreso se conservan.")
            }
            .alert("Error", isPresented: .constant(backupError != nil || dataError != nil)) {
                Button("Aceptar") {
                    backupError = nil
                    dataError = nil
                }
            } message: {
                Text(backupError ?? dataError ?? "")
            }
        }
    }

    // MARK: - Copia de seguridad

    private var backupSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            sectionHeader("Copia de seguridad", systemImage: "externaldrive")

            SurfaceCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text("Exporta tus datos personales (progreso, favoritos, notas y marcadores propios) como un archivo JSON.")
                        .font(Typography.footnote)
                        .foregroundStyle(Theme.textSecondary)

                    if !lastBackupExport.isEmpty {
                        Text("Última exportación: \(formatUnix(lastBackupExport))")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }

                    HStack(spacing: Spacing.md) {
                        Button {
                            Task { await exportBackup() }
                        } label: {
                            Label("Exportar copia", systemImage: "square.and.arrow.up")
                                .font(Typography.subheadline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .disabled(backupService.isBusy)

                        Button {
                            isImporting = true
                        } label: {
                            Label("Restaurar copia", systemImage: "square.and.arrow.down")
                                .font(Typography.subheadline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.accent)
                        .disabled(backupService.isBusy)
                    }

                    Toggle(isOn: $overwriteProgress) {
                        Text("Sobrescribir progreso existente")
                            .font(Typography.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .tint(Theme.accent)

                    Text("La validación de integridad (checksum) se verifica también al restaurar.")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: - Sincronización iCloud

    private var syncSection: some View {
        @Bindable var sync = syncService
        return VStack(alignment: .leading, spacing: Spacing.md) {
            sectionHeader("Sincronización iCloud", systemImage: "icloud")

            SurfaceCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text("Opcional. La app funciona completa sin iCloud. La sincronización es un complemento silencioso que nunca bloquea la app.")
                        .font(Typography.footnote)
                        .foregroundStyle(Theme.textSecondary)

                    Toggle(isOn: $sync.isEnabled) {
                        Text("Sincronizar con iCloud")
                            .font(Typography.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .tint(Theme.accent)

                    SyncStatusPill(status: syncService.status)

                    if case .unavailable(let reason) = syncService.status {
                        Text(reason)
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
    }

    // MARK: - Datos

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            sectionHeader("Datos", systemImage: "internaldrive")

            SurfaceCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if let stats {
                        HStack(spacing: Spacing.lg) {
                            dataCount("Total marcadores", value: stats.total)
                            dataCount("Pendientes", value: stats.pending)
                            dataCount("Favoritos", value: stats.favorites)
                        }
                    } else {
                        ProgressView("Cargando…")
                            .tint(Theme.accent)
                    }

                    Button {
                        showReimportConfirmation = true
                    } label: {
                        Label("Reimportar catálogo", systemImage: "arrow.clockwise")
                            .font(Typography.subheadline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(ProgressState.skipped.color)

                    if let result = reimportResult {
                        Text(result)
                            .font(Typography.caption)
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
        }
    }

    // MARK: - Acerca de

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            sectionHeader("Acerca de", systemImage: "info.circle")

            SurfaceCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    HStack {
                        Text("Versión")
                            .font(Typography.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text(appVersion())
                            .font(Typography.subheadline.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Divider()
                        .background(Theme.separator)

                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text("Atribución de datos")
                            .font(Typography.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Cartografía base: gtadb.org, licencia CC BY 4.0. Contenido del catálogo: dump local gta6map (uso personal).")
                            .font(Typography.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Divider()
                        .background(Theme.separator)

                    Text("Proyecto fan no oficial. VICE LIFE no está afiliado ni respaldado por Rockstar Games ni Take-Two Interactive. Todas las marcas pertenecen a sus respectivos propietarios.")
                        .font(Typography.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    // MARK: - Subviews

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: systemImage)
                .font(Typography.subheadline)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private func dataCount(_ label: String, value: Int64) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
            Text(label)
                .font(Typography.caption)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }

    // MARK: - Actions

    private func exportBackup() async {
        do {
            let url = try await backupService.exportToURL(
                engine: app.engine,
                appVersion: appVersion()
            )
            exportURL = url
            isExporting = true
        } catch {
            backupError = EngineErrorMapper.message(error)
        }
    }

    private func validateAndPrompt(url: URL) async {
        do {
            let summary = try await backupService.validate(url: url)
            validationSummary = summary
            restoreURL = url
            showRestoreConfirmation = true
        } catch {
            backupError = EngineErrorMapper.message(error)
        }
    }

    private func performRestore() async {
        guard let restoreURL else { return }
        do {
            let report = try await backupService.restore(
                engine: app.engine,
                url: restoreURL,
                overwriteProgress: overwriteProgress
            )
            restoreReport = report
            showRestoreResult = true
            await loadData()
        } catch {
            backupError = EngineErrorMapper.message(error)
        }
    }

    private func performReimport() async {
        guard let dumpDir = AppState.dumpDirectory(resourceURL: Bundle.main.resourceURL) else {
            dataError = "No se encontró el dump del catálogo en la app."
            return
        }
        do {
            _ = try await app.engine.importGta6mapDump(dir: dumpDir.path)
            reimportResult = "Catálogo reimportado correctamente."
            await loadData()
        } catch {
            dataError = EngineErrorMapper.message(error)
        }
    }

    private func loadData() async {
        do {
            stats = try await app.engine.stats()
        } catch {
            dataError = EngineErrorMapper.message(error)
        }
    }

    // MARK: - Formatting

    private func appVersion() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    private func formatUnix(_ raw: String) -> String {
        guard raw.hasPrefix("unix:"),
              let secs = Double(raw.dropFirst("unix:".count)) else {
            return raw
        }
        let date = Date(timeIntervalSince1970: secs)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "es_ES")
        return formatter.string(from: date)
    }
}

// MARK: - SyncStatusPill

/// Status pill for iCloud sync state.
struct SyncStatusPill: View {
    let status: SyncStatus

    private var color: Color {
        switch status {
        case .disabled: return Theme.textTertiary
        case .unavailable: return ProgressState.skipped.color
        case .idle: return Theme.accent
        case .syncing: return ProgressState.completed.color
        case .error: return ProgressState.skipped.color
        }
    }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: status.systemImage)
                .font(Typography.caption)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(status.labelEs)
                .font(Typography.caption)
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.16))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(color.opacity(0.28), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Estado de iCloud: \(status.labelEs)")
    }
}

// MARK: - BackupFile (FileDocument for .fileExporter)

/// Minimal FileDocument wrapper for exporting the backup JSON.
struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    let url: URL
    var text: String

    init(url: URL) {
        self.url = url
        self.text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    init(configuration: ReadConfiguration) throws {
        self.url = URL(fileURLWithPath: "/tmp/vice-life-backup.json")
        if let data = configuration.file.regularFileContents {
            self.text = String(data: data, encoding: .utf8) ?? ""
        } else {
            self.text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let data = text.data(using: .utf8) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - SettingsToolbarButton

/// Toolbar button that presents SettingsView as a sheet.
/// Placed on the Estadísticas tab toolbar.
struct SettingsToolbarButton: View {
    @State private var isPresenting = false

    var body: some View {
        Button {
            isPresenting = true
        } label: {
            Image(systemName: "gearshape.fill")
        }
        .accessibilityLabel("Ajustes")
        .sheet(isPresented: $isPresenting) {
            SettingsView()
        }
    }
}
