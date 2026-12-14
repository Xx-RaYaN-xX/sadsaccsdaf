import SwiftUI

/// Estadísticas tab: global progress ring, per-group bars, per-category list
/// and pending count — all driven by `StatsDto`.
struct StatisticsView: View {
    @Environment(AppState.self) private var app

    @State private var stats: StatsDto?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let stats {
                    VStack(spacing: Spacing.xl) {
                        globalRing(stats)
                        countsRow(stats)
                        perGroupSection(stats)
                        perCategorySection(stats)
                    }
                    .padding(Spacing.lg)
                } else if let errorMessage {
                    EmptyStateView(
                        symbolName: "chart.bar.xaxis",
                        title: "Sin estadísticas",
                        message: errorMessage)
                } else {
                    ProgressView("Calculando…")
                        .tint(Theme.accent)
                        .padding(.top, Spacing.xxl)
                }
            }
            .background(Theme.background)
            .navigationTitle("Estadísticas")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SearchToolbarButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsToolbarButton()
                }
            }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    // MARK: - Sections

    private func globalRing(_ stats: StatsDto) -> some View {
        let done = stats.found + stats.completed
        let total = max(stats.total, 1)
        let fraction = Double(done) / Double(total)
        return SurfaceCard {
            VStack(spacing: Spacing.md) {
                ZStack {
                    Circle()
                        .stroke(Theme.surfaceElevated, lineWidth: 16)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 4) {
                        Text(fraction, format: .percent.precision(.fractionLength(1)))
                            .font(Typography.display)
                            .foregroundStyle(Theme.textPrimary)
                            .monospacedDigit()
                        Text("progreso global")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .frame(width: 180, height: 180)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Progreso global: \(Int(fraction * 100)) por ciento")

                Text("\(done) de \(stats.total) completados o encontrados")
                    .font(Typography.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func countsRow(_ stats: StatsDto) -> some View {
        HStack(spacing: Spacing.md) {
            statBox(title: "Pendientes", value: stats.pending, color: ProgressState.pending.color)
            statBox(title: "Encontrados", value: stats.found, color: ProgressState.found.color)
            statBox(title: "Completados", value: stats.completed, color: ProgressState.completed.color)
            statBox(title: "Ignorados", value: stats.skipped, color: ProgressState.skipped.color)
        }
    }

    private func statBox(title: String, value: Int64, color: Color) -> some View {
        SurfaceCard {
            VStack(spacing: 4) {
                Text("\(value)")
                    .font(Typography.title)
                    .foregroundStyle(color)
                    .monospacedDigit()
                Text(title)
                    .font(Typography.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(title): \(value)")
        }
    }

    private func perGroupSection(_ stats: StatsDto) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Por grupo")
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
            ForEach(stats.perGroup, id: \.group) { row in
                let slug = GroupSlug(raw: row.group)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack {
                        Label(slug.titleEs, systemImage: slug.symbolName)
                            .font(Typography.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(row.done)/\(row.total)")
                            .font(Typography.footnote.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                    progressBar(fraction: row.total > 0 ? Double(row.done) / Double(row.total) : 0,
                                tint: slug.mapColor)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(slug.titleEs): \(row.done) de \(row.total)")
            }
        }
    }

    private func perCategorySection(_ stats: StatsDto) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("Por categoría")
                .font(Typography.title)
                .foregroundStyle(Theme.textPrimary)
            ForEach(stats.perCategory, id: \.categoryId) { row in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack {
                        Text(row.nameEn)
                            .font(Typography.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text("\(row.found + row.completed)/\(row.total)")
                            .font(Typography.footnote.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                    progressBar(
                        fraction: row.total > 0 ? Double(row.found + row.completed) / Double(row.total) : 0,
                        tint: Theme.accent)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(row.nameEn): \(row.found + row.completed) de \(row.total)")
            }
        }
    }

    private func progressBar(fraction: Double, tint: Color) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.surfaceElevated)
                Capsule()
                    .fill(tint)
                    .frame(width: max(4, proxy.size.width * fraction))
            }
        }
        .frame(height: 8)
    }

    private func load() async {
        do {
            stats = try await app.engine.stats()
            errorMessage = nil
        } catch {
            errorMessage = EngineErrorMapper.message(error)
        }
    }
}
