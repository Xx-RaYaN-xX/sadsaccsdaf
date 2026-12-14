import SwiftUI

/// Bottom sheet with the full detail of a point of interest.
/// Wraps `POIDetailView` in its own `NavigationStack` for sheet presentation.
struct POIDetailSheet: View {
    let markerId: String
    let initialName: String

    var body: some View {
        NavigationStack {
            POIDetailView(markerId: markerId, initialName: initialName, showsCloseButton: true)
        }
    }
}

/// Full POI detail: name, category, description/detail (ES preferred), extra_json
/// fields, progress control, favorite toggle, notes and evidence.
struct POIDetailView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let markerId: String
    let initialName: String
    var showsCloseButton = false

    @State private var detail: MarkerDetail?
    @State private var progressState: ProgressState = .pending
    @State private var isFavorite = false
    @State private var notes: [NoteDto] = []
    @State private var noteDraft = ""
    @State private var errorMessage: String?
    @State private var isLoading = true

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView("Cargando…")
                    .padding(.top, Spacing.xxl)
                    .tint(Theme.accent)
            } else if let detail {
                content(for: detail)
            } else {
                EmptyStateView(
                    symbolName: "questionmark.circle",
                    title: "Sin datos",
                    message: errorMessage ?? "No se pudo cargar el detalle del punto de interés.")
            }
        }
        .background(Theme.background)
        .navigationTitle(
            detail.map { CatalogNames.displayName(en: $0.summary.nameEn, es: $0.summary.nameEs) } ?? initialName
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .accessibilityLabel("Cerrar")
                }
            }
        }
        .task { await load() }
    }

    // MARK: Sections

    @ViewBuilder
    private func content(for detail: MarkerDetail) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            header(for: detail)

            if let description = localized(detail.descriptionEs, detail.descriptionEn) {
                section(title: "Descripción") {
                    Text(description)
                        .font(Typography.body)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if let text = localized(detail.detailEs, detail.detailEn) {
                section(title: "Detalle") {
                    Text(text)
                        .font(Typography.body)
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            if let fields = extraFields(detail.extraJson), !fields.isEmpty {
                section(title: "Información adicional") {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        ForEach(fields, id: \.key) { field in
                            HStack(alignment: .top, spacing: Spacing.sm) {
                                Text(field.key)
                                    .font(Typography.footnote)
                                    .foregroundStyle(Theme.textTertiary)
                                    .frame(width: 120, alignment: .leading)
                                Text(field.value)
                                    .font(Typography.footnote)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
            }

            progressSection
            favoriteSection
            notesSection
            evidenceSection(for: detail)
            coordinatesSection(for: detail)
        }
        .padding(Spacing.lg)
    }

    private func header(for detail: MarkerDetail) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(CatalogNames.displayName(en: detail.summary.nameEn, es: detail.summary.nameEs))
                .font(Typography.display)
                .foregroundStyle(Theme.textPrimary)
            CategoryBadge(
                nameEn: detail.categoryNameEn,
                nameEs: detail.categoryNameEs,
                groupSlug: detail.summary.group,
                iconPath: detail.categoryIcon)
        }
    }

    private var progressSection: some View {
        section(title: "Progreso") {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Picker("Estado", selection: Binding(
                    get: { progressState },
                    set: { newValue in Task { await setProgress(newValue) } }
                )) {
                    ForEach(ProgressState.allCases, id: \.self) { state in
                        Text(state.titleEs).tag(state)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Estado de progreso")

                HStack(spacing: Spacing.sm) {
                    ForEach(ProgressState.allCases, id: \.self) { state in
                        Button {
                            Task { await setProgress(state) }
                        } label: {
                            ProgressPill(state: state)
                        }
                        .buttonStyle(.plain)
                        .opacity(progressState == state ? 1.0 : 0.55)
                        .accessibilityLabel("Marcar como \(state.titleEs)")
                    }
                }
            }
        }
    }

    private var favoriteSection: some View {
        section(title: "Favorito") {
            Button {
                Task { await toggleFavorite() }
            } label: {
                Label(
                    isFavorite ? "Quitar de favoritos" : "Añadir a favoritos",
                    systemImage: isFavorite ? "star.fill" : "star")
                    .font(Typography.headline)
                    .foregroundStyle(isFavorite ? Theme.accent : Theme.textPrimary)
                    .padding(.vertical, Spacing.sm)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Quitar de favoritos" : "Añadir a favoritos")
        }
    }

    private var notesSection: some View {
        section(title: "Notas") {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ForEach(notes, id: \.id) { note in
                    SurfaceCard {
                        Text(note.body)
                            .font(Typography.callout)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                HStack(spacing: Spacing.sm) {
                    TextField("Escribe una nota…", text: $noteDraft, axis: .vertical)
                        .font(Typography.body)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1...4)
                        .padding(Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                                .fill(Theme.surface))
                    Button {
                        Task { await addNote() }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Añadir nota")
                }

                if notes.isEmpty {
                    Text("Sin notas todavía. Las notas añadidas se guardan en el catálogo.")
                        .font(Typography.footnote)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func evidenceSection(for detail: MarkerDetail) -> some View {
        section(title: "Evidencia") {
            Text(detail.evidence.isEmpty ? "Sin evidencia registrada" : detail.evidence)
                .font(Typography.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func coordinatesSection(for detail: MarkerDetail) -> some View {
        section(title: "Coordenadas") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("x: \(Int(detail.summary.x)) · y: \(Int(detail.summary.y))")
                    .font(Typography.mono)
                    .foregroundStyle(Theme.textSecondary)
                Text("este: \(detail.summary.eastDm) dm · norte: \(detail.summary.northDm) dm")
                    .font(Typography.mono)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .font(Typography.headline)
                .foregroundStyle(Theme.textPrimary)
            content()
        }
    }

    // MARK: - Actions

    private func load() async {
        isLoading = true
        do {
            let value = try await app.engine.markerDetail(markerId: markerId)
            detail = value
            progressState = ProgressState(raw: value.summary.progressState)
            isFavorite = value.summary.isFavorite
            errorMessage = nil
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
        isLoading = false
    }

    private func setProgress(_ state: ProgressState) async {
        do {
            let raw = try await app.engine.setProgress(markerId: markerId, state: state.rawValue)
            progressState = ProgressState(raw: raw)
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }

    private func toggleFavorite() async {
        do {
            isFavorite = try await app.engine.toggleFavorite(markerId: markerId)
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }

    private func addNote() async {
        let body = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        do {
            let note = try await app.engine.addNote(markerId: markerId, body: body)
            notes.insert(note, at: 0)
            app.ledger.register(note)
            noteDraft = ""
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }

    // MARK: - Helpers

    private func localized(_ es: String?, _ en: String?) -> String? {
        if let es, !es.isEmpty { return es }
        if let en, !en.isEmpty { return en }
        return nil
    }

    /// Decodes `extra_json` (a JSON object) into sorted key/value display rows.
    private func extraFields(_ json: String?) -> [(key: String, value: String)]? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object.keys.sorted().map { key in
            let raw = object[key] ?? ""
            let value: String
            if let number = raw as? NSNumber {
                value = number.stringValue
            } else if let text = raw as? String {
                value = text
            } else if let nested = try? JSONSerialization.data(withJSONObject: raw),
                      let pretty = String(data: nested, encoding: .utf8) {
                value = pretty
            } else {
                value = "\(raw)"
            }
            return (key, value)
        }
    }
}
